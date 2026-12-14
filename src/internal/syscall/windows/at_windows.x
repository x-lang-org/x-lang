// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/at_windows.go
module windows

import internal.oserror
import internal.stringslite
import runtime
import structs
import syscall
import unsafe

// Openat flags supported by syscall.Open.
export const O_DIRECTORY = 0x04000

export const O_NOFOLLOW_ANY = 0x200000000

export const O_WRITE_ATTRS = 0x800000000

//go:linkname openat internal/syscall/windows.Openat
export function openat(dirfd: syscall::Handle, name: string, flag: uint64, perm: uint32) -> (syscall::Handle, Error) {
    if name.length() == 0 {
        return (syscall::INVALID_HANDLE, syscall::ERROR_FILE_NOT_FOUND)
    }
    let mutable access: uint32 = 0
    let mutable options: uint32 = 0
    let file_flags = (flag as uint32) & FILE_FLAGS_MASK
    if file_flags & ~(VALID_FILE_FLAGS_MASK as uint32) != 0 {
        return (syscall::INVALID_HANDLE, oserror::err_invalid)
    }
    if file_flags & O_FILE_FLAG_OVERLAPPED == 0 {
        options |= FILE_SYNCHRONOUS_IO_NONALERT
    }
    if file_flags & O_FILE_FLAG_DELETE_ON_CLOSE != 0 {
        access |= DELETE
    }
    let set_option_flag = function(nt_flag: uint32, win32_flag: uint32) {
        if file_flags & win32_flag != 0 {
            options |= nt_flag
        }
    }
    set_option_flag(FILE_NO_INTERMEDIATE_BUFFERING, O_FILE_FLAG_NO_BUFFERING)
    set_option_flag(FILE_WRITE_THROUGH, O_FILE_FLAG_WRITE_THROUGH)
    set_option_flag(FILE_SEQUENTIAL_ONLY, O_FILE_FLAG_SEQUENTIAL_SCAN)
    set_option_flag(FILE_RANDOM_ACCESS, O_FILE_FLAG_RANDOM_ACCESS)
    set_option_flag(FILE_OPEN_FOR_BACKUP_INTENT, O_FILE_FLAG_BACKUP_SEMANTICS)
    set_option_flag(FILE_SESSION_AWARE, O_FILE_FLAG_SESSION_AWARE)
    set_option_flag(FILE_DELETE_ON_CLOSE, O_FILE_FLAG_DELETE_ON_CLOSE)
    set_option_flag(FILE_OPEN_NO_RECALL, O_FILE_FLAG_OPEN_NO_RECALL)
    set_option_flag(FILE_OPEN_REPARSE_POINT, O_FILE_FLAG_OPEN_REPARSE_POINT)
    when flag & (syscall::O_RDONLY | syscall::O_WRONLY | syscall::O_RDWR) is {
        syscall::O_RDONLY => {
            access |= FILE_GENERIC_READ
        }
        syscall::O_WRONLY => {
            access |= FILE_GENERIC_WRITE
            options |= FILE_NON_DIRECTORY_FILE
        }
        syscall::O_RDWR => {
            access |= FILE_GENERIC_READ | FILE_GENERIC_WRITE
            options |= FILE_NON_DIRECTORY_FILE
        }
        _ => {
            access |= SYNCHRONIZE
        }
    }
    if flag & syscall::O_CREAT != 0 {
        access |= FILE_GENERIC_WRITE
    }
    if file_flags & O_FILE_FLAG_NO_BUFFERING != 0 {
        access &= ~(FILE_APPEND_DATA as uint32)
    }
    if flag & syscall::O_APPEND != 0 {
        access |= FILE_APPEND_DATA
        if flag & syscall::O_TRUNC == 0 {
            access &= ~(FILE_WRITE_DATA as uint32)
        }
    }
    if flag & O_DIRECTORY != 0 {
        options |= FILE_DIRECTORY_FILE
        access |= FILE_LIST_DIRECTORY
    }
    if flag & syscall::O_SYNC != 0 {
        options |= FILE_WRITE_THROUGH
    }
    if flag & O_WRITE_ATTRS != 0 {
        access |= FILE_WRITE_ATTRIBUTES
    }
    access |= STANDARD_RIGHTS_READ | FILE_READ_ATTRIBUTES | FILE_READ_EA
    let mutable obj_attrs = &OBJECT_ATTRIBUTES {}
    if flag & O_NOFOLLOW_ANY != 0 {
        obj_attrs.attributes |= OBJ_DONT_REPARSE
    }
    if flag & syscall::O_CLOEXEC == 0 {
        obj_attrs.attributes |= OBJ_INHERIT
    }
    if file_flags & O_FILE_FLAG_POSIX_SEMANTICS == 0 {
        obj_attrs.attributes |= OBJ_CASE_INSENSITIVE
    }
    {
        let err = obj_attrs.init(dirfd, name)
        if err != nil {
            return (syscall::INVALID_HANDLE, err)
        }
    }
    let mutable disposition: uint32 = 0
    when {
        flag & (syscall::O_CREAT | syscall::O_EXCL) == (syscall::O_CREAT | syscall::O_EXCL) => {
            disposition = FILE_CREATE
            options |= FILE_OPEN_REPARSE_POINT
        }
        flag & syscall::O_CREAT == syscall::O_CREAT => {
            disposition = FILE_OPEN_IF
        }
        _ => {
            disposition = FILE_OPEN
        }
    }
    let mutable file_attrs = FILE_ATTRIBUTE_NORMAL as uint32
    if perm & syscall::S_IWRITE == 0 {
        file_attrs = FILE_ATTRIBUTE_READONLY
    }
    let mutable h: syscall::Handle = 0
    let mutable err: Error = nil
    if test_openat_fallback and flag & O_NOFOLLOW_ANY != 0 {
        err = STATUS_INVALID_PARAMETER
    } else {
        err = nt_create_file(&h, SYNCHRONIZE | access, obj_attrs, &IO_STATUS_BLOCK {}, nil, file_attrs, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, disposition, FILE_OPEN_FOR_BACKUP_INTENT | options, nil, 0)
    }
    if err == STATUS_INVALID_PARAMETER and flag & O_NOFOLLOW_ANY != 0 {
        (h, err) = openat_fallback(name, SYNCHRONIZE | access, *obj_attrs, file_attrs, disposition, FILE_OPEN_FOR_BACKUP_INTENT | options)
    }
    if err != nil {
        return (h, nt_create_file_error(err, flag))
    }
    if flag & syscall::O_TRUNC != 0 {
        err = syscall::ftruncate(h, 0)
        if err == ERROR_INVALID_PARAMETER {
            {
                let (t, err1) = syscall::get_file_type(h)
                if err1 == nil and (t == syscall::FILE_TYPE_PIPE or t == syscall::FILE_TYPE_CHAR) {
                    err = nil
                }
            }
        }
        if err != nil {
            syscall::close_handle(h)
            return (syscall::INVALID_HANDLE, err)
        }
    }
    return (h, nil)
}

