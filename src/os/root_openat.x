// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows || wasip1

// Translated from go1.27.5 src/os/root_openat.go
module os

import io.fs
import runtime
import slices
import sync
import syscall
import time
import unsafe as _

// Root_inner implementation for platforms with a function to open a file
// relative to a directory.
struct Root_inner {
    name_field: string,
    mu: sync::Mutex,
    fd: SysfdType,
    refs: integer,
    closed: boolean,
}

export function (mutable r: &Root_inner).close() -> Error {
    r.mu.lock()
    defer r.mu.unlock()
    if not r.closed and r.refs == 0 {
        syscall::close(r.fd)
    }
    r.closed = true
    runtime::set_finalizer(r, nil)
    return nil
}

function (mutable r: &Root_inner).incref() -> Error {
    r.mu.lock()
    defer r.mu.unlock()
    if r.closed {
        return err_closed
    }
    r.refs += 1
    return nil
}

function (mutable r: &Root_inner).decref() {
    r.mu.lock()
    defer r.mu.unlock()
    if r.refs <= 0 {
        panic("bad Root refcount")
    }
    r.refs -= 1
    if r.closed and r.refs == 0 {
        syscall::close(r.fd)
    }
}

export function (r: &Root_inner).name() -> string {
    return r.name_field
}

//go:linkname root_chmod os.rootChmod
function root_chmod(r: &Root, name: string, mode: FileMode) -> Error {
    let (_, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, chmodat(parent, name, mode))
    })
    if err != nil {
        return &PathError { op: "chmodat", path: name, err: err }
    }
    return nil
}

//go:linkname root_chown os.rootChown
function root_chown(r: &Root, name: string, uid: integer, gid: integer) -> Error {
    let (_, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, chownat(parent, name, uid, gid))
    })
    if err != nil {
        return &PathError { op: "chownat", path: name, err: err }
    }
    return nil
}

//go:linkname root_lchown os.rootLchown
function root_lchown(r: &Root, name: string, uid: integer, gid: integer) -> Error {
    let (_, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, lchownat(parent, name, uid, gid))
    })
    if err != nil {
        return &PathError { op: "lchownat", path: name, err: err }
    }
    return nil
}

//go:linkname root_chtimes os.rootChtimes
function root_chtimes(r: &Root, name: string, atime: time::Time, mtime: time::Time) -> Error {
    let (_, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, chtimesat(parent, name, atime, mtime))
    })
    if err != nil {
        return &PathError { op: "chtimesat", path: name, err: err }
    }
    return nil
}

//go:linkname root_mkdir os.rootMkdir
function root_mkdir(r: &Root, name: string, perm: FileMode) -> Error {
    let mutable flags = DO_IN_ROOT_CREATING_DIRECTORY as uint
    when runtime::GOOS is {
        "linux" | "windows" | "openbsd" => {
            flags |= DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH
        }
    }
    let (_, err) = do_in_root(r, name, flags, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, mkdirat(parent, name, perm))
    })
    if err != nil {
        return &PathError { op: "mkdirat", path: name, err: err }
    }
    return nil
}

