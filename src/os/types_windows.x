// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/types_windows.x
module os

import internal.filepathlite
import internal.godebug
import internal.syscall.windows
import sync
import syscall
import time
import unsafe

// A fileStat is the implementation of FileInfo returned by Stat and Lstat.
struct FileStat {
    name_field: string,
    export file_attributes: uint32,
    export creation_time: syscall::Filetime,
    export last_access_time: syscall::Filetime,
    export last_write_time: syscall::Filetime,
    export file_size_high: uint32,
    export file_size_low: uint32,
    export reparse_tag: uint32,
    filetype: uint32,
    export mutex: sync::Mutex,
    path: string,
    vol: uint32,
    idxhi: uint32,
    idxlo: uint32,
    append_name_to_path: boolean,
}

export function (self_recv: &FileStat).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &FileStat).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &FileStat).unlock() {
    self_recv.mutex.unlock()
}

//x:linkname new_file_stat_from_get_file_information_by_handle os.newFileStatFromGetFileInformationByHandle
// new_file_stat_from_get_file_information_by_handle calls GetFileInformationByHandle
// to gather all required information about the file handle h.
function new_file_stat_from_get_file_information_by_handle(path: string, h: syscall::Handle) -> (&FileStat, Error) {
    let mutable err: Error = nil
    let mutable d = syscall::ByHandleFileInformation {}
    err = syscall::get_file_information_by_handle(h, &d)
    if err != nil {
        return (nil, &PathError { op: "GetFileInformationByHandle", path: path, err: err })
    }
    let mutable reparse_tag: uint32 = 0
    if d.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT != 0 {
        let mutable ti = windows::FILE_ATTRIBUTE_TAG_INFO {}
        err = windows::get_file_information_by_handle_ex(h, windows::FILE_ATTRIBUTE_TAG_INFO_inner, (&ti) as unsafe::Pointer as &byte, unsafe::sizeof(ti) as uint32)
        if err != nil {
            return (nil, &PathError { op: "GetFileInformationByHandleEx", path: path, err: err })
        }
        reparse_tag = ti.reparse_tag
    }
    return (&FileStat {
        name_field: filepathlite::base(path),
        file_attributes: d.file_attributes,
        creation_time: d.creation_time,
        last_access_time: d.last_access_time,
        last_write_time: d.last_write_time,
        file_size_high: d.file_size_high,
        file_size_low: d.file_size_low,
        vol: d.volume_serial_number,
        idxhi: d.file_index_high,
        idxlo: d.file_index_low,
        reparse_tag: reparse_tag,
    }, nil)
}

//x:linkname new_file_stat_from_win32_file_attribute_data os.newFileStatFromWin32FileAttributeData
// new_file_stat_from_win32_file_attribute_data copies all required information
// from syscall.Win32FileAttributeData d into the newly created fileStat.
function new_file_stat_from_win32_file_attribute_data(d: &syscall::Win32FileAttributeData) -> &FileStat {
    return &FileStat {
        file_attributes: d.file_attributes,
        creation_time: d.creation_time,
        last_access_time: d.last_access_time,
        last_write_time: d.last_write_time,
        file_size_high: d.file_size_high,
        file_size_low: d.file_size_low,
    }
}

//x:linkname new_file_stat_from_file_id_both_dir_info os.newFileStatFromFileIDBothDirInfo
// new_file_stat_from_file_id_both_dir_info copies all required information
// from windows.FILE_ID_BOTH_DIR_INFO d into the newly created fileStat.
function new_file_stat_from_file_id_both_dir_info(d: &windows::FILE_ID_BOTH_DIR_INFO) -> &FileStat {
    return &FileStat {
        file_attributes: d.file_attributes,
        creation_time: d.creation_time,
        last_access_time: d.last_access_time,
        last_write_time: d.last_write_time,
        file_size_high: (d.end_of_file >> 32) as uint32,
        file_size_low: d.end_of_file as uint32,
        reparse_tag: d.ea_size,
        idxhi: (d.file_id >> 32) as uint32,
        idxlo: d.file_id as uint32,
    }
}