//go:linkname test_openat_fallback internal/syscall/windows.TestOpenatFallback
// test_openat_fallback should only be used for testing purposes.
// When set, Openat simulates a system that does not support OBJ_DONT_REPARSE.
export let mutable test_openat_fallback: boolean

//go:linkname openat_fallback internal/syscall/windows.openatFallback
// openat_fallback implements O_NOFOLLOW_ANY for a single path component on
// Windows versions that do not support OBJ_DONT_REPARSE (including Windows 10
// build 10240). See go.dev/issue/78131.
function openat_fallback(name: string, access: uint32, mutable attrs: OBJECT_ATTRIBUTES, file_attrs: uint32, disposition: uint32, options: uint32) -> (syscall::Handle, Error) {
    if attrs.root_directory == 0 or name == ".." or stringslite::index_byte(name, '\\') >= 0 or stringslite::index_byte(name, '/') >= 0 or stringslite::index_byte(name, ':') >= 0 {
        return (syscall::INVALID_HANDLE, STATUS_INVALID_PARAMETER)
    }
    attrs.attributes &= ~(OBJ_DONT_REPARSE as uint32)
    let mutable h: syscall::Handle = 0
    let mutable err = nt_create_file(&h, access, &attrs, &IO_STATUS_BLOCK {}, nil, file_attrs, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, disposition, (options | FILE_OPEN_REPARSE_POINT) & ~(FILE_DELETE_ON_CLOSE as uint32), nil, 0)
    if err != nil {
        return (syscall::INVALID_HANDLE, err)
    }
    if options & FILE_OPEN_REPARSE_POINT == 0 {
        let mutable info = syscall::ByHandleFileInformation {}
        err = syscall::get_file_information_by_handle(h, &info)
        if err == nil and info.file_attributes & syscall::FILE_ATTRIBUTE_REPARSE_POINT != 0 {
            err = STATUS_REPARSE_POINT_ENCOUNTERED
        }
        if err != nil {
            syscall::close_handle(h)
            return (syscall::INVALID_HANDLE, err)
        }
    }
    if options & FILE_DELETE_ON_CLOSE == 0 {
        return (h, nil)
    }
    defer syscall::close_handle(h)
    attrs.root_directory = h
    attrs.object_name = &NTUnicodeString {}
    let mutable dh: syscall::Handle = 0
    err = nt_open_file(&dh, access, &attrs, &IO_STATUS_BLOCK {}, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, options | FILE_OPEN_REPARSE_POINT)
    if err != nil {
        return (syscall::INVALID_HANDLE, err)
    }
    return (dh, nil)
}

