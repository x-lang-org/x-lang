// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/file_windows.go
module os

import errors
import internal.filepathlite
import internal.godebug
import internal.poll
import internal.syscall.windows
import runtime
import sync
import sync.atomic
import syscall
import unsafe

// This matches the value in syscall/syscall_windows.go.
const UTIME_OMIT = -1

// File_inner is the real representation of *File.
// The extra level of indirection ensures that no clients of os
// can overwrite this data, which could cause the finalizer
// to close the wrong file descriptor.
struct File_inner {
    pfd: poll::FD,
    name: string,
    dirinfo: atomic::Pointer<DirInfo>,
    append_mode: boolean,
}

// File.fd_inner is the Windows implementation of Fd.
function (mutable file: &File).fd_inner() -> uintptr {
    if file == nil {
        return syscall::INVALID_HANDLE as uintptr
    }
    _ = file.file.pfd.disassociate_iocp()
    return file.file.pfd.sysfd as uintptr
}

// NewFileKind describes the kind of file to newFile.
type NewFileKind = integer

// KIND_NEW_FILE means that the descriptor was passed to us via NewFile.
const KIND_NEW_FILE: NewFileKind = 0

// KIND_OPEN_FILE means that the descriptor was opened using
// Open, Create, or OpenFile.
const KIND_OPEN_FILE: NewFileKind = 1

// KIND_PIPE means that the descriptor was opened using Pipe.
const KIND_PIPE: NewFileKind = 2

// KIND_SOCK means that the descriptor is a network file descriptor
// that was created from net package and was opened using net_newUnixFile.
const KIND_SOCK: NewFileKind = 3

// KIND_CONSOLE means that the descriptor is a console handle.
const KIND_CONSOLE: NewFileKind = 4

//go:linkname new_file_inner os.newFile
// new_file_inner returns a new File with the given file handle and name.
// Unlike NewFile, it does not check that h is syscall.InvalidHandle.
// If nonBlocking is true, it tries to add the file to the runtime poller.
function new_file_inner(h: syscall::Handle, name: string, kind: NewFileKind, mutable non_blocking: boolean) -> &File {
    let mutable typ = "file"
    when kind is {
        KIND_NEW_FILE | KIND_OPEN_FILE => {
            let (t, err) = syscall::get_file_type(h)
            if err != nil or t == syscall::FILE_TYPE_CHAR {
                let mutable m: uint32 = 0
                if syscall::get_console_mode(h, &m) == nil {
                    typ = "console"
                    break
                }
            } else if t == syscall::FILE_TYPE_PIPE {
                typ = "pipe"
            }
            if kind == KIND_NEW_FILE and h != syscall::stdin {
                (non_blocking, _) = windows::is_nonblock(h)
            }
        }
        KIND_PIPE => {
            typ = "pipe"
        }
        KIND_SOCK => {
            typ = "file+net"
        }
        KIND_CONSOLE => {
            typ = "console"
        }
        _ => {
            panic("newFile with unknown kind")
        }
    }
    let mutable f = &File { file: &File_inner { pfd: poll::FD { sysfd: h, is_stream: true, zero_read_is_eof: true, keep_file_completion_modes: kind == KIND_NEW_FILE }, name: name } }
    runtime::set_finalizer(f.file, (&File_inner)::close)
    f.file.pfd.init(typ, non_blocking)
    return f
}

//go:linkname new_console_file os.newConsoleFile
// new_console_file creates new File that will be used as console.
function new_console_file(h: syscall::Handle, name: string) -> &File {
    return new_file_inner(h, name, KIND_CONSOLE, false)
}

//go:linkname new_file_from_new_file os.newFileFromNewFile
// new_file_from_new_file is called by `new_file`.
function new_file_from_new_file(fd: uintptr, name: string) -> &File {
    let h = fd as syscall::Handle
    if h == syscall::INVALID_HANDLE {
        return nil
    }
    return new_file_inner(h, name, KIND_NEW_FILE, false)
}

// net_new_windows_file is a hidden entry point called by net.conn.File.
// This is used so that the File.pfd.close method calls `syscall::closesocket`
// instead of `syscall::close_handle`.
//go:linkname net_new_windows_file net.newWindowsFile
function net_new_windows_file(h: syscall::Handle, name: string) -> &File {
    if h == syscall::INVALID_HANDLE {
        panic("invalid FD")
    }
    return new_file_inner(h, name, KIND_SOCK, true)
}