//x:linkname new_file_stat_from_file_full_dir_info os.newFileStatFromFileFullDirInfo
// new_file_stat_from_file_full_dir_info copies all required information
// from windows.FILE_FULL_DIR_INFO d into the newly created fileStat.
function new_file_stat_from_file_full_dir_info(d: &windows::FILE_FULL_DIR_INFO) -> &FileStat {
    return &FileStat {
        file_attributes: d.file_attributes,
        creation_time: d.creation_time,
        last_access_time: d.last_access_time,
        last_write_time: d.last_write_time,
        file_size_high: (d.end_of_file >> 32) as uint32,
        file_size_low: d.end_of_file as uint32,
        reparse_tag: d.ea_size,
    }
}

//x:linkname new_file_stat_from_win32finddata os.newFileStatFromWin32finddata
// new_file_stat_from_win32finddata copies all required information
// from syscall.Win32finddata d into the newly created fileStat.
function new_file_stat_from_win32finddata(d: &syscall::Win32finddata) -> &FileStat {
    let mutable fs = &FileStat {
        file_attributes: d.file_attributes,
        creation_time: d.creation_time,
        last_access_time: d.last_access_time,
        last_write_time: d.last_write_time,
        file_size_high: d.file_size_high,
        file_size_low: d.file_size_low,
    }
    if d.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT != 0 {
        fs.reparse_tag = d.reserved0
    }
    return fs
}

// FileStat.is_reparse_tag_name_surrogate determines whether a tag's associated
// reparse point is a surrogate for another named entity (for example, a mounted folder).
// See https://learn.microsoft.com/en-us/windows/win32/api/winnt/nf-winnt-isreparsetagnamesurrogate
// and https://learn.microsoft.com/en-us/windows/win32/fileio/reparse-point-tags.
function (fs: &FileStat).is_reparse_tag_name_surrogate() -> boolean {
    return fs.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT != 0 and fs.reparse_tag & 0x20000000 != 0
}

export function (fs: &FileStat).size() -> int64 {
    return ((fs.file_size_high as int64) << 32) + (fs.file_size_low as int64)
}

let mutable winsymlink = godebug::new("winsymlink")

export function (mutable fs: &FileStat).mode() -> FileMode {
    let mutable m = fs.mode_inner()
    if winsymlink.value() == "0" {
        let old = fs.mode_pre_go1_23()
        if old != m {
            winsymlink.inc_non_default()
            m = old
        }
    }
    return m
}

function (mutable fs: &FileStat).mode_inner() -> FileMode {
    let mutable m: FileMode = 0
    if fs.file_attributes & syscall::FILE_ATTRIBUTE_READONLY != 0 {
        m |= 0o444
    } else {
        m |= 0o666
    }
    if not fs.is_reparse_tag_name_surrogate() {
        if fs.file_attributes & syscall::FILE_ATTRIBUTE_DIRECTORY != 0 {
            m |= MODE_DIR | 0o111
        }
        when fs.filetype is {
            syscall::FILE_TYPE_PIPE => {
                m |= MODE_NAMED_PIPE
            }
            syscall::FILE_TYPE_CHAR => {
                m |= MODE_DEVICE | MODE_CHAR_DEVICE
            }
        }
    }
    if fs.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT != 0 {
        when fs.reparse_tag is {
            syscall::IO_REPARSE_TAG_SYMLINK => {
                m |= MODE_SYMLINK
            }
            windows::IO_REPARSE_TAG_AF_UNIX => {
                m |= MODE_SOCKET
            }
            windows::IO_REPARSE_TAG_DEDUP => {
            }
            _ => {
                m |= MODE_IRREGULAR
            }
        }
    }
    return m
}

