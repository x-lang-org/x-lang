// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/path_plan9.x
module os

import unsafe as _

export const PATH_SEPARATOR = '/'

export const PATH_LIST_SEPARATOR = '\000'

//x:linkname is_path_separator os.IsPathSeparator
// is_path_separator reports whether c is a directory separator character.
export function is_path_separator(c: uint8) -> boolean {
    return PATH_SEPARATOR == c
}
