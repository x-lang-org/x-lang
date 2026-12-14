// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/file_unix.go
module os

import internal.poll
import internal.syscall.unix
import io.fs
import runtime
import sync.atomic
import syscall
import unsafe as _

const UTIME_OMIT = unix::UTIME_OMIT

//go:linkname fix_long_path os.fixLongPath
// fix_long_path is a noop on non-Windows platforms.
function fix_long_path(path: string) -> string {
    return path
}

//go:linkname rename_inner os.rename
function rename_inner(oldname: string, newname: string) -> Error {
    let (fi, mutable err) = lstat(newname)
    if err == nil and fi.is_dir() {
        {
            let (ofi, mutable err) = lstat(oldname)
            if err != nil {
                {
                    let (pe, ok) = try_as<&PathError>(err)
                    if ok {
                        err = pe.err
                    }
                }
                return &LinkError { op: "rename", old: oldname, new: newname, err: err }
            } else if newname == oldname or not same_file(fi, ofi) {
                return &LinkError { op: "rename", old: oldname, new: newname, err: syscall::EEXIST }
            }
        }
    }
    err = ignoring_eintr(function() -> Error {
        return syscall::rename(oldname, newname)
    })
    if err != nil {
        return &LinkError { op: "rename", old: oldname, new: newname, err: err }
    }
    return nil
}

// File_inner is the real representation of *File.
// The extra level of indirection ensures that no clients of os
// can overwrite this data, which could cause the finalizer
// to close the wrong file descriptor.
struct File_inner {
    pfd: poll::FD,
    name: string,
    dirinfo: atomic::Pointer<DirInfo>,
    nonblock: boolean,
    stdout_or_err: boolean,
    append_mode: boolean,
    in_root: boolean,
}

// File.fd_inner is the Unix implementation of Fd.
function (mutable f: &File).fd_inner() -> uintptr {
    if f == nil {
        return ~(0 as uintptr)
    }
    if f.file.nonblock {
        f.file.pfd.set_blocking()
    }
    return f.file.pfd.sysfd as uintptr
}

//go:linkname new_file_from_new_file os.newFileFromNewFile
// new_file_from_new_file is called by `new_file`.
function new_file_from_new_file(fd: uintptr, name: string) -> &File {
    let fdi = fd as integer
    if fdi < 0 {
        return nil
    }
    let (mutable flags, err) = unix::fcntl(fdi, syscall::F_GETFL, 0)
    if err != nil {
        flags = 0
    }
    let mutable f = new_file_inner(fdi, name, KIND_NEW_FILE, unix::has_nonblock_flag(flags))
    f.file.append_mode = flags & syscall::O_APPEND != 0
    return f
}

