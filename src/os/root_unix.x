// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasip1

// Translated from go1.27.5 src/os/root_unix.go
module os

import errors
import internal.syscall.unix
import runtime
import syscall
import time
import unsafe as _

// SysfdType is the native type of a file handle
// (int on Unix, syscall.Handle on Windows),
// permitting helper functions to be written portably.
alias SysfdType = integer

//go:linkname open_root_nolog os.openRootNolog
// open_root_nolog is OpenRoot.
function open_root_nolog(name: string) -> (&Root, Error) {
    let mutable fd: integer = 0
    let err = ignoring_eintr(function() -> Error {
        let mutable err: Error = nil
        (fd, _, err) = open_inner(name, syscall::O_CLOEXEC, 0)
        return err
    })
    if err != nil {
        return (nil, &PathError { op: "open", path: name, err: err })
    }
    return new_root(fd, name)
}

//go:linkname new_root os.newRoot
// new_root returns a new Root.
// If fd is not a directory, it closes it and returns an error.
function new_root(fd: integer, name: string) -> (&Root, Error) {
    let mutable fs = FileStat {}
    let err = ignoring_eintr(function() -> Error {
        return syscall::fstat(fd, &fs.sys_field)
    })
    fill_file_stat_from_sys(&fs, name)
    if err == nil and not fs.is_dir() {
        syscall::close(fd)
        return (nil, &PathError { op: "open", path: name, err: errors::new("not a directory") })
    }
    if not SUPPORTS_CLOSE_ON_EXEC {
        syscall::close_on_exec(fd)
    }
    let r = &Root { root: &Root_inner { fd: fd, name_field: name } }
    runtime::set_finalizer(r.root, (&Root_inner)::close)
    return (r, nil)
}

//go:linkname open_root_in_root os.openRootInRoot
// open_root_in_root is Root.OpenRoot.
function open_root_in_root(mutable r: &Root, name: string) -> (&Root, Error) {
    let (fd, err) = do_in_root(r, name, 0, nil, function(parent: integer, name: string, ends_in_slash: boolean) -> (integer, Error) {
        let mutable fd: integer = 0
        let mutable err: Error = nil
        ignoring_eintr(function() -> Error {
            (fd, err) = unix::openat(parent, name, syscall::O_NOFOLLOW | syscall::O_CLOEXEC, 0)
            if is_no_follow_err(err) {
                err = check_symlink(parent, name, err)
            }
            return err
        })
        return (fd, err)
    })
    if err != nil {
        return (nil, &PathError { op: "openat", path: name, err: err })
    }
    return new_root(fd, join_path(r.name(), name))
}

//go:linkname root_open_file_nolog os.rootOpenFileNolog
// root_open_file_nolog is Root.OpenFile.
function root_open_file_nolog(mutable root: &Root, name: string, flag: integer, perm: FileMode) -> (&File, Error) {
    let (fd, err) = do_in_root(root, name, 0, nil, function(parent: integer, name: string, ends_in_slash: boolean) -> (integer, Error) {
        let mutable fd: integer = 0
        let mutable err: Error = nil
        ignoring_eintr(function() -> Error {
            let open_flag = syscall::O_NOFOLLOW | syscall::O_CLOEXEC | flag
            (fd, err) = unix::openat(parent, name, open_flag, perm as uint32)
            if err != nil {
                let is_create_excl = flag & (O_CREATE | O_EXCL) == O_CREATE | O_EXCL
                if not is_create_excl and (is_no_follow_err(err) or err == syscall::ENOTDIR) {
                    err = check_symlink(parent, name, err)
                }
                if is_create_excl and err == syscall::ELOOP {
                    err = syscall::EEXIST
                }
            }
            return err
        })
        return (fd, err)
    })
    if err != nil {
        return (nil, &PathError { op: "openat", path: name, err: err })
    }
    let mutable f = new_file_inner(fd, join_path(root.name(), name), KIND_OPEN_FILE, unix::has_nonblock_flag(flag))
    f.file.in_root = true
    return (f, nil)
}

//go:linkname root_open_dir os.rootOpenDir
function root_open_dir(parent: integer, name: string) -> (integer, Error) {
    let mutable fd: integer = 0
    let mutable err: Error = nil
    ignoring_eintr(function() -> Error {
        (fd, err) = unix::openat(parent, name, syscall::O_NOFOLLOW | syscall::O_CLOEXEC | syscall::O_DIRECTORY, 0)
        if is_no_follow_err(err) or err == syscall::ENOTDIR {
            err = check_symlink(parent, name, err)
        } else if err == syscall::ENOTSUP or err == syscall::EOPNOTSUPP {
            err = syscall::ENOTDIR
        }
        return err
    })
    return (fd, err)
}

//go:linkname root_stat os.rootStat
function root_stat(r: &Root, name: string, lstat: boolean) -> (FileInfo, Error) {
    let (fi, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, n: string, ends_in_slash: boolean) -> (FileInfo, Error) {
        let (fi, err) = lstatat_with_name(parent, name, n)
        if err != nil {
            return (nil, err)
        }
        if not lstat and fi.mode() & MODE_SYMLINK != 0 {
            return (nil, check_symlink(parent, n, syscall::ELOOP))
        }
        return (fi, nil)
    })
    if err != nil {
        return (nil, &PathError { op: "statat", path: name, err: err })
    }
    return (fi, nil)
}

//go:linkname root_symlink os.rootSymlink
function root_symlink(r: &Root, oldname: string, newname: string) -> Error {
    let (_, err) = do_in_root(r, newname, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, symlinkat(oldname, parent, name))
    })
    if err != nil {
        return &LinkError { op: "symlinkat", old: oldname, new: newname, err: err }
    }
    return nil
}

