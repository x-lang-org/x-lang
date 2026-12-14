// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (js && wasm) || plan9

// Translated from go1.27.5 src/os/root_noopenat.go
module os

import errors
import internal.filepathlite
import internal.stringslite
import sync.atomic
import syscall
import time
import unsafe as _

// Root_inner implementation for platforms with no openat.
// Currently plan9 and js.
struct Root_inner {
    name_field: string,
    closed: atomic::Bool,
}

//go:linkname open_root_nolog os.openRootNolog
// open_root_nolog is OpenRoot.
function open_root_nolog(name: string) -> (&Root, Error) {
    let (r, err) = new_root(name)
    if err != nil {
        return (nil, &PathError { op: "open", path: name, err: err })
    }
    return (r, nil)
}

//go:linkname open_root_in_root os.openRootInRoot
// open_root_in_root is Root.OpenRoot.
function open_root_in_root(mutable r: &Root, name: string) -> (&Root, Error) {
    {
        let err = check_path_escapes(r, name)
        if err != nil {
            return (nil, &PathError { op: "openat", path: name, err: err })
        }
    }
    let mutable err: Error = nil
    (r, err) = new_root(join_path(r.root.name_field, name))
    if err != nil {
        return (nil, &PathError { op: "openat", path: name, err: err })
    }
    return (r, nil)
}

//go:linkname new_root os.newRoot
// new_root returns a new Root.
// If fd is not a directory, it closes it and returns an error.
function new_root(name: string) -> (&Root, Error) {
    let (fi, err) = stat(name)
    if err != nil {
        return (nil, (assert_as<&PathError>(err)).err)
    }
    if not fi.is_dir() {
        return (nil, errors::new("not a directory"))
    }
    return (&Root { root: &Root_inner { name_field: name } }, nil)
}

export function (mutable r: &Root_inner).close() -> Error {
    r.closed.store(true)
    return nil
}

export function (r: &Root_inner).name() -> string {
    return r.name_field
}

//go:linkname root_open_file_nolog os.rootOpenFileNolog
// root_open_file_nolog is Root.OpenFile.
function root_open_file_nolog(r: &Root, name: string, flag: integer, perm: FileMode) -> (&File, Error) {
    {
        let err = check_path_escapes(r, name)
        if err != nil {
            return (nil, &PathError { op: "openat", path: name, err: err })
        }
    }
    let (f, err) = open_file_nolog(join_path(r.root.name_field, name), flag, perm)
    if err != nil {
        return (nil, &PathError { op: "openat", path: name, err: underlying_error(err) })
    }
    return (f, nil)
}

//go:linkname root_stat os.rootStat
function root_stat(r: &Root, name: string, lstat_1: boolean) -> (FileInfo, Error) {
    let mutable fi: FileInfo = nil
    let mutable err: Error = nil
    if lstat_1 {
        err = check_path_escapes_lstat(r, name)
        if err == nil {
            (fi, err) = lstat(join_path(r.root.name_field, name))
        }
    } else {
        err = check_path_escapes(r, name)
        if err == nil {
            (fi, err) = stat(join_path(r.root.name_field, name))
        }
    }
    if err != nil {
        return (nil, &PathError { op: "statat", path: name, err: underlying_error(err) })
    }
    return (fi, nil)
}

