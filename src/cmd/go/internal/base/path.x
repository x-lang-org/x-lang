// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/base/path.go
module base

import errors
import io.fs
import os
import path.filepath
import runtime
import strings
import sync

// uncached_cwd returns the current working directory.
// Most callers should use Cwd, which caches the result for future use.
// UncachedCwd is appropriate to call early in program startup before flag parsing,
// because the -C flag may change the current directory.
export function uncached_cwd() -> string {
    let (wd, err) = os::getwd()
    if err != nil {
        fatalf("cannot determine current directory: %v", err)
    }
    return wd
}

let cwd_once = sync::once_value(uncached_cwd)

// cwd returns the current working directory at the time of the first call.
export function cwd() -> string {
    return cwd_once()
}

// short_path returns an absolute or relative name for path, whatever is shorter.
// ShortPath should only be used when formatting paths for error messages.
export function short_path(path: string) -> string {
    {
        let (rel, err) = filepath::rel(cwd(), path)
        if err == nil and rel.length() < path.length() and same_file(rel, path) {
            return rel
        }
    }
    return path
}

function same_file(path1: string, path2: string) -> boolean {
    let (fi1, err1) = os::stat(path1)
    let (fi2, err2) = os::stat(path2)
    if err1 != nil or err2 != nil {
        return os::is_not_exist(err1) and os::is_not_exist(err2)
    }
    return os::same_file(fi1, fi2)
}

// short_path_error rewrites the path in err using base.ShortPath, if err is a wrapped PathError.
export function short_path_error(err: Error) -> Error {
    {
        let (mutable pe, ok) = errors::as_type<&fs::PathError>(err)
        if ok {
            pe.path = short_path(pe.path)
        }
    }
    return err
}

// rel_paths returns a copy of paths with absolute paths
// made relative to the current directory if they would be shorter.
export function rel_paths(paths: [string]) -> [string] {
    let mutable out = ([string])::with_capacity(paths.length())
    for p in paths {
        out = out.appending(short_path(p))
    }
    return out
}

// is_test_file reports whether the source file is a set of tests and should therefore
// be excluded from coverage analysis.
export function is_test_file(file: string) -> boolean {
    return strings::has_suffix(file, "_test.go")
}

// is_null reports whether the path is a common name for the null device.
// It returns true for /dev/null on Unix, or NUL (case-insensitive) on Windows.
export function is_null(path: string) -> boolean {
    if path == os::DEV_NULL {
        return true
    }
    if runtime::GOOS == "windows" {
        if strings::equal_fold(path, "NUL") {
            return true
        }
    }
    return false
}