//go:linkname root_mkdir_all os.rootMkdirAll
function root_mkdir_all(mutable r: &Root, fullname: string, perm: FileMode) -> Error {
    let open_dir_func = function(parent: SysfdType, name: string) -> (SysfdType, Error) {
        for try in 0..<2 {
            let (fd, err) = root_open_dir(parent, name)
            when err is {
                nil | ErrSymlink => {
                    return (fd, err)
                }
            }
            if try > 0 or not is_not_exist(err) {
                return (0, &PathError { op: "openat", err: err })
            }
            {
                let err = mkdirat(parent, name, perm)
                if err != nil and err != syscall::EEXIST {
                    return (0, &PathError { op: "mkdirat", err: err })
                }
            }
        }
        panic("unreachable")
    }
    let open_last_component_func = function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        let mutable err = mkdirat(parent, name, perm)
        if err == syscall::EEXIST {
            let (fi, e) = lstatat(parent, name)
            if e == nil {
                if fi.mode().is_dir() {
                    err = nil
                } else if is_link(fi) {
                    let (fi, e) = r.stat(fullname)
                    if e == nil and fi.mode().is_dir() {
                        err = nil
                    } else if e == nil {
                        err = syscall::ENOTDIR
                    } else if not is_not_exist(e) {
                        err = e
                    }
                }
            }
        }
        when err is {
            nil | ErrSymlink => {
                return (struct {}, err)
            }
        }
        return (struct {}, &PathError { op: "mkdirat", err: err })
    }
    let mutable flags = DO_IN_ROOT_CREATING_DIRECTORY as uint
    when runtime::GOOS is {
        "linux" | "windows" | "openbsd" => {
            flags |= DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH
        }
    }
    let (_, mutable err) = do_in_root(r, fullname, flags, open_dir_func, open_last_component_func)
    if err != nil {
        {
            let (_, ok) = try_as<&PathError>(err)
            if not ok {
                err = &PathError { op: "mkdirat", path: fullname, err: err }
            }
        }
    }
    return err
}

//go:linkname root_readlink os.rootReadlink
function root_readlink(r: &Root, name: string) -> (string, Error) {
    let (target, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (string, Error) {
        return readlinkat(parent, name)
    })
    if err != nil {
        return ("", &PathError { op: "readlinkat", path: name, err: err })
    }
    return (target, nil)
}

//go:linkname root_remove os.rootRemove
function root_remove(r: &Root, name: string) -> Error {
    let (_, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, removeat(parent, name))
    })
    if err != nil {
        return &PathError { op: "removeat", path: name, err: err }
    }
    return nil
}

//go:linkname root_remove_all os.rootRemoveAll
function root_remove_all(r: &Root, mutable name: string) -> Error {
    while name.length() > 0 and is_path_separator(name[name.length() - 1]) {
        name = name[..<name.length() - 1]
    }
    if ends_with_dot(name) {
        return &PathError { op: "RemoveAll", path: name, err: syscall::EINVAL }
    }
    let (_, err) = do_in_root(r, name, 0, nil, function(parent: SysfdType, name: string, ends_in_slash: boolean) -> (struct {}, Error) {
        return (struct {}, remove_all_from(parent, name))
    })
    if is_not_exist(err) {
        return nil
    }
    if err != nil {
        return &PathError { op: "RemoveAll", path: name, err: underlying_error(err) }
    }
    return err
}

//go:linkname root_rename os.rootRename
function root_rename(r: &Root, oldname: string, newname: string) -> Error {
    let (_, err) = do_in_root(r, oldname, 0, nil, function(oldparent: SysfdType, oldname: string, old_ends_in_slash: boolean) -> (struct {}, Error) {
        let mutable flags = DO_IN_ROOT_CREATING_DIRECTORY as uint
        if runtime::GOOS == "windows" {
            flags |= DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH
        }
        let (_, err) = do_in_root(r, newname, flags, nil, function(newparent: SysfdType, newname: string, new_ends_in_slash: boolean) -> (struct {}, Error) {
            if runtime::GOOS != "windows" and new_ends_in_slash {
                let (old_mode, err) = mode_at(oldparent, oldname)
                if err != nil {
                    return (struct {}, err)
                }
                if old_mode.type() != fs::MODE_DIR {
                    return (struct {}, syscall::ENOTDIR)
                }
            }
            let (fi, err) = lstatat(newparent, newname)
            if err == nil and fi.is_dir() {
                {
                    let (ofi, err) = lstatat(oldparent, oldname)
                    if err != nil {
                        return (struct {}, err)
                    } else if newname == oldname or not same_file(fi, ofi) {
                        return (struct {}, syscall::EEXIST)
                    }
                }
            }
            return (struct {}, renameat(oldparent, oldname, newparent, newname))
        })
        return (struct {}, err)
    })
    if err != nil {
        return &LinkError { op: "renameat", old: oldname, new: newname, err: err }
    }
    return err
}