// net_new_unix_file is a hidden entry point called by net.conn.File.
// This is used so that a nonblocking network connection will become
// blocking if code calls the Fd method. We don't want that for direct
// calls to NewFile: passing a nonblocking descriptor to NewFile should
// remain nonblocking if you get it back using Fd. But for net.conn.File
// the call to NewFile is hidden from the user. Historically in that case
// the Fd method has returned a blocking descriptor, and we want to
// retain that behavior because existing code expects it and depends on it.
//go:linkname net_new_unix_file net.newUnixFile
function net_new_unix_file(fd: integer, name: string) -> &File {
    if fd < 0 {
        panic("invalid FD")
    }
    return new_file_inner(fd, name, KIND_SOCK, true)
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

// KIND_NO_POLL means that we should not put the descriptor into
// non-blocking mode, because we know it is not a pipe or FIFO.
// Used by openDirAt and openDirNolog for directories.
const KIND_NO_POLL: NewFileKind = 4

//go:linkname new_file_inner os.newFile
// new_file_inner is like NewFile, but if called from OpenFile or Pipe
// (as passed in the kind parameter) it tries to add the file to
// the runtime poller.
function new_file_inner(fd: integer, name: string, kind: NewFileKind, non_blocking: boolean) -> &File {
    let mutable f = &File { file: &File_inner { pfd: poll::FD { sysfd: fd, is_stream: true, zero_read_is_eof: true }, name: name, stdout_or_err: fd == 1 or fd == 2 } }
    let mutable pollable = kind == KIND_OPEN_FILE or kind == KIND_PIPE or kind == KIND_SOCK or non_blocking
    if kind == KIND_OPEN_FILE {
        when runtime::GOOS is {
            "darwin" | "ios" | "dragonfly" | "freebsd" | "netbsd" | "openbsd" => {
                let mutable st = syscall::Stat_t {}
                let err = ignoring_eintr(function() -> Error {
                    return syscall::fstat(fd, &st)
                })
                let typ = st.mode & syscall::S_IFMT
                if err == nil and (typ == syscall::S_IFREG or typ == syscall::S_IFDIR) {
                    pollable = false
                }
                if (runtime::GOOS == "darwin" or runtime::GOOS == "ios") and typ == syscall::S_IFIFO {
                    pollable = false
                }
            }
        }
    }
    let mutable clear_non_block = false
    if pollable {
        if non_blocking {
            if kind == KIND_SOCK {
                f.file.nonblock = true
            }
        } else {
            {
                let err = syscall::set_nonblock(fd, true)
                if err == nil {
                    f.file.nonblock = true
                    clear_non_block = true
                } else {
                    pollable = false
                }
            }
        }
    }
    {
        let poll_err = f.file.pfd.init("file", pollable)
        if poll_err != nil and clear_non_block {
            {
                let err = syscall::set_nonblock(fd, false)
                if err == nil {
                    f.file.nonblock = false
                }
            }
        }
    }
    runtime::set_finalizer(f.file, (&File_inner)::close)
    return f
}

extern function sigpipe()

// epipecheck raises SIGPIPE if we get an EPIPE error on standard
// output or standard error. See the SIGPIPE docs in os/signal, and
// issue 11845.
function epipecheck(file: &File, e: Error) {
    if e == syscall::EPIPE and file.file.stdout_or_err {
        sigpipe()
    }
}

// DEV_NULL is the name of the operating system's “null device.”
// On Unix-like systems, it is "/dev/null"; on Windows, "NUL".
export const DEV_NULL = "/dev/null"

//go:linkname open_file_nolog os.openFileNolog
// open_file_nolog is the Unix implementation of OpenFile.
// Changes here should be reflected in openDirAt and openDirNolog, if relevant.
function open_file_nolog(name: string, flag: integer, perm: FileMode) -> (&File, Error) {
    let mutable set_sticky = false
    if not SUPPORTS_CREATE_WITH_STICKY_BIT and flag & O_CREATE != 0 and perm & MODE_STICKY != 0 {
        {
            let (_, err) = stat(name)
            if is_not_exist(err) {
                set_sticky = true
            }
        }
    }
    let mutable r: integer = 0
    let mutable s = poll::SysFile {}
    let mutable e: Error = nil
    ignoring_eintr(function() -> Error {
        (r, s, e) = open_inner(name, flag | syscall::O_CLOEXEC, syscall_mode(perm))
        return e
    })
    if e != nil {
        return (nil, &PathError { op: "open", path: name, err: e })
    }
    if set_sticky {
        set_sticky_bit(name)
    }
    if not SUPPORTS_CLOSE_ON_EXEC {
        syscall::close_on_exec(r)
    }
    let mutable f = new_file_inner(r, name, KIND_OPEN_FILE, unix::has_nonblock_flag(flag))
    f.file.pfd.sys_file = s
    return (f, nil)
}

//go:linkname open_dir_nolog os.openDirNolog
function open_dir_nolog(name: string) -> (&File, Error) {
    let mutable r: integer = 0
    let mutable s = poll::SysFile {}
    let mutable e: Error = nil
    ignoring_eintr(function() -> Error {
        (r, s, e) = open_inner(name, O_RDONLY | syscall::O_CLOEXEC | syscall::O_DIRECTORY, 0)
        return e
    })
    if e != nil {
        return (nil, &PathError { op: "open", path: name, err: e })
    }
    if not SUPPORTS_CLOSE_ON_EXEC {
        syscall::close_on_exec(r)
    }
    let mutable f = new_file_inner(r, name, KIND_NO_POLL, false)
    f.file.pfd.sys_file = s
    return (f, nil)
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
// If there is an error, it will be of type `&PathError`.
export function truncate(name: string, size: int64) -> Error {
    let e = ignoring_eintr(function() -> Error {
        return syscall::truncate(name, size)
    })
    if e != nil {
        return &PathError { op: "truncate", path: name, err: e }
    }
    return nil
}

//go:linkname remove os.Remove
// remove removes the named file or (empty) directory.
// If there is an error, it will be of type `&PathError`.
export function remove(name: string) -> Error {
    let mutable e = ignoring_eintr(function() -> Error {
        return syscall::unlink(name)
    })
    if e == nil {
        return nil
    }
    let e1 = ignoring_eintr(function() -> Error {
        return syscall::rmdir(name)
    })
    if e1 == nil {
        return nil
    }
    if e1 != syscall::ENOTDIR {
        e = e1
    }
    return &PathError { op: "remove", path: name, err: e }
}

//go:linkname temp_dir_inner os.tempDir
function temp_dir_inner() -> string {
    let mutable dir = getenv("TMPDIR")
    if dir == "" {
        if runtime::GOOS == "android" {
            dir = "/data/local/tmp"
        } else {
            dir = "/tmp"
        }
    }
    return dir
}

//go:linkname link os.Link
// link creates newname as a hard link to the oldname file.
// If there is an error, it will be of type *LinkError.
export function link(oldname: string, newname: string) -> Error {
    let e = ignoring_eintr(function() -> Error {
        return syscall::link(oldname, newname)
    })
    if e != nil {
        return &LinkError { op: "link", old: oldname, new: newname, err: e }
    }
    return nil
}

//go:linkname symlink os.Symlink
// symlink creates newname as a symbolic link to oldname.
// On Windows, a symlink to a non-existent oldname creates a file symlink;
// if oldname is later created as a directory the symlink will not work.
// If there is an error, it will be of type *LinkError.
export function symlink(oldname: string, newname: string) -> Error {
    let e = ignoring_eintr(function() -> Error {
        return syscall::symlink(oldname, newname)
    })
    if e != nil {
        return &LinkError { op: "symlink", old: oldname, new: newname, err: e }
    }
    return nil
}

//go:linkname readlink_inner os.readlink
function readlink_inner(name: string) -> (string, Error) {
    {
        let mutable len = 128
        loop {
            let b = ([byte])::with_length(len)
            let (n, err) = ignoring_eintr2(function() -> (integer, Error) {
                return fix_count(syscall::readlink(name, b))
            })
            if (runtime::GOOS == "aix" or runtime::GOOS == "wasip1") and err == syscall::ERANGE {
                len *= 2
                continue
            }
            if err != nil {
                return ("", &PathError { op: "readlink", path: name, err: err })
            }
            if n < len {
                return (b[0..<n] as string, nil)
            }
            len *= 2
        }
    }
}

struct UnixDirent {
    parent: string,
    name_field: string,
    typ: FileMode,
    info_field: FileInfo,
}

export function (d: &UnixDirent).name() -> string {
    return d.name_field
}

export function (d: &UnixDirent).is_dir() -> boolean {
    return d.typ.is_dir()
}

export function (d: &UnixDirent).type() -> FileMode {
    return d.typ
}

export function (d: &UnixDirent).info() -> (FileInfo, Error) {
    if d.info_field != nil {
        return (d.info_field, nil)
    }
    return lstat(d.parent + "/" + d.name_field)
}

export function (d: &UnixDirent).string() -> string {
    return fs::format_dir_entry(d)
}

//go:linkname new_unix_dirent os.newUnixDirent
function new_unix_dirent(mutable parent: &File, name: string, typ: FileMode) -> (DirEntry, Error) {
    let mutable ude = &UnixDirent { parent: parent.file.name, name_field: name, typ: typ }
    if typ != ~(0 as FileMode) and not parent.file.in_root {
        return (ude, nil)
    }
    let (info, err) = parent.lstatat(name)
    if err != nil {
        return (nil, err)
    }
    ude.typ = info.mode().type()
    ude.info_field = info
    return (ude, nil)
}
