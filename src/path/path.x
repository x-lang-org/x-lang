// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package path implements utility routines for manipulating slash-separated
// paths.
//
// The path package should only be used for paths separated by forward
// slashes, such as the paths in URLs. This package does not deal with
// Windows paths with drive letters or backslashes; to manipulate
// operating system paths, use the [path/filepath] package.

// Translated from go1.27.5 src/path/path.go
module path

import internal.bytealg

// A lazybuf is a lazily constructed path buffer.
// It supports append, reading previously appended bytes,
// and retrieving the final string. It does not allocate a buffer
// to hold the output until that output diverges from s.
struct Lazybuf {
    s: string,
    buf: [byte],
    w: integer,
}

function (b: &Lazybuf).index(i: integer) -> byte {
    if b.buf != nil {
        return b.buf[i]
    }
    return b.s[i]
}

function (mutable b: &Lazybuf).append(c: byte) {
    if b.buf == nil {
        if b.w < b.s.length() and b.s[b.w] == c {
            b.w += 1
            return
        }
        b.buf = ([byte])::with_length(b.s.length())
        b.buf.copy_from(b.s[..<b.w])
    }
    b.buf[b.w] = c
    b.w += 1
}

function (b: &Lazybuf).string() -> string {
    if b.buf == nil {
        return b.s[..<b.w]
    }
    return b.buf[..<b.w] as string
}

// clean returns the shortest path name equivalent to path
// by purely lexical processing. It applies the following rules
// iteratively until no further processing can be done:
// 1. Replace multiple slashes with a single slash.
// 2. Eliminate each . path name element (the current directory).
// 3. Eliminate each inner .. path name element (the parent directory)
// along with the non-.. element that precedes it.
// 4. Eliminate .. elements that begin a rooted path:
// that is, replace "/.." by "/" at the beginning of a path.
// The returned path ends in a slash only if it is the root "/".
// If the result of this process is an empty string, Clean
// returns the string ".".
// See also Rob Pike, “Lexical File Names in Plan 9 or
// Getting Dot-Dot Right,”
// https://9p.io/sys/doc/lexnames.html
export function clean(path: string) -> string {
    if path == "" {
        return "."
    }
    let rooted = path[0] == '/'
    let n = path.length()
    let mutable out = Lazybuf { s: path }
    let mutable r = 0
    let mutable dotdot = 0
    if rooted {
        out.append('/')
        (r, dotdot) = (1, 1)
    }
    while r < n {
        when {
            path[r] == '/' => {
                r += 1
            }
            path[r] == '.' and (r + 1 == n or path[r + 1] == '/') => {
                r += 1
            }
            path[r] == '.' and path[r + 1] == '.' and (r + 2 == n or path[r + 2] == '/') => {
                r += 2
                when {
                    out.w > dotdot => {
                        out.w -= 1
                        while out.w > dotdot and out.index(out.w) != '/' {
                            out.w -= 1
                        }
                    }
                    not rooted => {
                        if out.w > 0 {
                            out.append('/')
                        }
                        out.append('.')
                        out.append('.')
                        dotdot = out.w
                    }
                }
            }
            _ => {
                if (rooted and out.w != 1) or (not rooted and out.w != 0) {
                    out.append('/')
                }
                while r < n and path[r] != '/' {
                    out.append(path[r])
                    r += 1
                }
            }
        }
    }
    if out.w == 0 {
        return "."
    }
    return out.string()
}

// split splits path immediately following the final slash,
// separating it into a directory and file name component.
// If there is no slash in path, Split returns an empty dir and
// file set to path.
// The returned values have the property that path = dir+file.
export function split(path: string) -> (string, string) {
    let i = bytealg::last_index_byte_string(path, '/')
    return (path[..<i + 1], path[i + 1..])
}

// join joins any number of path elements into a single path,
// separating them with slashes. Empty elements are ignored.
// The result is Cleaned. However, if the argument list is
// empty or all its elements are empty, Join returns
// an empty string.
export function join(elem: [string]...) -> string {
    let mutable size = 0
    for e in elem {
        size += e.length()
    }
    if size == 0 {
        return ""
    }
    let mutable buf = ([byte])::with_capacity(size + elem.length() - 1)
    for e in elem {
        if buf.length() > 0 or e != "" {
            if buf.length() > 0 {
                buf = buf.appending('/')
            }
            buf = buf.extend(e)
        }
    }
    return clean(buf as string)
}

// ext returns the file name extension used by path.
// The extension is the suffix beginning at the final dot
// in the final slash-separated element of path;
// it is empty if there is no dot.
export function ext(path: string) -> string {
    {
        let mutable i = path.length() - 1
        while i >= 0 and path[i] != '/' {
            if path[i] == '.' {
                return path[i..]
            }
            i -= 1
        }
    }
    return ""
}

// base returns the last element of path.
// Trailing slashes are removed before extracting the last element.
// If the path is empty, Base returns ".".
// If the path consists entirely of slashes, Base returns "/".
export function base(mutable path: string) -> string {
    if path == "" {
        return "."
    }
    while path.length() > 0 and path[path.length() - 1] == '/' {
        path = path[0..<path.length() - 1]
    }
    {
        let i = bytealg::last_index_byte_string(path, '/')
        if i >= 0 {
            path = path[i + 1..]
        }
    }
    if path == "" {
        return "/"
    }
    return path
}

// is_abs reports whether the path is absolute.
export function is_abs(path: string) -> boolean {
    return path.length() > 0 and path[0] == '/'
}

// dir returns all but the last element of path, typically the path's directory.
// After dropping the final element using `split`, the path is Cleaned and trailing
// slashes are removed.
// If the path is empty, Dir returns ".".
// If the path consists entirely of slashes followed by non-slash bytes, Dir
// returns a single slash. In any other case, the returned path does not end in a
// slash.
export function dir(path: string) -> string {
    let (dir, _) = split(path)
    return clean(dir)
}
