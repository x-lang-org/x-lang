// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/path/filepath/path_windows.x
module filepath

import os
import strings
import syscall

// has_prefix exists for historical compatibility and should not be used.
// Deprecated: HasPrefix does not respect path boundaries and
// does not ignore case when required.
export function has_prefix(p: string, prefix: string) -> boolean {
    if strings::has_prefix(p, prefix) {
        return true
    }
    return strings::has_prefix(strings::to_lower(p), strings::to_lower(prefix))
}

function split_list_inner(path: string) -> [string] {
    if path == "" {
        return ([string])::with_length(0)
    }
    let mutable list = ([string])::with_length(0)
    let mutable start = 0
    let mutable quo = false
    {
        let mutable i = 0
        while i < path.length() {
            {
                let c = path[i]
                when {
                    c == '"' => {
                        quo = not quo
                    }
                    c == LIST_SEPARATOR and not quo => {
                        list = list.appending(path[start..<i])
                        start = i + 1
                    }
                }
            }
            i += 1
        }
    }
    list = list.appending(path[start..])
    for (i, s) in list {
        list[i] = strings::replace_all(s, "\"", "")
    }
    return list
}

function abs_inner(mutable path: string) -> (string, Error) {
    if path == "" {
        path = "."
    }
    let (full_path, err) = syscall::full_path(path)
    if err != nil {
        return ("", err)
    }
    return (clean(full_path), nil)
}

function join_inner(elem: [string]) -> string {
    let mutable b = strings::Builder {}
    let mutable last_char: byte = 0
    for e in elem {
        when {
            b.len() == 0 => {
            }
            os::is_path_separator(last_char) => {
                while e.length() > 0 and os::is_path_separator(e[0]) {
                    e = e[1..]
                }
                if b.len() == 1 and strings::has_prefix(e, "??") and (e.length() == "??".length() or os::is_path_separator(e[2])) {
                    b.write_string(".\\")
                }
            }
            last_char == ':' => {
            }
            _ => {
                b.write_byte('\\')
                last_char = '\\'
            }
        }
        if e.length() > 0 {
            b.write_string(e)
            last_char = e[e.length() - 1]
        }
    }
    if b.len() == 0 {
        return ""
    }
    return clean(b.string())
}

function same_word(a: string, b: string) -> boolean {
    return strings::equal_fold(a, b)
}
