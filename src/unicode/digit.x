// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/unicode/digit.x
module unicode

// is_digit reports whether the character is a decimal digit.
export function is_digit(r: character) -> boolean {
    if r <= MAX_LATIN1 {
        return '0' <= r and r <= '9'
    }
    return is_excluding_latin(digit, r)
}
