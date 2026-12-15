// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/filepathlite/path_windows.x
module filepathlite

import internal.bytealg
import internal.stringslite
import internal.syscall.windows
import syscall

export const SEPARATOR = '\\'

export const LIST_SEPARATOR = ';'

export function is_path_separator(c: uint8) -> boolean {
    return c == '\\' or c == '/'
}

function is_local_inner(mutable path: string) -> boolean {
    if path == "" {
        return false
    }
    if is_path_separator(path[0]) {
        return false
    }
    if stringslite::index_byte(path, ':') >= 0 {
        return false
    }
    let mutable has_dots = false
    {
        let mutable p = path
        while p != "" {
            let mutable part: string = ""
            (part, p, _) = cut_path(p)
            if part == "." or part == ".." {
                has_dots = true
            }
            if is_reserved_name(part) {
                return false
            }
        }
    }
    if has_dots {
        path = clean(path)
    }
    if path == ".." or stringslite::has_prefix(path, "..\\") {
        return false
    }
    return true
}

function localize_inner(mutable path: string) -> (string, Error) {
    {
        let mutable i = 0
        while i < path.length() {
            when path[i] is {
                ':' | '\\' | 0 => {
                    return ("", err_invalid_path)
                }
            }
            i += 1
        }
    }
    let mutable contains_slash = false
    {
        let mutable p = path
        while p != "" {
            let mutable element: string = ""
            let i = bytealg::index_byte_string(p, '/')
            if i < 0 {
                element = p
                p = ""
            } else {
                contains_slash = true
                element = p[..<i]
                p = p[i + 1..]
            }
            if is_reserved_name(element) {
                return ("", err_invalid_path)
            }
        }
    }
    if contains_slash {
        let mutable buf = path as [byte]
        for (i, b) in buf {
            if b == '/' {
                buf[i] = '\\'
            }
        }
        path = buf as string
    }
    return (path, nil)
}

// is_reserved_name reports if name is a Windows reserved device name.
// It does not detect names with an extension, which are also reserved on some Windows versions.
// For details, search for PRN in
// https://docs.microsoft.com/en-us/windows/desktop/fileio/naming-a-file.
function is_reserved_name(name: string) -> boolean {
    let mutable base = name
    {
        let mutable i = 0
        while i < base.length() {
            when base[i] is {
                ':' | '.' => {
                    base = base[..<i]
                }
            }
            i += 1
        }
    }
    while base.length() > 0 and base[base.length() - 1] == ' ' {
        base = base[..<base.length() - 1]
    }
    if not is_reserved_base_name(base) {
        return false
    }
    if base.length() == name.length() {
        return true
    }
    let (p, err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        return false
    }
    return windows::rtl_is_dos_device_name_u(p) > 0
}

function is_reserved_base_name(name: string) -> boolean {
    if name.length() == 3 {
        when (([byte]) { to_upper(name[0]), to_upper(name[1]), to_upper(name[2]) }) as string is {
            "CON" | "PRN" | "AUX" | "NUL" => {
                return true
            }
        }
    }
    if name.length() >= 4 {
        when (([byte]) { to_upper(name[0]), to_upper(name[1]), to_upper(name[2]) }) as string is {
            "COM" | "LPT" => {
                if name.length() == 4 and '1' <= name[3] and name[3] <= '9' {
                    return true
                }
                when name[3..] is {
                    "\u00b2" | "\u00b3" | "\u00b9" => {
                        return true
                    }
                }
                return false
            }
        }
    }
    if name.length() == 6 and name[5] == '$' and equal_fold(name, "CONIN$") {
        return true
    }
    if name.length() == 7 and name[6] == '$' and equal_fold(name, "CONOUT$") {
        return true
    }
    return false
}

function equal_fold(a: string, b: string) -> boolean {
    if a.length() != b.length() {
        return false
    }
    {
        let mutable i = 0
        while i < a.length() {
            if to_upper(a[i]) != to_upper(b[i]) {
                return false
            }
            i += 1
        }
    }
    return true
}

function to_upper(c: byte) -> byte {
    if 'a' <= c and c <= 'z' {
        return c - ('a' - 'A')
    }
    return c
}

