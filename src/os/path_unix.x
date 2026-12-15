// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || wasip1

// X 0.0.1 — src/os/path_unix.x
module os

import unsafe as _

export const PATH_SEPARATOR = '/'

export const PATH_LIST_SEPARATOR = ':'

//x:linkname is_path_separator os.IsPathSeparator
// is_path_separator reports whether c is a directory separator character.
export function is_path_separator(c: uint8) -> boolean {
    return PATH_SEPARATOR == c
}

//x:linkname split_path_inner os.splitPath
// split_path_inner returns the base name and parent directory.
function split_path_inner(mutable path: string) -> (string, string) {
    let mutable dirname = "."
    while path.length() > 1 and path[0] == '/' and path[1] == '/' {
        path = path[1..]
    }
    let mutable i = path.length() - 1
    while i > 0 and path[i] == '/' {
        path = path[..<i]
        i -= 1
    }
    let mutable basename = path
    {
        i -= 1
        while i >= 0 {
            if path[i] == '/' {
                if i == 0 {
                    dirname = path[..<1]
                } else {
                    dirname = path[..<i]
                }
                basename = path[i + 1..]
                break
            }
            i -= 1
        }
    }
    return (dirname, basename)
}
