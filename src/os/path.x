// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/path.go
module os

import internal.filepathlite
import syscall
import unsafe as _

//go:linkname mkdir_all os.MkdirAll
// mkdir_all creates a directory named path,
// along with any necessary parents, and returns nil,
// or else returns an error.
// The permission bits perm (before umask) are used for all
// directories that MkdirAll creates.
// If path is already a directory, MkdirAll does nothing
// and returns nil.
export function mkdir_all(path: string, perm: FileMode) -> Error {
    let (dir, mutable err) = stat(path)
    if err == nil {
        if dir.is_dir() {
            return nil
        }
        return &PathError { op: "mkdir", path: path, err: syscall::ENOTDIR }
    }
    let mutable i = path.length() - 1
    while i >= 0 and is_path_separator(path[i]) {
        i -= 1
    }
    while i >= 0 and not is_path_separator(path[i]) {
        i -= 1
    }
    if i < 0 {
        i = 0
    }
    {
        let parent = path[..<i]
        if parent.length() > filepathlite::volume_name(path).length() {
            err = mkdir_all(parent, perm)
            if err != nil {
                return err
            }
        }
    }
    err = mkdir(path, perm)
    if err != nil {
        let (dir, err1) = lstat(path)
        if err1 == nil and dir.is_dir() {
            return nil
        }
        return err
    }
    return nil
}

//go:linkname remove_all os.RemoveAll
// remove_all removes path and any children it contains.
// It removes everything it can but returns the first error
// it encounters. If the path does not exist, RemoveAll
// returns nil (no error).
// If there is an error, it will be of type `&PathError`.
export function remove_all(path: string) -> Error {
    return remove_all_inner(path)
}

//go:linkname ends_with_dot os.endsWithDot
// ends_with_dot reports whether the final component of path is ".".
function ends_with_dot(path: string) -> boolean {
    if path == "." {
        return true
    }
    if path.length() >= 2 and path[path.length() - 1] == '.' and is_path_separator(path[path.length() - 2]) {
        return true
    }
    return false
}