//go:linkname nt_create_file_error internal/syscall/windows.ntCreateFileError
// nt_create_file_error maps error returns from NTCreateFile to user-visible errors.
function nt_create_file_error(err: Error, flag: uint64) -> Error {
    let (s, ok) = try_as<NTStatus>(err)
    if not ok {
        return err
    }
    when s is {
        STATUS_REPARSE_POINT_ENCOUNTERED => {
            return syscall::ELOOP
        }
        STATUS_NOT_A_DIRECTORY => {
            if flag & O_DIRECTORY != 0 {
                return syscall::ENOTDIR
            }
        }
        STATUS_FILE_IS_A_DIRECTORY => {
            return syscall::EISDIR
        }
        STATUS_OBJECT_NAME_COLLISION => {
            return syscall::EEXIST
        }
    }
    return s.errno()
}

//go:linkname mkdirat internal/syscall/windows.Mkdirat
export function mkdirat(dirfd: syscall::Handle, name: string, mode: uint32) -> Error {
    let mutable obj_attrs = &OBJECT_ATTRIBUTES {}
    {
        let err = obj_attrs.init(dirfd, name)
        if err != nil {
            return err
        }
    }
    let mutable h: syscall::Handle = 0
    let err = nt_create_file(&h, FILE_GENERIC_READ, obj_attrs, &IO_STATUS_BLOCK {}, nil, syscall::FILE_ATTRIBUTE_NORMAL, syscall::FILE_SHARE_READ | syscall::FILE_SHARE_WRITE | syscall::FILE_SHARE_DELETE, FILE_CREATE, FILE_DIRECTORY_FILE | FILE_OPEN_REPARSE_POINT, nil, 0)
    if err != nil {
        return nt_create_file_error(err, 0)
    }
    syscall::close_handle(h)
    return nil
}

//go:linkname deleteat internal/syscall/windows.Deleteat
export function deleteat(dirfd: syscall::Handle, name: string, options: uint32) -> Error {
    if name == "." {
        return syscall::EINVAL
    }
    let mutable obj_attrs = &OBJECT_ATTRIBUTES {}
    {
        let err = obj_attrs.init(dirfd, name)
        if err != nil {
            return err
        }
    }
    let mutable h: syscall::Handle = 0
    let mutable err = nt_open_file(&h, FILE_READ_ATTRIBUTES | DELETE, obj_attrs, &IO_STATUS_BLOCK {}, FILE_SHARE_DELETE | FILE_SHARE_READ | FILE_SHARE_WRITE, FILE_OPEN_REPARSE_POINT | FILE_OPEN_FOR_BACKUP_INTENT | options)
    if err != nil {
        {
            let (nt_status, ok) = try_as<NTStatus>(err)
            if not ok or nt_status != STATUS_ACCESS_DENIED {
                return nt_create_file_error(err, 0)
            }
        }
        err = nt_open_file(&h, DELETE, obj_attrs, &IO_STATUS_BLOCK {}, FILE_SHARE_DELETE | FILE_SHARE_READ | FILE_SHARE_WRITE, FILE_OPEN_REPARSE_POINT | FILE_OPEN_FOR_BACKUP_INTENT | options)
        if err != nil {
            return nt_create_file_error(err, 0)
        }
    }
    defer syscall::close_handle(h)
    if test_deleteat_fallback {
        return deleteat_fallback(h)
    }
    const FILE_DISPOSITION_INFORMATION_EX_1 = 64
    err = nt_set_information_file(h, &IO_STATUS_BLOCK {}, (&FILE_DISPOSITION_INFORMATION_EX { flags: FILE_DISPOSITION_DELETE | FILE_DISPOSITION_POSIX_SEMANTICS | FILE_DISPOSITION_IGNORE_READONLY_ATTRIBUTE }) as unsafe::Pointer, unsafe::sizeof(FILE_DISPOSITION_INFORMATION_EX {}) as uint32, FILE_DISPOSITION_INFORMATION_EX_1)
    when err is {
        nil => {
            return nil
        }
        STATUS_INVALID_INFO_CLASS | STATUS_INVALID_PARAMETER | STATUS_NOT_SUPPORTED => {
            return deleteat_fallback(h)
        }
        _ => {
            return (assert_as<NTStatus>(err)).errno()
        }
    }
}

