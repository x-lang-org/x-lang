// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/encoding.go
module trace

import errors
import unsafe as _

// maxVarintLenN is the maximum length of a varint-encoded N-bit integer.
const MAX_VARINT_LEN64 = 10

//go:linkname err_overflow runtime/trace.errOverflow
let err_overflow = errors::new("binary: varint overflows a 64-bit integer")

//go:linkname err_eob runtime/trace.errEOB
let err_eob = errors::new("binary: end of buffer")

//go:linkname read_uvarint runtime/trace.readUvarint
// TODO deduplicate this function.
function read_uvarint(b: [byte]) -> (uint64, integer, Error) {
    let mutable x: uint64 = 0
    let mutable s: uint = 0
    let mutable byt: byte = 0
    {
        let mutable i = 0
        while i < MAX_VARINT_LEN64 and i < b.length() {
            byt = b[i]
            if byt < 0x80 {
                if i == MAX_VARINT_LEN64 - 1 and byt > 1 {
                    return (x, i, err_overflow)
                }
                return (x | ((byt as uint64) << s), i + 1, nil)
            }
            x |= ((byt & 0x7f) as uint64) << s
            s += 7
            i += 1
        }
    }
    return (x, b.length(), err_overflow)
}

//go:linkname put_uvarint runtime/trace.putUvarint
// put_uvarint encodes a uint64 into buf and returns the number of bytes written.
// If the buffer is too small, PutUvarint will panic.
// TODO deduplicate this function.
function put_uvarint(mutable buf: [byte], mutable x: uint64) -> integer {
    let mutable i = 0
    while x >= 0x80 {
        buf[i] = (x as byte) | 0x80
        x >>= 7
        i += 1
    }
    buf[i] = x as byte
    return i + 1
}