//go:linkname root_chmod os.rootChmod
function root_chmod(r: &Root, name: string, mode: FileMode) -> Error {
    {
        let err = check_path_escapes(r, name)
        if err != nil {
            return &PathError { op: "chmodat", path: name, err: err }
        }
    }
    {
        let err = chmod(join_path(r.root.name_field, name), mode)
        if err != nil {
            return &PathError { op: "chmodat", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_chown os.rootChown
function root_chown(r: &Root, name: string, uid: integer, gid: integer) -> Error {
    {
        let err = check_path_escapes(r, name)
        if err != nil {
            return &PathError { op: "chownat", path: name, err: err }
        }
    }
    {
        let err = chown(join_path(r.root.name_field, name), uid, gid)
        if err != nil {
            return &PathError { op: "chownat", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_lchown os.rootLchown
function root_lchown(r: &Root, name: string, uid: integer, gid: integer) -> Error {
    {
        let err = check_path_escapes_lstat(r, name)
        if err != nil {
            return &PathError { op: "lchownat", path: name, err: err }
        }
    }
    {
        let err = lchown(join_path(r.root.name_field, name), uid, gid)
        if err != nil {
            return &PathError { op: "lchownat", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_chtimes os.rootChtimes
function root_chtimes(r: &Root, name: string, atime: time::Time, mtime: time::Time) -> Error {
    {
        let err = check_path_escapes(r, name)
        if err != nil {
            return &PathError { op: "chtimesat", path: name, err: err }
        }
    }
    {
        let err = chtimes(join_path(r.root.name_field, name), atime, mtime)
        if err != nil {
            return &PathError { op: "chtimesat", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_mkdir os.rootMkdir
function root_mkdir(r: &Root, name: string, perm: FileMode) -> Error {
    {
        let err = check_path_escapes(r, name)
        if err != nil {
            return &PathError { op: "mkdirat", path: name, err: err }
        }
    }
    if name == "" {
        return &PathError { op: "mkdirat", path: name, err: syscall::ENOENT }
    }
    {
        let err = mkdir(join_path(r.root.name_field, name), perm)
        if err != nil {
            return &PathError { op: "mkdirat", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_mkdir_all os.rootMkdirAll
function root_mkdir_all(r: &Root, name: string, perm: FileMode) -> Error {
    {
        let err = check_path_escapes(r, name)
        if err == err_path_escapes {
            return &PathError { op: "mkdirat", path: name, err: err }
        }
    }
    if name == "" {
        return &PathError { op: "mkdirat", path: name, err: syscall::ENOENT }
    }
    let prefix = r.root.name_field + (PATH_SEPARATOR as string)
    {
        let err = mkdir_all(prefix + name, perm)
        if err != nil {
            {
                let (mutable pe, ok) = try_as<&PathError>(err)
                if ok {
                    pe.op = "mkdirat"
                    pe.path = stringslite::trim_prefix(pe.path, prefix)
                    return pe
                }
            }
            return &PathError { op: "mkdirat", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_remove os.rootRemove
function root_remove(r: &Root, name: string) -> Error {
    {
        let err = check_path_escapes_lstat(r, name)
        if err != nil {
            return &PathError { op: "removeat", path: name, err: err }
        }
    }
    if ends_with_dot(name) {
        if filepathlite::clean(name) == "." {
            return &PathError { op: "removeat", path: name, err: err_path_escapes }
        }
    }
    {
        let err = remove(join_path(r.root.name_field, name))
        if err != nil {
            return &PathError { op: "removeat", path: name, err: underlying_error(err) }
        }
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
    {
        let err = check_path_escapes_lstat(r, name)
        if err != nil {
            if err == syscall::ENOTDIR {
                return nil
            }
            return &PathError { op: "RemoveAll", path: name, err: err }
        }
    }
    {
        let err = remove_all(join_path(r.root.name_field, name))
        if err != nil {
            return &PathError { op: "RemoveAll", path: name, err: underlying_error(err) }
        }
    }
    return nil
}

//go:linkname root_readlink os.rootReadlink
function root_readlink(r: &Root, mutable name: string) -> (string, Error) {
    {
        let err = check_path_escapes_lstat(r, name)
        if err != nil {
            return ("", &PathError { op: "readlinkat", path: name, err: err })
        }
    }
    let mutable err: Error = nil
    (name, err) = readlink(join_path(r.root.name_field, name))
    if err != nil {
        return ("", &PathError { op: "readlinkat", path: name, err: underlying_error(err) })
    }
    return (name, nil)
}

//go:linkname root_rename os.rootRename
function root_rename(r: &Root, oldname: string, newname: string) -> Error {
    {
        let err = check_path_escapes_lstat(r, oldname)
        if err != nil {
            return &PathError { op: "renameat", path: oldname, err: err }
        }
    }
    {
        let err = check_path_escapes_lstat(r, newname)
        if err != nil {
            return &PathError { op: "renameat", path: newname, err: err }
        }
    }
    let err = rename(join_path(r.root.name_field, oldname), join_path(r.root.name_field, newname))
    if err != nil {
        return &LinkError { op: "renameat", old: oldname, new: newname, err: underlying_error(err) }
    }
    return nil
}

//go:linkname root_link os.rootLink
function root_link(r: &Root, oldname: string, newname: string) -> Error {
    {
        let err = check_path_escapes_lstat(r, oldname)
        if err != nil {
            return &PathError { op: "linkat", path: oldname, err: err }
        }
    }
    let full_old_name = join_path(r.root.name_field, oldname)
    {
        let (fs, err) = lstat(full_old_name)
        if err == nil and fs.mode() & MODE_SYMLINK != 0 {
            return &PathError { op: "linkat", path: oldname, err: errors::new("cannot create a hard link to a symlink") }
        }
    }
    {
        let err = check_path_escapes_lstat(r, newname)
        if err != nil {
            return &PathError { op: "linkat", path: newname, err: err }
        }
    }
    let err = link(full_old_name, join_path(r.root.name_field, newname))
    if err != nil {
        return &LinkError { op: "linkat", old: oldname, new: newname, err: underlying_error(err) }
    }
    return nil
}

//go:linkname root_symlink os.rootSymlink
function root_symlink(r: &Root, oldname: string, newname: string) -> Error {
    {
        let err = check_path_escapes_lstat(r, newname)
        if err != nil {
            return &PathError { op: "symlinkat", path: newname, err: err }
        }
    }
    let err = symlink(oldname, join_path(r.root.name_field, newname))
    if err != nil {
        return &LinkError { op: "symlinkat", old: oldname, new: newname, err: underlying_error(err) }
    }
    return nil
}