//go:linkname root_link os.rootLink
function root_link(r: &Root, oldname: string, newname: string) -> Error {
    let (_, err) = do_in_root(r, oldname, 0, nil, function(oldparent: SysfdType, oldname: string, old_ends_in_slash: boolean) -> (struct {}, Error) {
        let mutable flags = 0 as uint
        if runtime::GOOS == "windows" {
            flags |= DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH
        }
        let (_, err) = do_in_root(r, newname, flags, nil, function(newparent: SysfdType, newname: string, new_ends_in_slash: boolean) -> (struct {}, Error) {
            return (struct {}, linkat(oldparent, oldname, newparent, newname))
        })
        return (struct {}, err)
    })
    if err != nil {
        return &LinkError { op: "linkat", old: oldname, new: newname, err: err }
    }
    return err
}

// DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH prevents doInRoot from applying special handling
// for paths which end in one or more slashes.
const DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH = 1

// DO_IN_ROOT_CREATING_DIRECTORY indicates that the operation is creating a directory.
// When a path ends in /, the last path component may name a file which does not exist.
const DO_IN_ROOT_CREATING_DIRECTORY = 2

// DO_IN_ROOT_ALWAYS_RESOLVE_TERMINAL_SLASH causes doInRoot to resolve symlinks in the last
// path component when a path ends in /, even on Windows. For example, this causes
// doInRoot to resolve "symlink/" as the link target of "symlink".
// POSIX path operations resolve symlinks in this case.
// Most Windows operations do not.
// This flag enforces the POSIX behavior.
const DO_IN_ROOT_ALWAYS_RESOLVE_TERMINAL_SLASH = 4

