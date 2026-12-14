// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/path_plan9.go
module os

import unsafe as _

export const PATH_SEPARATOR = '/'

export const PATH_LIST_SEPARATOR = '\000'

//go:linkname is_path_separator os.IsPathSeparator
// is_path_separator reports whether c is a directory separator character.
export function is_path_separator(c: uint8) -> boolean {
    return PATH_SEPARATOR == c
}
