// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/os/root_js.go
module os

import errors
import slices
import syscall
import unsafe as _

//go:linkname check_path_escapes os.checkPathEscapes
// check_path_escapes reports whether name escapes the root.
// Due to the lack of openat, checkPathEscapes is subject to TOCTOU races
// when symlinks change during the resolution process.
function check_path_escapes(r: &Root, name: string) -> Error {
    return check_path_escapes_internal(r, name, false)
}

//go:linkname check_path_escapes_lstat os.checkPathEscapesLstat
// check_path_escapes_lstat reports whether name escapes the root.
// It does not resolve symlinks in the final path component.
// Due to the lack of openat, checkPathEscapes is subject to TOCTOU races
// when symlinks change during the resolution process.
function check_path_escapes_lstat(r: &Root, name: string) -> Error {
    return check_path_escapes_internal(r, name, true)
}

//go:linkname check_path_escapes_internal os.checkPathEscapesInternal
function check_path_escapes_internal(mutable r: &Root, name: string, lstat_1: boolean) -> Error {
    if r.root.closed.load() {
        return err_closed
    }
    let (mutable parts, mutable ends_in_slash, err) = split_path_in_root(name, nil, nil)
    if err != nil {
        return err
    }
    let mutable i = 0
    let mutable symlinks = 0
    let mutable base = r.root.name_field
    while i < parts.length() {
        if parts[i] == ".." {
            let mutable end = i + 1
            while end < parts.length() and parts[end] == ".." {
                end += 1
            }
            let count = end - i
            if count > i {
                return err_path_escapes
            }
            parts = slices::delete(parts, i - count, end)
            i -= count
            base = r.root.name_field
            for j in 0..<i {
                base = join_path(base, parts[j])
            }
            continue
        }
        let part = parts[i]
        if i == parts.length() - 1 {
            if lstat_1 and not ends_in_slash {
                break
            }
        }
        let next = join_path(base, part)
        let (fi, err) = lstat(next)
        if err != nil {
            if is_not_exist(err) {
                return nil
            }
            return underlying_error(err)
        }
        if fi.mode() & MODE_SYMLINK != 0 {
            let (link, mutable err) = readlink(next)
            if err != nil {
                return err_path_escapes
            }
            symlinks += 1
            if symlinks > ROOT_MAX_SYMLINKS {
                return errors::new("too many symlinks")
            }
            let mutable newparts: [string] = nil
            let mutable new_ends_in_slash: boolean = false
            (newparts, new_ends_in_slash, err) = split_path_in_root(link, parts[..<i], parts[i + 1..])
            if err != nil {
                return err
            }
            if i == parts.length() - 1 and new_ends_in_slash {
                ends_in_slash = true
            }
            parts = newparts
            continue
        }
        if not fi.is_dir() and i < parts.length() - 1 {
            return syscall::ENOTDIR
        }
        base = next
        i += 1
    }
    return nil
}