//go:linkname test_deleteat_fallback internal/syscall/windows.TestDeleteatFallback
// test_deleteat_fallback should only be used for testing purposes.
// When set, `deleteat` uses the fallback path unconditionally.
export let mutable test_deleteat_fallback: boolean

//go:linkname deleteat_fallback internal/syscall/windows.deleteatFallback
// deleteat_fallback is a deleteat implementation that strives
// for compatibility with older Windows versions and file systems
// over performance.
function deleteat_fallback(h: syscall::Handle) -> Error {
    let mutable data = syscall::ByHandleFileInformation {}
    {
        let err = syscall::get_file_information_by_handle(h, &data)
        if err == nil and data.file_attributes & syscall::FILE_ATTRIBUTE_READONLY != 0 {
            let (wh, mutable err) = re_open_file(h, FILE_WRITE_ATTRIBUTES, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, syscall::FILE_FLAG_OPEN_REPARSE_POINT | syscall::FILE_FLAG_BACKUP_SEMANTICS)
            if err != nil {
                return err
            }
            err = set_file_information_by_handle(wh, FILE_BASIC_INFO_inner, (&FILE_BASIC_INFO { file_attributes: data.file_attributes & ~(FILE_ATTRIBUTE_READONLY as uint32) }) as unsafe::Pointer, unsafe::sizeof(FILE_BASIC_INFO {}) as uint32)
            syscall::close_handle(wh)
            if err != nil {
                return err
            }
        }
    }
    return set_file_information_by_handle(h, FILE_DISPOSITION_INFO_inner, (&FILE_DISPOSITION_INFO { delete_file: 1 }) as unsafe::Pointer, unsafe::sizeof(FILE_DISPOSITION_INFO {}) as uint32)
}

//go:linkname renameat internal/syscall/windows.Renameat
export function renameat(olddirfd: syscall::Handle, oldpath: string, newdirfd: syscall::Handle, newpath: string) -> Error {
    let mutable obj_attrs = &OBJECT_ATTRIBUTES {}
    {
        let err = obj_attrs.init(olddirfd, oldpath)
        if err != nil {
            return err
        }
    }
    let mutable h: syscall::Handle = 0
    let mutable err = nt_open_file(&h, SYNCHRONIZE | DELETE, obj_attrs, &IO_STATUS_BLOCK {}, FILE_SHARE_DELETE | FILE_SHARE_READ | FILE_SHARE_WRITE, FILE_OPEN_REPARSE_POINT | FILE_OPEN_FOR_BACKUP_INTENT | FILE_SYNCHRONOUS_IO_NONALERT)
    if err != nil {
        return nt_create_file_error(err, 0)
    }
    defer syscall::close_handle(h)
    let mutable rename_info_ex = FILE_RENAME_INFORMATION_EX { flags: FILE_RENAME_REPLACE_IF_EXISTS | FILE_RENAME_POSIX_SEMANTICS, root_directory: newdirfd }
    let mutable p16: [uint16] = nil
    (p16, err) = syscall::utf16_from_string(newpath)
    if err != nil {
        return err
    }
    if p16.length() > rename_info_ex.file_name.length() {
        return syscall::EINVAL
    }
    rename_info_ex.file_name[..].copy_from(p16)
    rename_info_ex.file_name_length = ((p16.length() - 1) * 2) as uint32
    const FILE_RENAME_INFORMATION_1 = 10
    const FILE_RENAME_INFORMATION_EX_1 = 65
    err = nt_set_information_file(h, &IO_STATUS_BLOCK {}, (&rename_info_ex) as unsafe::Pointer, unsafe::sizeof(FILE_RENAME_INFORMATION_EX {}) as uint32, FILE_RENAME_INFORMATION_EX_1)
    if err == nil {
        return nil
    }
    let mutable rename_info = FILE_RENAME_INFORMATION { replace_if_exists: 1, root_directory: newdirfd }
    rename_info.file_name[..].copy_from(p16)
    rename_info.file_name_length = rename_info_ex.file_name_length
    err = nt_set_information_file(h, &IO_STATUS_BLOCK {}, (&rename_info) as unsafe::Pointer, unsafe::sizeof(FILE_RENAME_INFORMATION {}) as uint32, FILE_RENAME_INFORMATION_1)
    {
        let (st, ok) = try_as<NTStatus>(err)
        if ok {
            return st.errno()
        }
    }
    return err
}