function epipecheck(file: &File, e: Error) {
}

// DEV_NULL is the name of the operating system's “null device.”
// On Unix-like systems, it is "/dev/null"; on Windows, "NUL".
export const DEV_NULL = "NUL"

//go:linkname open_file_nolog os.openFileNolog
// open_file_nolog is the Windows implementation of OpenFile.
function open_file_nolog(name: string, flag: integer, perm: FileMode) -> (&File, Error) {
    if name == "" {
        return (nil, &PathError { op: "open", path: name, err: syscall::ENOENT })
    }
    let path = fix_long_path(name)
    let (r, err) = syscall::open(path, flag | syscall::O_CLOEXEC, syscall_mode(perm))
    if err != nil {
        return (nil, &PathError { op: "open", path: name, err: err })
    }
    let nonblocking = flag & windows::O_FILE_FLAG_OVERLAPPED != 0
    return (new_file_inner(r, name, KIND_OPEN_FILE, nonblocking), nil)
}

//go:linkname open_dir_nolog os.openDirNolog
function open_dir_nolog(name: string) -> (&File, Error) {
    return open_file_nolog(name, O_RDONLY | windows::O_DIRECTORY, 0)
}

function (mutable file: &File_inner).close() -> Error {
    if file == nil {
        return syscall::EINVAL
    }
    {
        let mutable info = file.dirinfo.swap(nil)
        if info != nil {
            info.close()
        }
    }
    let mutable err: Error = nil
    {
        let mutable e = file.pfd.close()
        if e != nil {
            if e == poll::err_file_closing {
                e = err_closed
            }
            err = &PathError { op: "close", path: file.name, err: e }
        }
    }
    runtime::set_finalizer(file, nil)
    return err
}

// File.seek_inner sets the offset for the next Read or Write on file to offset, interpreted
// according to whence: 0 means relative to the origin of the file, 1 means
// relative to the current offset, and 2 means relative to the end.
// It returns the new offset and an error, if any.
function (mutable f: &File).seek_inner(offset: int64, whence: integer) -> (int64, Error) {
    let mutable ret: int64 = 0
    let mutable err: Error = nil
    {
        let mutable info = f.file.dirinfo.swap(nil)
        if info != nil {
            info.close()
        }
    }
    (ret, err) = f.file.pfd.seek(offset, whence)
    runtime::keep_alive(f)
    return (ret, err)
}

//go:linkname truncate os.Truncate
// truncate changes the size of the named file.
// If the file is a symbolic link, it changes the size of the link's target.
export function truncate(name: string, size: int64) -> Error {
    let (mutable f, e) = open_file(name, O_WRONLY, 0o666)
    if e != nil {
        return e
    }
    defer f.close()
    let e1 = f.truncate(size)
    if e1 != nil {
        return e1
    }
    return nil
}

//go:linkname remove os.Remove
// remove removes the named file or directory.
// If there is an error, it will be of type `&PathError`.
export function remove(name: string) -> Error {
    let (p, mutable e) = syscall::utf16_ptr_from_string(fix_long_path(name))
    if e != nil {
        return &PathError { op: "remove", path: name, err: e }
    }
    e = syscall::delete_file(p)
    if e == nil {
        return nil
    }
    let mutable e1 = syscall::remove_directory(p)
    if e1 == nil {
        return nil
    }
    if e1 != e {
        let (a, e2) = syscall::get_file_attributes(p)
        if e2 != nil {
            e = e2
        } else {
            if a & syscall::FILE_ATTRIBUTE_DIRECTORY != 0 {
                e = e1
            } else if a & syscall::FILE_ATTRIBUTE_READONLY != 0 {
                {
                    e1 = syscall::set_file_attributes(p, a & ~(syscall::FILE_ATTRIBUTE_READONLY as uint32))
                    if e1 == nil {
                        {
                            e = syscall::delete_file(p)
                            if e == nil {
                                return nil
                            }
                        }
                    }
                }
            }
        }
    }
    return &PathError { op: "remove", path: name, err: e }
}

//go:linkname rename_inner os.rename
function rename_inner(oldname: string, newname: string) -> Error {
    let e = windows::rename(fix_long_path(oldname), fix_long_path(newname))
    if e != nil {
        return &LinkError { op: "rename", old: oldname, new: newname, err: e }
    }
    return nil
}

