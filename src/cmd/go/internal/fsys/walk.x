// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/fsys/walk.go
module fsys

import io.fs
import path.filepath

// walk_dir is like filepath.WalkDir but over the virtual file system.
export function walk_dir(root: string, fn: fs::WalkDirFunc) -> Error {
    let (info, mutable err) = lstat(root)
    if err != nil {
        err = fn(root, nil, err)
    } else {
        err = walk_dir_inner(root, fs::file_info_to_dir_entry(info), fn)
    }
    if err == filepath::skip_dir or err == filepath::skip_all {
        return nil
    }
    return err
}

// walk_dir_inner recursively descends path, calling walkDirFn.
function walk_dir_inner(path: string, d: fs::DirEntry, walk_dir_fn: fs::WalkDirFunc) -> Error {
    {
        let mutable err = walk_dir_fn(path, d, nil)
        if err != nil or not d.is_dir() {
            if err == filepath::skip_dir and d.is_dir() {
                err = nil
            }
            return err
        }
    }
    let (dirs, mutable err) = read_dir(path)
    if err != nil {
        err = walk_dir_fn(path, d, err)
        if err != nil {
            if err == filepath::skip_dir and d.is_dir() {
                err = nil
            }
            return err
        }
    }
    for d1 in dirs {
        let path1 = filepath::join(path, d1.name())
        {
            let err = walk_dir_inner(path1, d1, walk_dir_fn)
            if err != nil {
                if err == filepath::skip_dir {
                    break
                }
                return err
            }
        }
    }
    return nil
}
