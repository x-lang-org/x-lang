// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/walk.go
module fs

import errors
import path

// skip_dir is used as a return value from `WalkDirFunc` to indicate that
// the directory named in the call is to be skipped. It is not returned
// as an error by any function.
export let skip_dir = errors::new("skip this directory")

// skip_all is used as a return value from `WalkDirFunc` to indicate that
// all remaining files and directories are to be skipped. It is not returned
// as an error by any function.
export let skip_all = errors::new("skip everything and stop the walk")

// WalkDirFunc is the type of the function called by `walk_dir` to visit
// each file or directory.
// The path argument contains the argument to `walk_dir` as a prefix.
// That is, if WalkDir is called with root argument "dir" and finds a file
// named "a" in that directory, the walk function will be called with
// argument "dir/a".
// The d argument is the `DirEntry` for the named path.
// The error result returned by the function controls how `walk_dir`
// continues. If the function returns the special value `skip_dir`, WalkDir
// skips the current directory (path if d.IsDir() is true, otherwise
// path's parent directory). If the function returns the special value
// `skip_all`, WalkDir skips all remaining files and directories. Otherwise,
// if the function returns a non-nil error, WalkDir stops entirely and
// returns that error.
// The err argument reports an error related to path, signaling that
// `walk_dir` will not walk into that directory. The function can decide how
// to handle that error; as described earlier, returning the error will
// cause WalkDir to stop walking the entire tree.
// `walk_dir` calls the function with a non-nil err argument in two cases.
// First, if the initial `stat` on the root directory fails, WalkDir
// calls the function with path set to root, d set to nil, and err set to
// the error from [fs.Stat].
// Second, if a directory's ReadDir method (see `ReadDirFile`) fails, WalkDir calls the
// function with path set to the directory's path, d set to an
// `DirEntry` describing the directory, and err set to the error from
// ReadDir. In this second case, the function is called twice with the
// path of the directory: the first call is before the directory read is
// attempted and has err set to nil, giving the function a chance to
// return `skip_dir` or `skip_all` and avoid the ReadDir entirely. The second call
// is after a failed ReadDir and reports the error from ReadDir.
// (If ReadDir succeeds, there is no second call.)
// The differences between WalkDirFunc compared to [path/filepath.WalkFunc] are:
// - The second argument has type `DirEntry` instead of `FileInfo`.
// - The function is called before reading a directory, to allow `skip_dir`
// or `skip_all` to bypass the directory read entirely or skip all remaining
// files and directories respectively.
// - If a directory read fails, the function is called a second time
// for that directory to report the error.
export type WalkDirFunc = (string, DirEntry, Error) -> Error

// walk_dir_inner recursively descends path, calling walkDirFn.
function walk_dir_inner(fsys: FS, name: string, d: DirEntry, walk_dir_fn: WalkDirFunc) -> Error {
    {
        let mutable err = walk_dir_fn(name, d, nil)
        if err != nil or not d.is_dir() {
            if err == skip_dir and d.is_dir() {
                err = nil
            }
            return err
        }
    }
    let (dirs, mutable err) = read_dir(fsys, name)
    if err != nil {
        err = walk_dir_fn(name, d, err)
        if err != nil {
            if err == skip_dir and d.is_dir() {
                err = nil
            }
            return err
        }
    }
    for d1 in dirs {
        let name1 = path::join(name, d1.name())
        {
            let err = walk_dir_inner(fsys, name1, d1, walk_dir_fn)
            if err != nil {
                if err == skip_dir {
                    break
                }
                return err
            }
        }
    }
    return nil
}

// walk_dir walks the file tree rooted at root, calling fn for each file or
// directory in the tree, including root.
// All errors that arise visiting files and directories are filtered by fn:
// see the [fs.WalkDirFunc] documentation for details.
// The files are walked in lexical order, which makes the output deterministic
// but requires WalkDir to read an entire directory into memory before proceeding
// to walk that directory.
// WalkDir does not follow symbolic links found in directories,
// but if root itself is a symbolic link, its target will be walked.
export function walk_dir(fsys: FS, root: string, fn: WalkDirFunc) -> Error {
    let (info, mutable err) = stat(fsys, root)
    if err != nil {
        err = fn(root, nil, err)
    } else {
        err = walk_dir_inner(fsys, root, file_info_to_dir_entry(info), fn)
    }
    if err == skip_dir or err == skip_all {
        return nil
    }
    return err
}