//go:linkname pipe os.Pipe
// pipe returns a connected pair of Files; reads from r return bytes written to w.
// It returns the files and an error, if any. The Windows handles underlying
// the returned files are marked as inheritable by child processes.
export function pipe() -> (&File, &File, Error) {
    let p: [syscall::Handle; 2] = ([syscall::Handle; 2])::zero()
    let e = syscall::pipe(p[..])
    if e != nil {
        return (nil, nil, new_syscall_error("pipe", e))
    }
    return (new_file_inner(p[0], "|0", KIND_PIPE, false), new_file_inner(p[1], "|1", KIND_PIPE, false), nil)
}

//go:linkname use_get_temp_path2 os.useGetTempPath2
let use_get_temp_path2 = sync::once_value(function() -> boolean {
    return windows::error_loading_get_temp_path2() == nil
})

//go:linkname temp_dir_inner os.tempDir
function temp_dir_inner() -> string {
    let mutable get_temp_path = syscall::get_temp_path
    if use_get_temp_path2() {
        get_temp_path = windows::get_temp_path2
    }
    let mutable n = syscall::MAX_PATH as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        (n, _) = get_temp_path(b.length() as uint32, &b[0])
        if n > b.length() as uint32 {
            continue
        }
        if n == 3 and b[1] == ':' and b[2] == '\\' {
        } else if n > 0 and b[n - 1] == '\\' {
            n -= 1
        }
        return syscall::utf16_to_string(b[..<n])
    }
}

//go:linkname link os.Link
// link creates newname as a hard link to the oldname file.
// If there is an error, it will be of type *LinkError.
export function link(oldname: string, newname: string) -> Error {
    let (n, mutable err) = syscall::utf16_ptr_from_string(fix_long_path(newname))
    if err != nil {
        return &LinkError { op: "link", old: oldname, new: newname, err: err }
    }
    let mutable o: &uint16 = nil
    (o, err) = syscall::utf16_ptr_from_string(fix_long_path(oldname))
    if err != nil {
        return &LinkError { op: "link", old: oldname, new: newname, err: err }
    }
    err = syscall::create_hard_link(n, o, 0)
    if err != nil {
        return &LinkError { op: "link", old: oldname, new: newname, err: err }
    }
    return nil
}

//go:linkname symlink os.Symlink
// symlink creates newname as a symbolic link to oldname.
// On Windows, a symlink to a non-existent oldname creates a file symlink;
// if oldname is later created as a directory the symlink will not work.
// If there is an error, it will be of type *LinkError.
export function symlink(mutable oldname: string, newname: string) -> Error {
    oldname = filepathlite::from_slash(oldname)
    let mutable destpath = oldname
    {
        let mutable v = filepathlite::volume_name(oldname)
        if v == "" {
            if oldname.length() > 0 and is_path_separator(oldname[0]) {
                {
                    v = filepathlite::volume_name(newname)
                    if v != "" {
                        destpath = v + oldname
                    }
                }
            } else {
                destpath = dirname(newname) + "\\" + oldname
            }
        }
    }
    let (fi, mutable err) = stat(destpath)
    let isdir = err == nil and fi.is_dir()
    let mutable n: &uint16 = nil
    (n, err) = syscall::utf16_ptr_from_string(fix_long_path(newname))
    if err != nil {
        return &LinkError { op: "symlink", old: oldname, new: newname, err: err }
    }
    let mutable o: &uint16 = nil
    if filepathlite::is_abs(oldname) {
        (o, err) = syscall::utf16_ptr_from_string(fix_long_path(oldname))
    } else {
        (o, err) = syscall::utf16_ptr_from_string(oldname)
    }
    if err != nil {
        return &LinkError { op: "symlink", old: oldname, new: newname, err: err }
    }
    let mutable flags: uint32 = windows::SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE
    if isdir {
        flags |= syscall::SYMBOLIC_LINK_FLAG_DIRECTORY
    }
    err = syscall::create_symbolic_link(n, o, flags)
    if err != nil {
        flags &= ~(windows::SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE as uint32)
        err = syscall::create_symbolic_link(n, o, flags)
        if err != nil {
            return &LinkError { op: "symlink", old: oldname, new: newname, err: err }
        }
    }
    return nil
}