// do_in_root performs an operation on a path in a Root.
// It calls f with the FD or handle for the directory containing the last
// path element, the name of the last path element (not including slashes),
// and a boolean indicating whether the original path ended in one or more slashes.
// For example, given the path a/b/c it calls f with the FD for a/b and the name "c".
// It applies special handling for paths ending in a slash: When a path ends in a slash
// (for example "a/b/"), doInRoot will check the final component ("b") before calling f.
// If the final component is a symlink, doInRoot will resolve it.
// If the final component is neither a symlink nor a directory, doInRoot will return ENOTDIR.
// This behavior may be disabled by passing the doInRootNoHandleTerminalSlash flag.
// If openDirFunc is non-nil, it is called to open intermediate path elements.
// For example, given the path a/b/c openDirFunc will be called to open a and a/b in turn.
// f or openDirFunc may return errSymlink to indicate that the path element is a symlink
// which should be followed. Note that this can result in f being called multiple times
// with different names. For example, given the path "link" which is a symlink to "target",
// f is called with the path "link", returns errSymlink("target"), and is called again with
// the path "target".
// If f or openDirFunc return a *PathError, doInRoot will set PathError.Path to the
// full path which caused the error.
function do_in_root<T>(mutable r: &Root, name: string, flags: uint, mutable open_dir_func: (SysfdType, string) -> (SysfdType, Error), f: (SysfdType, string, boolean) -> (T, Error)) -> (T, Error) {
    let mutable ret: T = T::zero()
    let mutable err: Error = nil
    {
        let err = r.root.incref()
        if err != nil {
            return (ret, err)
        }
    }
    defer r.root.decref()
    let mutable parts: [string] = nil
    let mutable ends_in_slash: boolean = false
    (parts, ends_in_slash, err) = split_path_in_root(name, nil, nil)
    if err != nil {
        return (ret, err)
    }
    if open_dir_func == nil {
        open_dir_func = root_open_dir
    }
    let rootfd = r.root.fd
    let mutable dirfd = rootfd
    defer function() {
        if dirfd != rootfd {
            syscall::close(dirfd)
        }
    }()
    // When resolving .. path components, we restart path resolution from the root.
    // (We can't openat(dir, "..") to move up to the parent directory,
    // because dir may have moved since we opened it.)
    // To limit how many opens a malicious path can cause us to perform, we set
    // a limit on the total number of path steps and the total number of restarts
    // caused by .. components. If *both* limits are exceeded, we halt the operation.
    const MAX_STEPS = 255
    const MAX_RESTARTS = 8
    let mutable i = 0
    let mutable steps = 0
    let mutable restarts = 0
    let mutable symlinks = 0
    label 'loop:
    loop {
        steps += 1
        if steps > MAX_STEPS and restarts > MAX_RESTARTS {
            return (ret, syscall::ENAMETOOLONG)
        }
        if parts[i] == ".." {
            restarts += 1
            let mutable end = i + 1
            while end < parts.length() and parts[end] == ".." {
                end += 1
            }
            let count = end - i
            if count > i {
                return (ret, err_path_escapes)
            }
            parts = slices::delete(parts, i - count, end)
            if parts.length() == 0 {
                parts = ["."]
            }
            i = 0
            if dirfd != rootfd {
                syscall::close(dirfd)
            }
            dirfd = rootfd
            continue
        }
        if i == parts.length() - 1 {
            err = nil
            if ends_in_slash and flags & DO_IN_ROOT_NO_HANDLE_TERMINAL_SLASH == 0 {
                let mutable fi: FileInfo = nil
                (fi, err) = lstatat(dirfd, parts[i])
                when {
                    is_not_exist(err) and flags & DO_IN_ROOT_CREATING_DIRECTORY != 0 => {
                        err = nil
                    }
                    err != nil => {
                        return (ret, err)
                    }
                    fi.mode().type() == fs::MODE_DIR => {
                    }
                    is_link(fi) => {
                        if runtime::GOOS != "windows" or flags & DO_IN_ROOT_ALWAYS_RESOLVE_TERMINAL_SLASH != 0 {
                            err = check_symlink(dirfd, parts[i], syscall::ENOTDIR)
                        } else {
                            if not is_directory_link(fi) {
                                err = syscall::ENOTDIR
                            }
                        }
                    }
                    _ => {
                        err = syscall::ENOTDIR
                        return (ret, err)
                    }
                }
            }
            if err == nil {
                (ret, err) = f(dirfd, parts[i], ends_in_slash)
                if err == nil {
                    return (ret, err)
                }
            }
        } else {
            let mutable fd: SysfdType = 0
            (fd, err) = open_dir_func(dirfd, parts[i])
            if err == nil {
                if dirfd != rootfd {
                    syscall::close(dirfd)
                }
                dirfd = fd
            }
        }
        when err is {
            nil => {
            }
            ErrSymlink as e => {
                symlinks += 1
                if symlinks > ROOT_MAX_SYMLINKS {
                    return (ret, syscall::ELOOP)
                }
                let last_part = i == parts.length() - 1
                let (newparts, new_ends_in_slash, err) = split_path_in_root(e as string, parts[..<i], parts[i + 1..])
                if err != nil {
                    return (ret, err)
                }
                if last_part and new_ends_in_slash {
                    ends_in_slash = true
                }
                if newparts.length() < i or not slices::equal(parts[..<i], newparts[..<i]) {
                    i = 0
                    if dirfd != rootfd {
                        syscall::close(dirfd)
                    }
                    dirfd = rootfd
                }
                parts = newparts
                continue 'loop
            }
            &PathError as e => {
                e.path = parts[0]
                for part in parts[1..<i + 1] {
                    e.path += (PATH_SEPARATOR as string) + part
                }
                return (ret, e)
            }
            _ => {
                return (ret, err)
            }
        }
        i += 1
    }
}

//go:linkname mode_at os.modeAt
function mode_at(parent: SysfdType, name: string) -> (FileMode, Error) {
    let (fi, err) = lstatat(parent, name)
    if err != nil {
        return (0, err)
    }
    return (fi.mode(), nil)
}

// ErrSymlink reports that a file being operated on is actually a symlink,
// and the target of that symlink.
type ErrSymlink = string

export function (ErrSymlink).error() -> string {
    panic("errSymlink is not user-visible")
}
