// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/os/root_windows.go
module os

import errors
import internal.filepathlite
import internal.stringslite
import internal.syscall.windows
import runtime
import syscall
import time
import unsafe

//go:linkname root_clean_path os.rootCleanPath
// root_clean_path uses GetFullPathName to perform lexical path cleaning.
// On Windows, file names are lexically cleaned at the start of a file operation.
// For example, on Windows the path `a\..\b` is exactly equivalent to `b` alone,
// even if `a` does not exist or is not a directory.
// We use the Windows API function GetFullPathName to perform this cleaning.
// We could do this ourselves, but there are a number of subtle behaviors here,
// and deferring to the OS maintains consistency.
// (For example, `a\.\` cleans to `a\`.)
// GetFullPathName operates on absolute paths, and our input path is relative.
// We make the path absolute by prepending a fixed prefix of \\?\?\.
// We want to detect paths which use .. components to escape the root.
// We do this by ensuring the cleaned path still begins with \\?\?\.
// We catch the corner case of a path which includes a ..\?\. component
// by rejecting any input paths which contain a ?, which is not a valid character
// in a Windows filename.
function root_clean_path(mutable s: string, prefix: [string], suffix: [string]) -> (string, Error) {
    if stringslite::index_byte(s, '?') >= 0 {
        return ("", windows::ERROR_INVALID_NAME)
    }
    const FIXED_PREFIX = "\\\\?\\?"
    let mutable buf = FIXED_PREFIX as [byte]
    for p in prefix {
        buf = buf.appending('\\')
        buf = buf.extend(p as [byte])
    }
    buf = buf.appending('\\')
    buf = buf.extend(s as [byte])
    for p in suffix {
        buf = buf.appending('\\')
        buf = buf.extend(p as [byte])
    }
    s = buf as string
    let mutable err: Error = nil
    (s, err) = syscall::full_path(s)
    if err != nil {
        return ("", err)
    }
    let mutable ok: boolean = false
    (s, ok) = stringslite::cut_prefix(s, FIXED_PREFIX)
    if not ok {
        return ("", err_path_escapes)
    }
    s = stringslite::trim_prefix(s, "\\")
    if s == "" {
        s = "."
    }
    if not filepathlite::is_local(s) {
        return ("", err_path_escapes)
    }
    return (s, nil)
}

// SysfdType is the native type of a file handle
// (int on Unix, syscall.Handle on Windows),
// permitting helper functions to be written portably.
alias SysfdType = syscall::Handle

//go:linkname open_root_nolog os.openRootNolog
// open_root_nolog is OpenRoot.
function open_root_nolog(name: string) -> (&Root, Error) {
    if name == "" {
        return (nil, &PathError { op: "open", path: name, err: syscall::ENOENT })
    }
    let path = fix_long_path(name)
    let (fd, err) = syscall::open(path, syscall::O_RDONLY | syscall::O_CLOEXEC, 0)
    if err != nil {
        return (nil, &PathError { op: "open", path: name, err: err })
    }
    return new_root(fd, name)
}

//go:linkname new_root os.newRoot
// new_root returns a new Root.
// If fd is not a directory, it closes it and returns an error.
function new_root(fd: syscall::Handle, name: string) -> (&Root, Error) {
    let mutable fi = syscall::ByHandleFileInformation {}
    let err = syscall::get_file_information_by_handle(fd, &fi)
    if err == nil and fi.file_attributes & syscall::FILE_ATTRIBUTE_DIRECTORY == 0 {
        syscall::close_handle(fd)
        return (nil, &PathError { op: "open", path: name, err: errors::new("not a directory") })
    }
    let r = &Root { root: &Root_inner { fd: fd, name_field: name } }
    runtime::set_finalizer(r.root, (&Root_inner)::close)
    return (r, nil)
}

