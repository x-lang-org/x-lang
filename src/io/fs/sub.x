// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/sub.go
module fs

import errors
import path

// A SubFS is a file system with a Sub method.
export interface SubFS extends FS {
    function sub(dir: string) -> (FS, Error)
}

// sub returns an `FS` corresponding to the subtree rooted at fsys's dir.
// If dir is ".", Sub returns fsys unchanged.
// Otherwise, if fsys implements `SubFS`, Sub returns fsys.Sub(dir).
// Otherwise, Sub returns a new `FS` implementation sub that,
// in effect, implements sub.Open(name) as fsys.Open(path.Join(dir, name)).
// The implementation also translates calls to ReadDir, ReadFile,
// ReadLink, Lstat, and Glob appropriately. Sub does not check if the
// directory currently exists.
// Note that Sub(os.DirFS("/"), "prefix") is equivalent to os.DirFS("/prefix")
// and that neither of them guarantees to avoid operating system
// accesses outside "/prefix", because the implementation of [os.DirFS]
// does not check for symbolic links inside "/prefix" that point to
// other directories. That is, [os.DirFS] is not a general substitute for a
// chroot-style security mechanism, and Sub does not change that fact.
// Use [os.Root] to constrain access to particular directory trees.
export function sub(fsys: FS, dir: string) -> (FS, Error) {
    if not valid_path(dir) {
        return (nil, &PathError { op: "sub", path: dir, err: err_invalid })
    }
    if dir == "." {
        return (fsys, nil)
    }
    {
        let (fsys, ok) = try_as<SubFS>(fsys)
        if ok {
            return fsys.sub(dir)
        }
    }
    return (&SubFS_inner { fsys: fsys, dir: dir }, nil)
}

struct SubFS_inner {
    fsys: FS,
    dir: string,
}

// SubFS.full_name maps name to the fully-qualified name dir/name.
function (f: &SubFS_inner).full_name(op: string, name: string) -> (string, Error) {
    if not valid_path(name) {
        return ("", &PathError { op: op, path: name, err: err_invalid })
    }
    return (path::join(f.dir, name), nil)
}

// SubFS.shorten maps name, which should start with f.dir, back to the suffix after f.dir.
function (f: &SubFS_inner).shorten(name: string) -> (string, boolean) {
    if name == f.dir {
        return (".", true)
    }
    if name.length() >= f.dir.length() + 2 and name[f.dir.length()] == '/' and name[..<f.dir.length()] == f.dir {
        return (name[f.dir.length() + 1..], true)
    }
    return ("", false)
}

// SubFS.fix_err shortens any reported names in PathErrors by stripping f.dir.
function (mutable f: &SubFS_inner).fix_err(err: Error) -> Error {
    {
        let (mutable e, ok) = try_as<&PathError>(err)
        if ok {
            {
                let (short, ok) = f.shorten(e.path)
                if ok {
                    e.path = short
                }
            }
        }
    }
    return err
}

export function (mutable f: &SubFS_inner).open(name: string) -> (File, Error) {
    let (full, mutable err) = f.full_name("open", name)
    if err != nil {
        return (nil, err)
    }
    let mutable file: File = nil
    (file, err) = f.fsys.open(full)
    return (file, f.fix_err(err))
}

export function (mutable f: &SubFS_inner).read_dir(name: string) -> ([DirEntry], Error) {
    let (full, mutable err) = f.full_name("read", name)
    if err != nil {
        return (nil, err)
    }
    let mutable dir: [DirEntry] = nil
    (dir, err) = read_dir(f.fsys, full)
    return (dir, f.fix_err(err))
}

export function (mutable f: &SubFS_inner).read_file(name: string) -> ([byte], Error) {
    let (full, mutable err) = f.full_name("read", name)
    if err != nil {
        return (nil, err)
    }
    let mutable data: [byte] = nil
    (data, err) = read_file(f.fsys, full)
    return (data, f.fix_err(err))
}

export function (mutable f: &SubFS_inner).read_link(name: string) -> (string, Error) {
    let (full, mutable err) = f.full_name("readlink", name)
    if err != nil {
        return ("", err)
    }
    let mutable target: string = ""
    (target, err) = read_link(f.fsys, full)
    if err != nil {
        return ("", f.fix_err(err))
    }
    return (target, nil)
}

export function (mutable f: &SubFS_inner).lstat(name: string) -> (FileInfo, Error) {
    let (full, mutable err) = f.full_name("lstat", name)
    if err != nil {
        return (nil, err)
    }
    let mutable info: FileInfo = nil
    (info, err) = lstat(f.fsys, full)
    if err != nil {
        return (nil, f.fix_err(err))
    }
    return (info, nil)
}

export function (mutable f: &SubFS_inner).glob(pattern: string) -> ([string], Error) {
    {
        let (_, err) = path::match(pattern, "")
        if err != nil {
            return (nil, err)
        }
    }
    if pattern == "." {
        return (["."], nil)
    }
    let full = f.dir + "/" + pattern
    let (mutable list, err) = glob(f.fsys, full)
    for (i, name) in list {
        let (name, ok) = f.shorten(name)
        if not ok {
            return (nil, errors::new("invalid result from inner fsys Glob: " + name + " not in " + f.dir))
        }
        list[i] = name
    }
    return (list, f.fix_err(err))
}

export function (mutable f: &SubFS_inner).sub(dir: string) -> (FS, Error) {
    if dir == "." {
        return (f, nil)
    }
    let (full, err) = f.full_name("sub", dir)
    if err != nil {
        return (nil, err)
    }
    return (&SubFS_inner { fsys: f.fsys, dir: full }, nil)
}