// is_abs reports whether the path is absolute.
export function is_abs(mutable path: string) -> boolean {
    let l = volume_name_len_inner(path)
    if l == 0 {
        return false
    }
    if is_path_separator(path[0]) and is_path_separator(path[1]) {
        return true
    }
    path = path[l..]
    if path == "" {
        return false
    }
    return is_path_separator(path[0])
}

// volume_name_len_inner returns length of the leading volume name on Windows.
// It returns 0 elsewhere.
// See:
// https://learn.microsoft.com/en-us/dotnet/standard/io/file-path-formats
// https://googleprojectzero.blogspot.com/2016/02/the-definitive-guide-on-win32-to-nt.html
function volume_name_len_inner(path: string) -> integer {
    when {
        path.length() >= 2 and path[1] == ':' => {
            return 2
        }
        path.length() == 0 or not is_path_separator(path[0]) => {
            return 0
        }
        path_has_prefix_fold(path, "\\\\.") or path_has_prefix_fold(path, "\\\\?") or path_has_prefix_fold(path, "\\??") => {
            when {
                path.length() == 3 => {
                    return 3
                }
                path_has_prefix_fold(path[4..], "UNC") => {
                    return valid_volume_name_len(path, unc_len(path, "\\\\.\\UNC\\".length()))
                }
            }
            let (_, rest, ok) = cut_path(path[4..])
            if not ok {
                return valid_volume_name_len(path, path.length())
            }
            return valid_volume_name_len(path, path.length() - rest.length() - 1)
        }
        path.length() >= 2 and is_path_separator(path[1]) => {
            return valid_volume_name_len(path, unc_len(path, 2))
        }
    }
    return 0
}

// valid_volume_name_len returns n if path[:n] is a valid Windows volume name.
// If the volume name contains a ".." path component, it returns 0.
function valid_volume_name_len(path: string, n: integer) -> integer {
    {
        let mutable p = path[..<n]
        while p != "" {
            let mutable part: string = ""
            (part, p, _) = cut_path(p)
            if part == ".." {
                return 0
            }
        }
    }
    return n
}

// path_has_prefix_fold tests whether the path s begins with prefix,
// ignoring case and treating all path separators as equivalent.
// If s is longer than prefix, then s[prefix.length()] must be a path separator.
function path_has_prefix_fold(s: string, prefix: string) -> boolean {
    if s.length() < prefix.length() {
        return false
    }
    {
        let mutable i = 0
        while i < prefix.length() {
            if is_path_separator(prefix[i]) {
                if not is_path_separator(s[i]) {
                    return false
                }
            } else if to_upper(prefix[i]) != to_upper(s[i]) {
                return false
            }
            i += 1
        }
    }
    if s.length() > prefix.length() and not is_path_separator(s[prefix.length()]) {
        return false
    }
    return true
}

// unc_len returns the length of the volume prefix of a UNC path.
// prefixLen is the prefix prior to the start of the UNC host;
// for example, for "//host/share", the prefixLen is len("//")==2.
function unc_len(path: string, prefix_len: integer) -> integer {
    let mutable count = 0
    {
        let mutable i = prefix_len
        while i < path.length() {
            if is_path_separator(path[i]) {
                count += 1
                if count == 2 {
                    return i
                }
            }
            i += 1
        }
    }
    return path.length()
}

// cut_path slices path around the first path separator.
function cut_path(path: string) -> (string, string, boolean) {
    for (i, _) in path {
        if is_path_separator(path[i]) {
            return (path[..<i], path[i + 1..], true)
        }
    }
    return (path, "", false)
}

// post_clean adjusts the results of Clean to avoid turning a relative path
// into an absolute or rooted one.
function post_clean(mutable out: &Lazybuf) {
    if out.vol_len != 0 or out.buf == nil {
        return
    }
    for c in out.buf {
        if is_path_separator(c) {
            break
        }
        if c == ':' {
            out.prepend('.', SEPARATOR)
            return
        }
    }
    if out.buf.length() >= 3 and is_path_separator(out.buf[0]) and out.buf[1] == '?' and out.buf[2] == '?' {
        out.prepend(SEPARATOR, '.')
    }
}