//go:linkname linkat internal/syscall/windows.Linkat
export function linkat(olddirfd: syscall::Handle, oldpath: string, newdirfd: syscall::Handle, newpath: string) -> Error {
    let mutable obj_attrs = &OBJECT_ATTRIBUTES {}
    {
        let err = obj_attrs.init(olddirfd, oldpath)
        if err != nil {
            return err
        }
    }
    let mutable h: syscall::Handle = 0
    let mutable err = nt_open_file(&h, SYNCHRONIZE | FILE_WRITE_ATTRIBUTES, obj_attrs, &IO_STATUS_BLOCK {}, FILE_SHARE_DELETE | FILE_SHARE_READ | FILE_SHARE_WRITE, FILE_OPEN_REPARSE_POINT | FILE_OPEN_FOR_BACKUP_INTENT | FILE_SYNCHRONOUS_IO_NONALERT)
    if err != nil {
        return nt_create_file_error(err, 0)
    }
    defer syscall::close_handle(h)
    let mutable link_info = FILE_LINK_INFORMATION { root_directory: newdirfd }
    let mutable p16: [uint16] = nil
    (p16, err) = syscall::utf16_from_string(newpath)
    if err != nil {
        return err
    }
    if p16.length() > link_info.file_name.length() {
        return syscall::EINVAL
    }
    link_info.file_name[..].copy_from(p16)
    link_info.file_name_length = ((p16.length() - 1) * 2) as uint32
    const FILE_LINK_INFORMATION_1 = 11
    err = nt_set_information_file(h, &IO_STATUS_BLOCK {}, (&link_info) as unsafe::Pointer, unsafe::sizeof(FILE_LINK_INFORMATION {}) as uint32, FILE_LINK_INFORMATION_1)
    {
        let (st, ok) = try_as<NTStatus>(err)
        if ok {
            return st.errno()
        }
    }
    return err
}

// SymlinkatFlags configure Symlinkat.
// Symbolic links have two properties: They may be directory or file links,
// and they may be absolute or relative.
// The Windows API defines flags describing these properties
// (SYMBOLIC_LINK_FLAG_DIRECTORY and SYMLINK_FLAG_RELATIVE),
// but the flags are passed to different system calls and
// do not have distinct values, so we define our own enumeration
// that permits expressing both.
export type SymlinkatFlags = uint

export const SYMLINKAT_DIRECTORY = 1

export const SYMLINKAT_RELATIVE = 2

//go:linkname symlinkat internal/syscall/windows.Symlinkat
export function symlinkat(oldname: string, newdirfd: syscall::Handle, newname: string, flags: SymlinkatFlags) -> Error {
    return with_privilege("SeCreateSymbolicLinkPrivilege", function() -> Error {
        return symlinkat_inner(oldname, newdirfd, newname, flags)
    })
}