// FileStat.mode_pre_go1_23 returns the FileMode for the fileStat, using the pre-Go 1.23
// logic for determining the file mode.
// The logic is subtle and not well-documented, so it is better to keep it
// separate from the new logic.
function (fs: &FileStat).mode_pre_go1_23() -> FileMode {
    let mutable m: FileMode = 0
    if fs.file_attributes & syscall::FILE_ATTRIBUTE_READONLY != 0 {
        m |= 0o444
    } else {
        m |= 0o666
    }
    if fs.reparse_tag == syscall::IO_REPARSE_TAG_SYMLINK or fs.reparse_tag == windows::IO_REPARSE_TAG_MOUNT_POINT {
        return m | MODE_SYMLINK
    }
    if fs.file_attributes & syscall::FILE_ATTRIBUTE_DIRECTORY != 0 {
        m |= MODE_DIR | 0o111
    }
    when fs.filetype is {
        syscall::FILE_TYPE_PIPE => {
            m |= MODE_NAMED_PIPE
        }
        syscall::FILE_TYPE_CHAR => {
            m |= MODE_DEVICE | MODE_CHAR_DEVICE
        }
    }
    if fs.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT != 0 {
        if fs.reparse_tag == windows::IO_REPARSE_TAG_AF_UNIX {
            m |= MODE_SOCKET
        }
        if m & MODE_TYPE == 0 {
            if fs.reparse_tag == windows::IO_REPARSE_TAG_DEDUP {
            } else {
                m |= MODE_IRREGULAR
            }
        }
    }
    return m
}

export function (mutable fs: &FileStat).mod_time() -> time::Time {
    return time::unix(0, fs.last_write_time.nanoseconds())
}

// FileStat.sys returns syscall.Win32FileAttributeData for file fs.
export function (fs: &FileStat).sys() -> any {
    return &syscall::Win32FileAttributeData {
        file_attributes: fs.file_attributes,
        creation_time: fs.creation_time,
        last_access_time: fs.last_access_time,
        last_write_time: fs.last_write_time,
        file_size_high: fs.file_size_high,
        file_size_low: fs.file_size_low,
    }
}

function (mutable fs: &FileStat).load_file_id() -> Error {
    fs.mutex.lock()
    defer fs.mutex.unlock()
    if fs.path == "" {
        return nil
    }
    let mutable path: string = ""
    if fs.append_name_to_path {
        path = fix_long_path(fs.path + "\\" + fs.name_field)
    } else {
        path = fs.path
    }
    let (pathp, mutable err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return err
    }
    let attrs = (syscall::FILE_FLAG_BACKUP_SEMANTICS | syscall::FILE_FLAG_OPEN_REPARSE_POINT) as uint32
    let (h, _re_0_1) = syscall::create_file(pathp, 0, 0, nil, syscall::OPEN_EXISTING, attrs, 0)
    err = _re_0_1
    if err != nil {
        return err
    }
    defer syscall::close_handle(h)
    let mutable i = syscall::ByHandleFileInformation {}
    err = syscall::get_file_information_by_handle(h, &i)
    if err != nil {
        return err
    }
    fs.path = ""
    fs.vol = i.volume_serial_number
    fs.idxhi = i.file_index_high
    fs.idxlo = i.file_index_low
    return nil
}

// FileStat.save_info_from_path saves full path of the file to be used by os.SameFile later,
// and set name from path.
function (mutable fs: &FileStat).save_info_from_path(path: string) -> Error {
    fs.path = path
    if not filepathlite::is_abs(fs.path) {
        let mutable err: Error = nil
        (fs.path, err) = syscall::full_path(fs.path)
        if err != nil {
            return &PathError { op: "FullPath", path: path, err: err }
        }
    }
    fs.name_field = filepathlite::base(path)
    return nil
}

//x:linkname same_file_inner os.sameFile
function same_file_inner(mutable fs1: &FileStat, mutable fs2: &FileStat) -> boolean {
    let mutable e = fs1.load_file_id()
    if e != nil {
        return false
    }
    e = fs2.load_file_id()
    if e != nil {
        return false
    }
    return fs1.vol == fs2.vol and fs1.idxhi == fs2.idxhi and fs1.idxlo == fs2.idxlo
}

//x:linkname atime_inner os.atime
// For testing.
function atime_inner(fi: FileInfo) -> time::Time {
    return time::unix(0, (assert_as<&syscall::Win32FileAttributeData>(fi.sys())).last_access_time.nanoseconds())
}
