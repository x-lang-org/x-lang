// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/fs/glob.go
module fs

import path

// A GlobFS is a file system with a Glob method.
export interface GlobFS extends FS {
    function glob(pattern: string) -> ([string], Error)
}

// glob returns the names of all files matching pattern or nil
// if there is no matching file. The syntax of patterns is the same
// as in `path::match`. The pattern may describe hierarchical names such as
// usr/*/bin/ed.
// Glob ignores file system errors such as I/O errors reading directories.
// The only possible returned error is `path::err_bad_pattern`, reporting that
// the pattern is malformed.
// If fsys implements `GlobFS`, Glob calls fsys.Glob.
// Otherwise, Glob uses `read_dir` to traverse the directory tree
// and look for matches for the pattern.
export function glob(fsys: FS, pattern: string) -> ([string], Error) {
    return glob_with_limit(fsys, pattern, 0)
}

function glob_with_limit(fsys: FS, pattern: string, depth: integer) -> ([string], Error) {
    let mutable matches: [string] = nil
    let mutable err: Error = nil
    // This limit is added to prevent stack exhaustion issues. See
    // CVE-2022-30630.
    const PATH_SEPARATORS_LIMIT = 10000
    if depth > PATH_SEPARATORS_LIMIT {
        return (nil, path::err_bad_pattern)
    }
    {
        let (fsys, ok) = try_as<GlobFS>(fsys)
        if ok {
            return fsys.glob(pattern)
        }
    }
    {
        let (_, err) = path::match(pattern, "")
        if err != nil {
            return (nil, err)
        }
    }
    if not has_meta(pattern) {
        {
            (_, err) = stat(fsys, pattern)
            if err != nil {
                return (nil, nil)
            }
        }
        return ([pattern], nil)
    }
    let (mutable dir, file) = path::split(pattern)
    dir = clean_glob_path(dir)
    if not has_meta(dir) {
        return glob_inner(fsys, dir, file, nil)
    }
    if dir == pattern {
        return (nil, path::err_bad_pattern)
    }
    let mutable m: [string] = nil
    (m, err) = glob_with_limit(fsys, dir, depth + 1)
    if err != nil {
        return (nil, err)
    }
    for d in m {
        (matches, err) = glob_inner(fsys, d, file, matches)
        if err != nil {
            return (matches, err)
        }
    }
    return (matches, err)
}

// clean_glob_path prepares path for glob matching.
function clean_glob_path(path: string) -> string {
    when path is {
        "" => {
            return "."
        }
        _ => {
            return path[0..<path.length() - 1]
        }
    }
}

// glob_inner searches for files matching pattern in the directory dir
// and appends them to matches, returning the updated slice.
// If the directory cannot be opened, glob returns the existing matches.
// New matches are added in lexicographical order.
function glob_inner(fs: FS, dir: string, pattern: string, matches: [string]) -> ([string], Error) {
    let mutable m: [string] = nil
    let e: Error = nil
    m = matches
    let (infos, err) = read_dir(fs, dir)
    if err != nil {
        return (m, e)
    }
    for info in infos {
        let n = info.name()
        let (matched, err) = path::match(pattern, n)
        if err != nil {
            return (m, err)
        }
        if matched {
            m = m.appending(path::join(dir, n))
        }
    }
    return (m, e)
}

// has_meta reports whether path contains any of the magic characters
// recognized by path.Match.
function has_meta(path: string) -> boolean {
    {
        let mutable i = 0
        while i < path.length() {
            when path[i] is {
                '*' | '?' | '[' | '\\' => {
                    return true
                }
            }
            i += 1
        }
    }
    return false
}