//go:linkname open_root_in_root os.openRootInRoot
// open_root_in_root is Root.OpenRoot.
function open_root_in_root(mutable r: &Root, name: string) -> (&Root, Error) {
    let (fd, err) = do_in_root(r, name, 0, nil, function(parent: syscall::Handle, name: string, ends_in_slash: boolean) -> (syscall::Handle, Error) {
        return root_open_dir(parent, name)
    })
    if err != nil {
        return (nil, &PathError { op: "openat", path: name, err: err })
    }
    return new_root(fd, join_path(r.name(), name))
}

//go:linkname root_open_file_nolog os.rootOpenFileNolog
// root_open_file_nolog is Root.OpenFile.
function root_open_file_nolog(mutable root: &Root, name: string, mutable flag: integer, perm: FileMode) -> (&File, Error) {
    let (fd, err) = do_in_root(root, name, DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH, nil, function(parent: syscall::Handle, name: string, ends_in_slash: boolean) -> (syscall::Handle, Error) {
        if ends_in_slash {
            flag |= windows::O_DIRECTORY
        }
        return openat(parent, name, flag as uint64, perm)
    })
    if err != nil {
        return (nil, &PathError { op: "openat", path: name, err: err })
    }
    let nonblocking = flag & windows::O_FILE_FLAG_OVERLAPPED != 0
    return (new_file_inner(fd, join_path(root.name(), name), KIND_OPEN_FILE, nonblocking), nil)
}

function openat(dirfd: syscall::Handle, name: string, flag: uint64, perm: FileMode) -> (syscall::Handle, Error) {
    let (h, err) = windows::openat(dirfd, name, flag | syscall::O_CLOEXEC | windows::O_NOFOLLOW_ANY, syscall_mode(perm))
    if err == syscall::ELOOP or err == syscall::ENOTDIR {
        {
            let (link, err) = read_reparse_link_at(dirfd, name)
            if err == nil {
                return (syscall::INVALID_HANDLE, link as ErrSymlink)
            }
        }
    }
    return (h, err)
}

//go:linkname read_reparse_link_at os.readReparseLinkAt
function read_reparse_link_at(dirfd: syscall::Handle, name: string) -> (string, Error) {
    let (object_name, mutable err) = windows::new_nt_unicode_string(name)
    if err != nil {
        return ("", err)
    }
    let mutable obj_attrs = &windows::OBJECT_ATTRIBUTES { object_name: object_name }
    if dirfd != syscall::INVALID_HANDLE {
        obj_attrs.root_directory = dirfd
    }
    obj_attrs.length = unsafe::sizeof(*obj_attrs) as uint32
    let mutable h: syscall::Handle = 0
    err = windows::nt_create_file(&h, windows::FILE_GENERIC_READ, obj_attrs, &windows::IO_STATUS_BLOCK {}, nil, syscall::FILE_ATTRIBUTE_NORMAL as uint32, syscall::FILE_SHARE_READ | syscall::FILE_SHARE_WRITE | syscall::FILE_SHARE_DELETE, windows::FILE_OPEN, windows::FILE_SYNCHRONOUS_IO_NONALERT | windows::FILE_OPEN_REPARSE_POINT, nil, 0)
    if err != nil {
        return ("", err)
    }
    defer syscall::close_handle(h)
    return read_reparse_link_handle(h)
}

//go:linkname root_open_dir os.rootOpenDir
function root_open_dir(parent: syscall::Handle, name: string) -> (syscall::Handle, Error) {
    let (h, mutable err) = openat(parent, name, syscall::O_RDONLY | syscall::O_CLOEXEC | windows::O_DIRECTORY, 0)
    if err == syscall::ERROR_FILE_NOT_FOUND {
        err = syscall::ERROR_PATH_NOT_FOUND
    }
    return (h, err)
}

