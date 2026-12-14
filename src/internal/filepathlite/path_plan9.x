// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/filepathlite/path_plan9.go
module filepathlite

import internal.bytealg
import internal.stringslite

export const SEPARATOR = '/'

export const LIST_SEPARATOR = '\000'

export function is_path_separator(c: uint8) -> boolean {
    return SEPARATOR == c
}

function is_local_inner(path: string) -> boolean {
    return unix_is_local(path)
}

function localize_inner(path: string) -> (string, Error) {
    if path[0] == '#' or bytealg::index_byte_string(path, 0) >= 0 {
        return ("", err_invalid_path)
    }
    return (path, nil)
}

// is_abs reports whether the path is absolute.
export function is_abs(path: string) -> boolean {
    return stringslite::has_prefix(path, "/") or stringslite::has_prefix(path, "#")
}

// volume_name_len_inner returns length of the leading volume name on Windows.
// It returns 0 elsewhere.
function volume_name_len_inner(path: string) -> integer {
    return 0
}
