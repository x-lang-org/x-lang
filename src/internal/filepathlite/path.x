// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package filepathlite implements a subset of path/filepath,
// only using packages which may be imported by "os".
//
// Tests for these functions are in path/filepath.

// Translated from go1.27.5 src/internal/filepathlite/path.go
module filepathlite

import errors
import internal.stringslite
import io.fs
import slices

let err_invalid_path = errors::new("invalid path")

// A lazybuf is a lazily constructed path buffer.
// It supports append, reading previously appended bytes,
// and retrieving the final string. It does not allocate a buffer
// to hold the output until that output diverges from s.
struct Lazybuf {
    path: string,
    buf: [byte],
    w: integer,
    vol_and_path: string,
    vol_len: integer,
}

function (b: &Lazybuf).index(i: integer) -> byte {
    if b.buf != nil {
        return b.buf[i]
    }
    return b.path[i]
}

function (mutable b: &Lazybuf).append(c: byte) {
    if b.buf == nil {
        if b.w < b.path.length() and b.path[b.w] == c {
            b.w += 1
            return
        }
        b.buf = ([byte])::with_length(b.path.length())
        b.buf.copy_from(b.path[..<b.w])
    }
    b.buf[b.w] = c
    b.w += 1
}

function (mutable b: &Lazybuf).prepend(prefix: [byte]...) {
    b.buf = slices::insert(b.buf, 0, prefix...)
    b.w += prefix.length()
}

function (b: &Lazybuf).string() -> string {
    if b.buf == nil {
        return b.vol_and_path[..<b.vol_len + b.w]
    }
    return b.vol_and_path[..<b.vol_len] + (b.buf[..<b.w] as string)
}

// clean is filepath.Clean.
export function clean(mutable path: string) -> string {
    let original_path = path
    let vol_len = volume_name_len_inner(path)
    path = path[vol_len..]
    if path == "" {
        if vol_len > 1 and is_path_separator(original_path[0]) and is_path_separator(original_path[1]) {
            return from_slash(original_path)
        }
        return original_path + "."
    }
    let rooted = is_path_separator(path[0])
    let n = path.length()
    let mutable out = Lazybuf { path: path, vol_and_path: original_path, vol_len: vol_len }
    let mutable r = 0
    let mutable dotdot = 0
    if rooted {
        out.append(SEPARATOR)
        (r, dotdot) = (1, 1)
    }
    while r < n {
        when {
            is_path_separator(path[r]) => {
                r += 1
            }
            path[r] == '.' and (r + 1 == n or is_path_separator(path[r + 1])) => {
                r += 1
            }
            path[r] == '.' and path[r + 1] == '.' and (r + 2 == n or is_path_separator(path[r + 2])) => {
                r += 2
                when {
                    out.w > dotdot => {
                        out.w -= 1
                        while out.w > dotdot and not is_path_separator(out.index(out.w)) {
                            out.w -= 1
                        }
                    }
                    not rooted => {
                        if out.w > 0 {
                            out.append(SEPARATOR)
                        }
                        out.append('.')
                        out.append('.')
                        dotdot = out.w
                    }
                }
            }
            _ => {
                if (rooted and out.w != 1) or (not rooted and out.w != 0) {
                    out.append(SEPARATOR)
                }
                while r < n and not is_path_separator(path[r]) {
                    out.append(path[r])
                    r += 1
                }
            }
        }
    }
    if out.w == 0 {
        out.append('.')
    }
    post_clean(&out)
    return from_slash(out.string())
}

// is_local is filepath.IsLocal.
export function is_local(path: string) -> boolean {
    return is_local_inner(path)
}

function unix_is_local(mutable path: string) -> boolean {
    if is_abs(path) or path == "" {
        return false
    }
    let mutable has_dots = false
    {
        let mutable p = path
        while p != "" {
            let mutable part: string = ""
            (part, p, _) = stringslite::cut(p, "/")
            if part == "." or part == ".." {
                has_dots = true
                break
            }
        }
    }
    if has_dots {
        path = clean(path)
    }
    if path == ".." or stringslite::has_prefix(path, "../") {
        return false
    }
    return true
}

// localize is filepath.Localize.
export function localize(path: string) -> (string, Error) {
    if not fs::valid_path(path) {
        return ("", err_invalid_path)
    }
    return localize_inner(path)
}

// to_slash is filepath.ToSlash.
export function to_slash(path: string) -> string {
    if SEPARATOR == '/' {
        return path
    }
    return replace_string_byte(path, SEPARATOR, '/')
}

// from_slash is filepath.FromSlash.
export function from_slash(path: string) -> string {
    if SEPARATOR == '/' {
        return path
    }
    return replace_string_byte(path, '/', SEPARATOR)
}

function replace_string_byte(s: string, old: byte, new: byte) -> string {
    if stringslite::index_byte(s, old) == -1 {
        return s
    }
    let mutable n = s as [byte]
    for i in 0..<n.length() {
        if n[i] == old {
            n[i] = new
        }
    }
    return n as string
}

// split is filepath.Split.
export function split(path: string) -> (string, string) {
    let vol = volume_name(path)
    let mutable i = path.length() - 1
    while i >= vol.length() and not is_path_separator(path[i]) {
        i -= 1
    }
    return (path[..<i + 1], path[i + 1..])
}

// ext is filepath.Ext.
export function ext(path: string) -> string {
    {
        let mutable i = path.length() - 1
        while i >= 0 and not is_path_separator(path[i]) {
            if path[i] == '.' {
                return path[i..]
            }
            i -= 1
        }
    }
    return ""
}

// base is filepath.Base.
export function base(mutable path: string) -> string {
    if path == "" {
        return "."
    }
    while path.length() > 0 and is_path_separator(path[path.length() - 1]) {
        path = path[0..<path.length() - 1]
    }
    path = path[volume_name(path).length()..]
    let mutable i = path.length() - 1
    while i >= 0 and not is_path_separator(path[i]) {
        i -= 1
    }
    if i >= 0 {
        path = path[i + 1..]
    }
    if path == "" {
        return SEPARATOR as string
    }
    return path
}

// dir is filepath.Dir.
export function dir(path: string) -> string {
    let vol = volume_name(path)
    let mutable i = path.length() - 1
    while i >= vol.length() and not is_path_separator(path[i]) {
        i -= 1
    }
    let dir = clean(path[vol.length()..<i + 1])
    if dir == "." and vol.length() > 2 {
        return vol
    }
    return vol + dir
}

// volume_name is filepath.VolumeName.
export function volume_name(path: string) -> string {
    return from_slash(path[..<volume_name_len_inner(path)])
}

// volume_name_len returns the length of the leading volume name on Windows.
// It returns 0 elsewhere.
export function volume_name_len(path: string) -> integer {
    return volume_name_len_inner(path)
}