//go:linkname root_stat os.rootStat
function root_stat(r: &Root, name: string, lstat: boolean) -> (FileInfo, Error) {
    let mutable flags: uint = 0
    if lstat {
        flags = DO_IN_ROOT_ALWAYS_RESOLVE_TERMINAL_SLASH
    }
    let (fi, err) = do_in_root(r, name, flags, nil, function(parent: syscall::Handle, n: string, ends_in_slash: boolean) -> (FileInfo, Error) {
        let (fd, mutable err) = openat(parent, n, windows::O_FILE_FLAG_OPEN_REPARSE_POINT, 0)
        if err != nil {
            return (nil, err)
        }
        defer syscall::close_handle(fd)
        let mutable fi: FileInfo = nil
        (fi, err) = stat_handle(name, fd)
        if err != nil {
            return (nil, err)
        }
        if not lstat and (assert_as<&FileStat>(fi)).is_reparse_tag_name_surrogate() {
            let (link, err) = read_reparse_link_handle(fd)
            if err != nil {
                return (nil, err)
            }
            return (nil, link as ErrSymlink)
        }
        return (fi, nil)
    })
    if err != nil {
        return (nil, &PathError { op: "statat", path: name, err: err })
    }
    return (fi, nil)
}

//go:linkname root_symlink os.rootSymlink
function root_symlink(mutable r: &Root, mutable oldname: string, newname: string) -> Error {
    if oldname == "" {
        return syscall::EINVAL
    }
    oldname = filepathlite::from_slash(oldname)
    if filepathlite::volume_name_len(oldname) > 0 and not filepathlite::is_abs(oldname) {
        let (p, err) = syscall::full_path(oldname)
        if err == nil {
            oldname = p
        }
    }
    let mutable flags: windows::SymlinkatFlags = 0
    if filepathlite::volume_name_len(oldname) == 0 and not is_path_separator(oldname[0]) {
        let mutable dest_path = oldname
        {
            let dir = dirname(newname)
            if dir != "." {
                dest_path = dir + "\\" + oldname
            }
        }
        let (fi, err) = r.stat(dest_path)
        if err == nil and fi.is_dir() {
            flags |= windows::SYMLINKAT_DIRECTORY
        }
    }
    if filepathlite::volume_name_len(oldname) == 0 {
        flags |= windows::SYMLINKAT_RELATIVE
    }
    let (_, err) = do_in_root(r, newname, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, windows::symlinkat(oldname, parent, name, flags))
    })
    if err != nil {
        return &LinkError { op: "symlinkat", old: oldname, new: newname, err: err }
    }
    return nil
}

function chmodat(parent: syscall::Handle, name: string, mode: FileMode) -> Error {
    let (h, err) = windows::openat(parent, name, syscall::O_CLOEXEC | windows::O_FILE_FLAG_OPEN_REPARSE_POINT | windows::O_WRITE_ATTRS, 0)
    if err != nil {
        return err
    }
    defer syscall::close_handle(h)
    let mutable d = syscall::ByHandleFileInformation {}
    {
        let err = syscall::get_file_information_by_handle(h, &d)
        if err != nil {
            return err
        }
    }
    let mutable attrs = d.file_attributes
    if mode & syscall::S_IWRITE != 0 {
        attrs &= ~(syscall::FILE_ATTRIBUTE_READONLY as uint32)
    } else {
        attrs |= syscall::FILE_ATTRIBUTE_READONLY
    }
    if attrs == d.file_attributes {
        return nil
    }
    let mutable fbi = windows::FILE_BASIC_INFO {}
    fbi.file_attributes = attrs
    return windows::set_file_information_by_handle(h, windows::FILE_BASIC_INFO_inner, (&fbi) as unsafe::Pointer, unsafe::sizeof(fbi) as uint32)
}

function chownat(parent: syscall::Handle, name: string, uid: integer, gid: integer) -> Error {
    return syscall::EWINDOWS
}

function lchownat(parent: syscall::Handle, name: string, uid: integer, gid: integer) -> Error {
    return syscall::EWINDOWS
}

function mkdirat(dirfd: syscall::Handle, name: string, perm: FileMode) -> Error {
    return windows::mkdirat(dirfd, name, syscall_mode(perm))
}

