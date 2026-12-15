// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/os/path_windows.x
module os

import internal.filepathlite
import internal.syscall.windows
import syscall
import unsafe as _

export const PATH_SEPARATOR = '\\'

export const PATH_LIST_SEPARATOR = ';'

//x:linkname is_path_separator os.IsPathSeparator
// is_path_separator reports whether c is a directory separator character.
export function is_path_separator(c: uint8) -> boolean {
    return c == '\\' or c == '/'
}

//x:linkname split_path_inner os.splitPath
// split_path_inner returns the base name and parent directory.
function split_path_inner(mutable path: string) -> (string, string) {
    if path == "" {
        return (".", ".")
    }
    let mutable prefixlen = filepathlite::volume_name_len(path)
    if path.length() > prefixlen and is_path_separator(path[prefixlen]) {
        if prefixlen == 0 {
            prefixlen = 1
        } else if path[prefixlen - 1] == ':' {
            prefixlen += 1
        }
    }
    let mutable i = path.length() - 1
    while i >= prefixlen and is_path_separator(path[i]) {
        i -= 1
    }
    path = path[..<i + 1]
    while i >= prefixlen and not is_path_separator(path[i]) {
        i -= 1
    }
    let mutable basename = path[i + 1..]
    if basename == "" {
        basename = "."
    }
    while i >= prefixlen and is_path_separator(path[i]) {
        i -= 1
    }
    let mutable dirname = path[..<i + 1]
    if dirname == "" {
        dirname = "."
    }
    return (dirname, basename)
}

function dirname(path: string) -> string {
    let vol = filepathlite::volume_name(path)
    let mutable i = path.length() - 1
    while i >= vol.length() and not is_path_separator(path[i]) {
        i -= 1
    }
    let mutable dir = path[vol.length()..<i + 1]
    let last = dir.length() - 1
    if last > 0 and is_path_separator(dir[last]) {
        dir = dir[..<last]
    }
    if dir == "" {
        dir = "."
    }
    return vol + dir
}

//x:linkname fix_long_path os.fixLongPath
// fix_long_path returns the extended-length (\\?\-prefixed) form of
// path when needed, in order to avoid the default 260 character file
// path limit imposed by Windows. If the path is short enough or already
// has the extended-length prefix, fixLongPath returns path unmodified.
// If the path is relative and joining it with the current working
// directory results in a path that is too long, fixLongPath returns
// the absolute path with the extended-length prefix.
// See https://learn.microsoft.com/en-us/windows/win32/fileio/naming-a-file#maximum-path-length-limitation
function fix_long_path(path: string) -> string {
    if windows::can_use_long_paths {
        return path
    }
    return add_extended_prefix_inner(path)
}

//x:linkname add_extended_prefix_inner os.addExtendedPrefix
// add_extended_prefix_inner adds the extended path prefix (\\?\) to path.
function add_extended_prefix_inner(path: string) -> string {
    if path.length() >= 4 {
        if path[..<4] == "\\??\\" {
            return path
        }
        if is_path_separator(path[0]) and is_path_separator(path[1]) and path[2] == '?' and is_path_separator(path[3]) {
            return path
        }
    }
    let mutable path_length = path.length()
    if not filepathlite::is_abs(path) {
        getwd_cache.mutex.lock()
        if getwd_cache.dir == "" {
            (getwd_cache.dir, _) = syscall::getwd()
        }
        path_length += getwd_cache.dir.length() + 1
        getwd_cache.mutex.unlock()
    }
    if path_length < 248 {
        return path
    }
    let mutable is_unc: boolean = false
    let mutable is_device: boolean = false
    if path.length() >= 2 and is_path_separator(path[0]) and is_path_separator(path[1]) {
        if path.length() >= 4 and path[2] == '.' and is_path_separator(path[3]) {
            is_device = true
        } else {
            is_unc = true
        }
    }
    let mutable prefix: [uint16] = nil
    if is_unc {
        prefix = ['\\', '\\', '?', '\\', 'U', 'N', 'C', '\\']
    } else if is_device {
    } else {
        prefix = ['\\', '\\', '?', '\\']
    }
    let (mutable p, mutable err) = syscall::utf16_from_string(path)
    if err != nil {
        return path
    }
    let mutable n = (path_length as uint32) + 1
    let mutable buf: [uint16] = nil
    loop {
        buf = ([uint16])::with_length(n + (prefix.length() as uint32))
        (n, err) = syscall::get_full_path_name(&p[0], n, &buf[prefix.length()], nil)
        if err != nil {
            return path
        }
        if n <= (buf.length() - prefix.length()) as uint32 {
            buf = buf[..<n + (prefix.length() as uint32)]
            break
        }
    }
    if is_unc {
        buf = buf[2..]
    }
    buf.copy_from(prefix)
    return syscall::utf16_to_string(buf)
}
