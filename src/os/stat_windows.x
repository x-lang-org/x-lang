// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/stat_windows.go
module os

import errors
import internal.filepathlite
import internal.syscall.windows
import syscall
import unsafe

// File.stat returns the `FileInfo` structure describing file.
// If there is an error, it will be of type `&PathError`.
export function (file: &File).stat() -> (FileInfo, Error) {
    if file == nil {
        return (nil, err_invalid)
    }
    return stat_handle(file.file.name, file.file.pfd.sysfd)
}

//go:linkname stat_inner os.stat
// stat_inner implements both Stat and Lstat of a file.
function stat_inner(funcname: string, name: string, follow_surrogates: boolean) -> (FileInfo, Error) {
    if name.length() == 0 {
        return (nil, &PathError { op: funcname, path: name, err: syscall::ERROR_PATH_NOT_FOUND as syscall::Errno })
    }
    let (namep, mutable err) = syscall::utf16_ptr_from_string(fix_long_path(name))
    if err != nil {
        return (nil, &PathError { op: funcname, path: name, err: err })
    }
    let mutable fa = syscall::Win32FileAttributeData {}
    err = syscall::get_file_attributes_ex(namep, syscall::GET_FILE_EX_INFO_STANDARD, (&fa) as unsafe::Pointer as &byte)
    if errors::is(err, err_not_exist) {
        return (nil, &PathError { op: "GetFileAttributesEx", path: name, err: err })
    }
    if err == nil and fa.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT == 0 {
        let mutable fs = new_file_stat_from_win32_file_attribute_data(&fa)
        {
            let err = fs.save_info_from_path(name)
            if err != nil {
                return (nil, err)
            }
        }
        return (fs, nil)
    }
    if err == windows::ERROR_SHARING_VIOLATION {
        let mutable fd = syscall::Win32finddata {}
        let (sh, err) = syscall::find_first_file(namep, &fd)
        if err != nil {
            return (nil, &PathError { op: "FindFirstFile", path: name, err: err })
        }
        syscall::find_close(sh)
        if fd.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT == 0 {
            let mutable fs = new_file_stat_from_win32finddata(&fd)
            {
                let err = fs.save_info_from_path(name)
                if err != nil {
                    return (nil, err)
                }
            }
            return (fs, nil)
        }
    }
    let flags: uint32 = syscall::FILE_FLAG_BACKUP_SEMANTICS | syscall::FILE_FLAG_OPEN_REPARSE_POINT
    let mutable h: syscall::Handle = 0
    (h, err) = syscall::create_file(namep, 0, 0, nil, syscall::OPEN_EXISTING, flags, 0)
    if err == windows::ERROR_INVALID_PARAMETER {
        (h, err) = syscall::create_file(namep, syscall::GENERIC_READ, 0, nil, syscall::OPEN_EXISTING, flags, 0)
    }
    if err != nil {
        return (nil, &PathError { op: "CreateFile", path: name, err: err })
    }
    let mutable fi: FileInfo = nil
    (fi, err) = stat_handle(name, h)
    syscall::close_handle(h)
    if err == nil and follow_surrogates and (assert_as<&FileStat>(fi)).is_reparse_tag_name_surrogate() {
        (h, err) = syscall::create_file(namep, 0, 0, nil, syscall::OPEN_EXISTING, syscall::FILE_FLAG_BACKUP_SEMANTICS, 0)
        if err != nil {
            return (nil, &PathError { op: "CreateFile", path: name, err: err })
        }
        defer syscall::close_handle(h)
        return stat_handle(name, h)
    }
    return (fi, err)
}

//go:linkname stat_handle os.statHandle
function stat_handle(name: string, h: syscall::Handle) -> (FileInfo, Error) {
    let (ft, mutable err) = syscall::get_file_type(h)
    if err != nil {
        return (nil, &PathError { op: "GetFileType", path: name, err: err })
    }
    when ft is {
        syscall::FILE_TYPE_PIPE | syscall::FILE_TYPE_CHAR => {
            return (&FileStat { name_field: filepathlite::base(name), filetype: ft }, nil)
        }
    }
    let mutable fs: &FileStat = nil
    (fs, err) = new_file_stat_from_get_file_information_by_handle(name, h)
    if err != nil {
        return (nil, err)
    }
    fs.filetype = ft
    return (fs, nil)
}

//go:linkname stat_nolog os.statNolog
// stat_nolog implements Stat for Windows.
function stat_nolog(name: string) -> (FileInfo, Error) {
    return stat_inner("Stat", name, true)
}

//go:linkname lstat_nolog os.lstatNolog
// lstat_nolog implements Lstat for Windows.
function lstat_nolog(name: string) -> (FileInfo, Error) {
    let mutable follow_surrogates = false
    if name != "" and is_path_separator(name[name.length() - 1]) {
        follow_surrogates = true
    }
    return stat_inner("Lstat", name, follow_surrogates)
}