function removeat(dirfd: syscall::Handle, name: string) -> Error {
    return windows::deleteat(dirfd, name, 0)
}

function removefileat(dirfd: syscall::Handle, name: string) -> Error {
    return windows::deleteat(dirfd, name, windows::FILE_NON_DIRECTORY_FILE)
}

function removedirat(dirfd: syscall::Handle, name: string) -> Error {
    return windows::deleteat(dirfd, name, windows::FILE_DIRECTORY_FILE)
}

function chtimesat(dirfd: syscall::Handle, name: string, atime: time::Time, mtime: time::Time) -> Error {
    let (h, err) = windows::openat(dirfd, name, syscall::O_CLOEXEC | windows::O_NOFOLLOW_ANY | windows::O_WRITE_ATTRS, 0)
    if err == syscall::ELOOP or err == syscall::ENOTDIR {
        {
            let (link, err) = read_reparse_link_at(dirfd, name)
            if err == nil {
                return link as ErrSymlink
            }
        }
    }
    if err != nil {
        return err
    }
    defer syscall::close_handle(h)
    let mutable a = syscall::Filetime {}
    let mutable w = syscall::Filetime {}
    if not atime.is_zero() {
        a = syscall::nsec_to_filetime(atime.unix_nano())
    }
    if not mtime.is_zero() {
        w = syscall::nsec_to_filetime(mtime.unix_nano())
    }
    return syscall::set_file_time(h, nil, &a, &w)
}

function renameat(oldfd: syscall::Handle, oldname: string, newfd: syscall::Handle, newname: string) -> Error {
    return windows::renameat(oldfd, oldname, newfd, newname)
}

function linkat(oldfd: syscall::Handle, oldname: string, newfd: syscall::Handle, newname: string) -> Error {
    return windows::linkat(oldfd, oldname, newfd, newname)
}

//go:linkname check_symlink os.checkSymlink
// check_symlink resolves the symlink name in parent,
// and returns errSymlink with the link contents.
// If name is not a symlink, return origError.
function check_symlink(parent: syscall::Handle, name: string, orig_error: Error) -> Error {
    let (link, err) = readlinkat(parent, name)
    if err != nil {
        return orig_error
    }
    return link as ErrSymlink
}

function readlinkat(dirfd: syscall::Handle, name: string) -> (string, Error) {
    let (fd, err) = openat(dirfd, name, windows::O_FILE_FLAG_OPEN_REPARSE_POINT, 0)
    if err != nil {
        return ("", err)
    }
    defer syscall::close_handle(fd)
    return read_reparse_link_handle(fd)
}

function lstatat(parent: syscall::Handle, name: string) -> (FileInfo, Error) {
    let (fd, mutable err) = openat(parent, name, windows::O_FILE_FLAG_OPEN_REPARSE_POINT, 0)
    if err != nil {
        return (nil, err)
    }
    defer syscall::close_handle(fd)
    let mutable fi: FileInfo = nil
    (fi, err) = stat_handle(name, fd)
    if err != nil {
        return (nil, err)
    }
    return (fi, nil)
}

//go:linkname is_link os.isLink
// is_link reports whether fi is a symlink or other surrogate reparse point (such as a junction).
function is_link(fi: FileInfo) -> boolean {
    let (mutable fs, ok) = try_as<&FileStat>(fi)
    return ok and fs.is_reparse_tag_name_surrogate()
}

//go:linkname is_directory_link os.isDirectoryLink
// is_directory_link reports whether fi (assumed to be a link) is a directory link.
// Windows links come in two flavors: file and directory. This function distinguishes
// between the two.
function is_directory_link(fi: FileInfo) -> boolean {
    let (fs, ok) = try_as<&FileStat>(fi)
    return ok and fs.file_attributes & syscall::FILE_ATTRIBUTE_DIRECTORY != 0
}
