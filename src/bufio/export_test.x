// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bufio/export_test.go
module bufio

import unicode.utf8

export let is_space = is_space_inner

export const DEFAULT_BUF_SIZE = DEFAULT_BUF_SIZE_inner

export function (mutable s: &Scanner).max_token_size(n: integer) {
    if n < utf8::UTF_MAX or n > 1e9 {
        panic("bad max token size")
    }
    if n < s.buf.length() {
        s.buf = ([byte])::with_length(n)
    }
    s.max_token_size_field = n
}

// Scanner.err_or_eof is like Err, but returns EOF. Used to test a corner case.
export function (s: &Scanner).err_or_eof() -> Error {
    return s.err_field
}