//go:linkname symlinkat_inner internal/syscall/windows.symlinkat
function symlinkat_inner(oldname: string, newdirfd: syscall::Handle, newname: string, flags: SymlinkatFlags) -> Error {
    let (mutable oldnameu16, mutable err) = syscall::utf16_from_string(oldname)
    if err != nil {
        return err
    }
    oldnameu16 = oldnameu16[..<oldnameu16.length() - 1]
    let mutable options: uint32 = 0
    if flags & SYMLINKAT_DIRECTORY != 0 {
        options |= FILE_DIRECTORY_FILE
    } else {
        options |= FILE_NON_DIRECTORY_FILE
    }
    let mutable obj_attrs = &OBJECT_ATTRIBUTES {}
    {
        let err = obj_attrs.init(newdirfd, newname)
        if err != nil {
            return err
        }
    }
    let mutable h: syscall::Handle = 0
    err = nt_create_file(&h, SYNCHRONIZE | FILE_WRITE_ATTRIBUTES | DELETE, obj_attrs, &IO_STATUS_BLOCK {}, nil, syscall::FILE_ATTRIBUTE_NORMAL, 0, FILE_CREATE, FILE_OPEN_REPARSE_POINT | FILE_OPEN_FOR_BACKUP_INTENT | FILE_SYNCHRONOUS_IO_NONALERT | options, nil, 0)
    if err != nil {
        return nt_create_file_error(err, 0)
    }
    defer syscall::close_handle(h)
    // https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_reparse_data_buffer
    struct ReparseDataBufferT {
        _host_layout: structs::HostLayout,
        export reparse_tag: uint32,
        export reparse_data_length: uint16,
        export reserved: uint16,
        export substitute_name_offset: uint16,
        export substitute_name_length: uint16,
        export print_name_offset: uint16,
        export print_name_length: uint16,
        export flags: uint32,
    }
    const HEADER_SIZE = unsafe::offsetof(ReparseDataBufferT {}.substitute_name_offset) as uint16
    const BUFFER_SIZE = unsafe::sizeof(ReparseDataBufferT {}) as uint16
    let mutable rdbbuf = ([byte])::with_length(BUFFER_SIZE + ((2 * oldnameu16.length()) as uint16))
    let mutable rdb = (&rdbbuf[0]) as unsafe::Pointer as &ReparseDataBufferT
    rdb.reparse_tag = syscall::IO_REPARSE_TAG_SYMLINK
    rdb.reparse_data_length = (rdbbuf.length() as uint16) - (HEADER_SIZE as uint16)
    rdb.substitute_name_offset = 0
    rdb.substitute_name_length = (2 * oldnameu16.length()) as uint16
    rdb.print_name_offset = 0
    rdb.print_name_length = rdb.substitute_name_length
    if flags & SYMLINKAT_RELATIVE != 0 {
        rdb.flags = SYMLINK_FLAG_RELATIVE
    }
    let namebuf = rdbbuf[BUFFER_SIZE..]
    namebuf.copy_from(unsafe::string((&oldnameu16[0]) as unsafe::Pointer as &byte, 2 * oldnameu16.length()))
    let mutable bytes_returned: uint32 = 0
    err = syscall::device_io_control(h, FSCTL_SET_REPARSE_POINT, &rdbbuf[0], rdbbuf.length() as uint32, nil, 0, &bytes_returned, nil)
    if err != nil {
        // Creating the symlink has failed, so try to remove the file.
        const FILE_DISPOSITION_INFORMATION_1 = 13
        nt_set_information_file(h, &IO_STATUS_BLOCK {}, (&FILE_DISPOSITION_INFORMATION { delete_file: 1 }) as unsafe::Pointer, unsafe::sizeof(FILE_DISPOSITION_INFORMATION {}) as uint32, FILE_DISPOSITION_INFORMATION_1)
        return err
    }
    return nil
}

//go:linkname with_privilege internal/syscall/windows.withPrivilege
// with_privilege temporariliy acquires the named privilege and runs f.
// If the privilege cannot be acquired it runs f anyway,
// which should fail with an appropriate error.
function with_privilege(privilege: string, f: () -> Error) -> Error {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    let mutable err = impersonate_self(SECURITY_IMPERSONATION)
    if err != nil {
        return f()
    }
    defer revert_to_self()
    let mutable cur_thread: syscall::Handle = 0
    (cur_thread, err) = get_current_thread()
    if err != nil {
        return f()
    }
    let mutable token: syscall::Token = 0
    err = open_thread_token(cur_thread, syscall::TOKEN_QUERY | TOKEN_ADJUST_PRIVILEGES, false, &token)
    if err != nil {
        return f()
    }
    defer syscall::close_handle(token as syscall::Handle)
    let mutable priv_str: &uint16 = nil
    (priv_str, err) = syscall::utf16_ptr_from_string(privilege)
    if err != nil {
        return f()
    }
    let mutable token_priv = TOKEN_PRIVILEGES {}
    err = lookup_privilege_value(nil, priv_str, &token_priv.privileges[0].luid)
    if err != nil {
        return f()
    }
    token_priv.privilege_count = 1
    token_priv.privileges[0].attributes = SE_PRIVILEGE_ENABLED
    err = adjust_token_privileges(token, false, &token_priv, 0, nil, nil)
    if err != nil {
        return f()
    }
    return f()
}