//go:linkname open_symlink os.openSymlink
// open_symlink calls CreateFile Windows API with FILE_FLAG_OPEN_REPARSE_POINT
// parameter, so that Windows does not follow symlink, if path is a symlink.
// openSymlink returns opened file handle.
function open_symlink(path: string) -> (syscall::Handle, Error) {
    let (p, mutable err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return (0, err)
    }
    let mutable attrs = syscall::FILE_FLAG_BACKUP_SEMANTICS as uint32
    attrs |= syscall::FILE_FLAG_OPEN_REPARSE_POINT
    let mutable h: syscall::Handle = 0
    (h, err) = syscall::create_file(p, 0, 0, nil, syscall::OPEN_EXISTING, attrs, 0)
    if err != nil {
        return (0, err)
    }
    return (h, nil)
}

let mutable winreadlinkvolume = godebug::new("winreadlinkvolume")

//go:linkname normalise_link_path os.normaliseLinkPath
// normalise_link_path converts absolute paths returned by
// DeviceIoControl(h, FSCTL_GET_REPARSE_POINT, ...)
// into paths acceptable by all Windows APIs.
// For example, it converts
// \??\C:\foo\bar into C:\foo\bar
// \??\UNC\foo\bar into \\foo\bar
// \??\Volume{abc}\ into \\?\Volume{abc}\
function normalise_link_path(path: string) -> (string, Error) {
    if path.length() < 4 or path[..<4] != "\\??\\" {
        return (path, nil)
    }
    let mutable s = path[4..]
    when {
        s.length() >= 2 and s[1] == ':' => {
            return (s, nil)
        }
        s.length() >= 4 and s[..<4] == "UNC\\" => {
            return ("\\\\" + s[4..], nil)
        }
    }
    if winreadlinkvolume.value() != "0" {
        return ("\\\\?\\" + path[4..], nil)
    }
    winreadlinkvolume.inc_non_default()
    let (h, err) = open_symlink(path)
    if err != nil {
        return ("", err)
    }
    defer syscall::close_handle(h)
    let mutable buf = ([uint16])::with_length(100)
    loop {
        let (n, err) = windows::get_final_path_name_by_handle(h, &buf[0], buf.length() as uint32, windows::VOLUME_NAME_DOS)
        if err != nil {
            return ("", err)
        }
        if n < buf.length() as uint32 {
            break
        }
        buf = ([uint16])::with_length(n)
    }
    s = syscall::utf16_to_string(buf)
    if s.length() > 4 and s[..<4] == "\\\\?\\" {
        s = s[4..]
        if s.length() > 3 and s[..<3] == "UNC" {
            return ("\\" + s[3..], nil)
        }
        return (s, nil)
    }
    return ("", errors::new("GetFinalPathNameByHandle returned unexpected path: " + s))
}

//go:linkname read_reparse_link os.readReparseLink
function read_reparse_link(path: string) -> (string, Error) {
    let (h, err) = open_symlink(path)
    if err != nil {
        return ("", err)
    }
    defer syscall::close_handle(h)
    return read_reparse_link_handle(h)
}

//go:linkname read_reparse_link_handle os.readReparseLinkHandle
function read_reparse_link_handle(h: syscall::Handle) -> (string, Error) {
    let mutable rdbbuf = ([byte])::with_length(syscall::MAXIMUM_REPARSE_DATA_BUFFER_SIZE)
    let mutable bytes_returned: uint32 = 0
    let err = syscall::device_io_control(h, syscall::FSCTL_GET_REPARSE_POINT, nil, 0, &rdbbuf[0], rdbbuf.length() as uint32, &bytes_returned, nil)
    if err != nil {
        return ("", err)
    }
    let mutable rdb = (&rdbbuf[0]) as unsafe::Pointer as &windows::REPARSE_DATA_BUFFER
    when rdb.reparse_tag is {
        syscall::IO_REPARSE_TAG_SYMLINK => {
            let mutable rb = (&rdb.dummyunionname) as unsafe::Pointer as &windows::SymbolicLinkReparseBuffer
            let s = rb.path()
            if rb.flags & windows::SYMLINK_FLAG_RELATIVE != 0 {
                return (s, nil)
            }
            return normalise_link_path(s)
        }
        windows::IO_REPARSE_TAG_MOUNT_POINT => {
            return normalise_link_path(((&rdb.dummyunionname) as unsafe::Pointer as &windows::MountPointReparseBuffer).path())
        }
        _ => {
            return ("", syscall::ENOENT)
        }
    }
}

//go:linkname readlink_inner os.readlink
function readlink_inner(name: string) -> (string, Error) {
    let (s, err) = read_reparse_link(fix_long_path(name))
    if err != nil {
        return ("", &PathError { op: "readlink", path: name, err: err })
    }
    return (s, nil)
}
