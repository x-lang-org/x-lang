// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || wasip1

// X 0.0.2 — src/path/filepath/path_unix.x
module filepath

import strings

// has_prefix exists for historical compatibility and should not be used.
// Deprecated: HasPrefix does not respect path boundaries and
// does not ignore case when required.
export function has_prefix(p: string, prefix: string) -> boolean {
    return strings::has_prefix(p, prefix)
}

function split_list_inner(path: string) -> [string] {
    if path == "" {
        return ([string])::with_length(0)
    }
    return strings::split(path, LIST_SEPARATOR as string)
}

function abs_inner(path: string) -> (string, Error) {
    return unix_abs(path)
}

function join_inner(elem: [string]) -> string {
    for (i, e) in elem {
        if e != "" {
            return clean(strings::join(elem[i..], SEPARATOR as string))
        }
    }
    return ""
}

function same_word(a: string, b: string) -> boolean {
    return a == b
}
