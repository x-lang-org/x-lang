// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/uleb128/uleb128.go
module uleb128

export function append_uleb128(mutable b: [byte], mutable v: uint) -> [byte] {
    loop {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        if v != 0 {
            c |= 0x80
        }
        b = b.appending(c)
        if c & 0x80 == 0 {
            break
        }
    }
    return b
}