//go:linkname after_resolving_symlink os.afterResolvingSymlink
// On systems which use fchmodat, fchownat, etc., we have a race condition:
// When "name" is a symlink, Root.Chmod("name") should act on the target of that link.
// However, fchmodat doesn't allow us to chmod a file only if it is not a symlink;
// the AT_SYMLINK_NOFOLLOW parameter causes the operation to act on the symlink itself.
// We do the best we can by first checking to see if the target of the operation is a symlink,
// and only attempting the fchmodat if it is not. If the target is replaced between the check
// and the fchmodat, we will chmod the symlink rather than following it.
// This race condition is unfortunate, but does not permit escaping a root:
// We may act on the wrong file, but that file will be contained within the root.
function after_resolving_symlink(parent: integer, name: string, f: () -> Error) -> Error {
    {
        let err = check_symlink(parent, name, nil)
        if err != nil {
            return err
        }
    }
    return f()
}

function chmodat(parent: integer, name: string, mode: FileMode) -> Error {
    return after_resolving_symlink(parent, name, function() -> Error {
        return ignoring_eintr(function() -> Error {
            return unix::fchmodat(parent, name, syscall_mode(mode), unix::AT_SYMLINK_NOFOLLOW)
        })
    })
}

function chownat(parent: integer, name: string, uid: integer, gid: integer) -> Error {
    return after_resolving_symlink(parent, name, function() -> Error {
        return ignoring_eintr(function() -> Error {
            return unix::fchownat(parent, name, uid, gid, unix::AT_SYMLINK_NOFOLLOW)
        })
    })
}

function lchownat(parent: integer, name: string, uid: integer, gid: integer) -> Error {
    return ignoring_eintr(function() -> Error {
        return unix::fchownat(parent, name, uid, gid, unix::AT_SYMLINK_NOFOLLOW)
    })
}

function chtimesat(parent: integer, name: string, atime: time::Time, mtime: time::Time) -> Error {
    return after_resolving_symlink(parent, name, function() -> Error {
        return ignoring_eintr(function() -> Error {
            let mutable utimes = chtimes_utimes(atime, mtime)
            return unix::utimensat(parent, name, &utimes, unix::AT_SYMLINK_NOFOLLOW)
        })
    })
}

function mkdirat(fd: integer, name: string, perm: FileMode) -> Error {
    return ignoring_eintr(function() -> Error {
        return unix::mkdirat(fd, name, syscall_mode(perm))
    })
}

function removeat(fd: integer, name: string) -> Error {
    let e = ignoring_eintr(function() -> Error {
        return unix::unlinkat(fd, name, 0)
    })
    if e == nil {
        return nil
    }
    let e1 = ignoring_eintr(function() -> Error {
        return unix::unlinkat(fd, name, unix::AT_REMOVEDIR)
    })
    if e1 == nil {
        return nil
    }
    if e1 != syscall::ENOTDIR {
        return e1
    }
    return e
}

function removefileat(fd: integer, name: string) -> Error {
    return ignoring_eintr(function() -> Error {
        return unix::unlinkat(fd, name, 0)
    })
}

function removedirat(fd: integer, name: string) -> Error {
    return ignoring_eintr(function() -> Error {
        return unix::unlinkat(fd, name, unix::AT_REMOVEDIR)
    })
}

function renameat(oldfd: integer, oldname: string, newfd: integer, newname: string) -> Error {
    return unix::renameat(oldfd, oldname, newfd, newname)
}

function linkat(oldfd: integer, oldname: string, newfd: integer, newname: string) -> Error {
    return unix::linkat(oldfd, oldname, newfd, newname, 0)
}

function symlinkat(oldname: string, newfd: integer, newname: string) -> Error {
    return unix::symlinkat(oldname, newfd, newname)
}

function lstatat(parent: integer, name: string) -> (FileInfo, Error) {
    return lstatat_with_name(parent, name, name)
}

//go:linkname lstatat_with_name os.lstatatWithName
function lstatat_with_name(parent: integer, orig_name: string, name: string) -> (FileInfo, Error) {
    let mutable fs = FileStat {}
    {
        let err = unix::fstatat(parent, name, &fs.sys_field, unix::AT_SYMLINK_NOFOLLOW)
        if err != nil {
            return (nil, err)
        }
    }
    fill_file_stat_from_sys(&fs, orig_name)
    return (&fs, nil)
}

//go:linkname check_symlink os.checkSymlink
// check_symlink resolves the symlink name in parent,
// and returns errSymlink with the link contents.
// If name is not a symlink, return origError.
function check_symlink(parent: integer, name: string, orig_error: Error) -> Error {
    let (link, err) = readlinkat(parent, name)
    if err != nil {
        return orig_error
    }
    return link as ErrSymlink
}

function readlinkat(fd: integer, name: string) -> (string, Error) {
    {
        let mutable len = 128
        loop {
            let b = ([byte])::with_length(len)
            let mutable n: integer = 0
            let mutable e: Error = nil
            ignoring_eintr(function() -> Error {
                (n, e) = unix::readlinkat(fd, name, b)
                return e
            })
            if e == syscall::ERANGE {
                len *= 2
                continue
            }
            if e != nil {
                return ("", e)
            }
            n = max(n, 0)
            if n < len {
                return (b[0..<n] as string, nil)
            }
            len *= 2
        }
    }
}

//go:linkname is_link os.isLink
function is_link(fi: FileInfo) -> boolean {
    return fi.mode() & MODE_SYMLINK != 0
}

//go:linkname is_directory_link os.isDirectoryLink
// is_directory_link always returns false, because Unix systems don't have separate
// symlink types for files and directories.
// (See the Windows version of this function for more details.)
function is_directory_link(fi: FileInfo) -> boolean {
    return false
}
