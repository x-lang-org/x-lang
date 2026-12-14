// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/fsys/glob.go
module fsys

import os
import path.filepath
import runtime
import sort
import strings
import io.fs

// glob is like filepath.Glob but uses the overlay file system.
export function glob(pattern: string) -> ([string], Error) {
    let mutable matches: [string] = nil
    let mutable err: Error = nil
    trace("Glob", pattern)
    {
        let (_, err) = filepath::match(pattern, "")
        if err != nil {
            return (nil, err)
        }
    }
    if not has_meta(pattern) {
        {
            (_, err) = lstat(pattern)
            if err != nil {
                return (nil, nil)
            }
        }
        return ([pattern], nil)
    }
    let (mutable dir, file) = filepath::split(pattern)
    let mutable volume_len = 0
    if runtime::GOOS == "windows" {
        (volume_len, dir) = clean_glob_path_windows(dir)
    } else {
        dir = clean_glob_path(dir)
    }
    if not has_meta(dir[volume_len..]) {
        return glob_inner(dir, file, nil)
    }
    if dir == pattern {
        return (nil, filepath::err_bad_pattern)
    }
    let mutable m: [string] = nil
    (m, err) = glob(dir)
    if err != nil {
        return (matches, err)
    }
    for d in m {
        (matches, err) = glob_inner(d, file, matches)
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
        filepath::SEPARATOR as string => {
            return path
        }
        _ => {
            return path[0..<path.length() - 1]
        }
    }
}

function volume_name_len(path: string) -> integer {
    let is_slash = function(c: uint8) -> boolean {
        return c == '\\' or c == '/'
    }
    if path.length() < 2 {
        return 0
    }
    let c = path[0]
    if path[1] == ':' and (('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z')) {
        return 2
    }
    {
        let l = path.length()
        if l >= 5 and is_slash(path[0]) and is_slash(path[1]) and not is_slash(path[2]) and path[2] != '.' {
            {
                let mutable n = 3
                while n < l - 1 {
                    if is_slash(path[n]) {
                        n += 1
                        if not is_slash(path[n]) {
                            if path[n] == '.' {
                                break
                            }
                            while n < l {
                                if is_slash(path[n]) {
                                    break
                                }
                                n += 1
                            }
                            return n
                        }
                        break
                    }
                    n += 1
                }
            }
        }
    }
    return 0
}

// clean_glob_path_windows is windows version of cleanGlobPath.
function clean_glob_path_windows(path: string) -> (integer, string) {
    let mutable vollen = volume_name_len(path)
    when {
        path == "" => {
            return (0, ".")
        }
        vollen + 1 == path.length() and os::is_path_separator(path[path.length() - 1]) => {
            return (vollen + 1, path)
        }
        vollen == path.length() and path.length() == 2 => {
            return (vollen, path + ".")
        }
        _ => {
            if vollen >= path.length() {
                vollen = path.length() - 1
            }
            return (vollen, path[0..<path.length() - 1])
        }
    }
}

// glob_inner searches for files matching pattern in the directory dir
// and appends them to matches. If the directory cannot be
// opened, it returns the existing matches. New matches are
// added in lexicographical order.
function glob_inner(dir: string, pattern: string, matches: [string]) -> ([string], Error) {
    let mutable m: [string] = nil
    let e: Error = nil
    m = matches
    let (fi, mutable err) = stat(dir)
    if err != nil {
        return (m, e)
    }
    if not fi.is_dir() {
        return (m, e)
    }
    let mutable list: [fs::DirEntry] = nil
    (list, err) = read_dir(dir)
    if err != nil {
        return (m, e)
    }
    let mutable names = ([string])::with_capacity(list.length())
    for info in list {
        names = names.appending(info.name())
    }
    sort::strings(names)
    for n in names {
        let (matched, err) = filepath::match(pattern, n)
        if err != nil {
            return (m, err)
        }
        if matched {
            m = m.appending(filepath::join(dir, n))
        }
    }
    return (m, e)
}

// has_meta reports whether path contains any of the magic characters
// recognized by filepath.Match.
function has_meta(path: string) -> boolean {
    let mutable magic_chars = "*?["
    if runtime::GOOS != "windows" {
        magic_chars = "*?[\\"
    }
    return strings::contains_any(path, magic_chars)
}
