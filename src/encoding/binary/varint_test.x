// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/binary/varint_test.go
module binary

import bytes
import io
import math
import testing

function test_constant(mutable t: &testing::T, w: uint, max: integer) {
    let buf = ([byte])::with_length(MAX_VARINT_LEN64)
    let n = put_uvarint(buf, (1 << w) - 1)
    if n != max {
        t.common.errorf("MaxVarintLen%d = %d; want %d", w, max, n)
    }
}

export function test_constants(t: &testing::T) {
    test_constant(t, 16, MAX_VARINT_LEN16)
    test_constant(t, 32, MAX_VARINT_LEN32)
    test_constant(t, 64, MAX_VARINT_LEN64)
}

function test_varint_inner(mutable t: &testing::T, x: int64) {
    let buf = ([byte])::with_length(MAX_VARINT_LEN64)
    let n = put_varint(buf, x)
    let (mutable y, m) = varint(buf[0..<n])
    if x != y {
        t.common.errorf("Varint(%d): got %d", x, y)
    }
    if n != m {
        t.common.errorf("Varint(%d): got n = %d; want %d", x, m, n)
    }
    let mutable buf2 = "prefix" as [byte]
    buf2 = append_varint(buf2, x)
    if buf2 as string != "prefix" + (buf[..<n] as string) {
        t.common.errorf("AppendVarint(%d): got %q, want %q", x, buf2, "prefix" + (buf[..<n] as string))
    }
    let mutable err: Error = nil
    (y, err) = read_varint(bytes::new_reader(buf))
    if err != nil {
        t.common.errorf("ReadVarint(%d): %s", x, err)
    }
    if x != y {
        t.common.errorf("ReadVarint(%d): got %d", x, y)
    }
}

function test_uvarint_inner(mutable t: &testing::T, x: uint64) {
    let buf = ([byte])::with_length(MAX_VARINT_LEN64)
    let n = put_uvarint(buf, x)
    let (mutable y, m) = uvarint(buf[0..<n])
    if x != y {
        t.common.errorf("Uvarint(%d): got %d", x, y)
    }
    if n != m {
        t.common.errorf("Uvarint(%d): got n = %d; want %d", x, m, n)
    }
    let mutable buf2 = "prefix" as [byte]
    buf2 = append_uvarint(buf2, x)
    if buf2 as string != "prefix" + (buf[..<n] as string) {
        t.common.errorf("AppendUvarint(%d): got %q, want %q", x, buf2, "prefix" + (buf[..<n] as string))
    }
    let mutable err: Error = nil
    (y, err) = read_uvarint(bytes::new_reader(buf))
    if err != nil {
        t.common.errorf("ReadUvarint(%d): %s", x, err)
    }
    if x != y {
        t.common.errorf("ReadUvarint(%d): got %d", x, y)
    }
}

let tests: [int64] = [
    -1 << 63, (-1 << 63) + 1, -1, 0, 1, 2, 10, 20, 63, 64, 65, 127, 128, 129, 255, 256, 257,
    (1 << 63) - 1
]

export function test_varint(t: &testing::T) {
    for x in tests {
        test_varint_inner(t, x)
        test_varint_inner(t, -x)
    }
    {
        let mutable x = 0x7 as int64
        while x != 0 {
            test_varint_inner(t, x)
            test_varint_inner(t, -x)
            x <<= 1
        }
    }
}

export function test_uvarint(t: &testing::T) {
    for x in tests {
        test_uvarint_inner(t, x as uint64)
    }
    {
        let mutable x = 0x7 as uint64
        while x != 0 {
            test_uvarint_inner(t, x)
            x <<= 1
        }
    }
}

export function test_buffer_too_small(mutable t: &testing::T) {
    let buf: [byte] = [0x80, 0x80, 0x80, 0x80]
    {
        let mutable i = 0
        while i <= buf.length() {
            let buf = buf[0..<i]
            let (mutable x, n) = uvarint(buf)
            if x != 0 or n != 0 {
                t.common.errorf("Uvarint(%v): got x = %d, n = %d", buf, x, n)
            }
            let mutable err: Error = nil
            (x, err) = read_uvarint(bytes::new_reader(buf))
            let mutable want_err = io::eof
            if i > 0 {
                want_err = io::err_unexpected_eof
            }
            if x != 0 or err != want_err {
                t.common.errorf("ReadUvarint(%v): got x = %d, err = %s", buf, x, err)
            }
            i += 1
        }
    }
}

// Ensure that we catch overflows of bytes going past MaxVarintLen64.
// See issue https://golang.org/issues/41185
export function test_buffer_too_big_with_overflow(mutable t: &testing::T) {
    let tests: [struct { in: [byte], name: string, want_n: integer, want_value: uint64 }] = [struct { in: [byte], name: string, want_n: integer, want_value: uint64 } {
        name: "invalid: 1000 bytes",
        in: function() -> [byte] {
            let mutable b = ([byte])::with_length(1000)
            for i in 0..<b.length() {
                b[i] = 0xff
            }
            b[999] = 0
            return b
        }(),
        want_n: -11,
        want_value: 0,
    }, struct { in: [byte], name: string, want_n: integer, want_value: uint64 } {
        name: "valid: math.MaxUint64-40",
        in: [0xd7, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01],
        want_value: math::MAX_UINT64 - 40,
        want_n: 10,
    }, struct { in: [byte], name: string, want_n: integer, want_value: uint64 } {
        name: "invalid: with more than MaxVarintLen64 bytes",
        in: [0xd7, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01],
        want_n: -11,
        want_value: 0,
    }, struct { in: [byte], name: string, want_n: integer, want_value: uint64 } {
        name: "invalid: 10th byte",
        in: [0xd7, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x7f],
        want_n: -10,
        want_value: 0,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (value, n) = uvarint(tt.in)
            {
                let g = n
                let w = tt.want_n
                if g != w {
                    t.common.errorf("bytes returned=%d, want=%d", g, w)
                }
            }
            {
                let g = value
                let w = tt.want_value
                if g != w {
                    t.common.errorf("value=%d, want=%d", g, w)
                }
            }
        })
    }
}

function test_overflow_inner(mutable t: &testing::T, buf: [byte], x0: uint64, n0: integer, err0: Error) {
    let (mutable x, n) = uvarint(buf)
    if x != 0 or n != n0 {
        t.common.errorf("Uvarint(% X): got x = %d, n = %d; want 0, %d", buf, x, n, n0)
    }
    let mutable r = bytes::new_reader(buf)
    let len = r.len()
    let mutable err: Error = nil
    (x, err) = read_uvarint(r)
    if x != x0 or err != err0 {
        t.common.errorf("ReadUvarint(%v): got x = %d, err = %s; want %d, %s", buf, x, err, x0, err0)
    }
    {
        let read = len - r.len()
        if read > MAX_VARINT_LEN64 {
            t.common.errorf("ReadUvarint(%v): read more than MaxVarintLen64 bytes, got %d", buf, read)
        }
    }
}

export function test_overflow(t: &testing::T) {
    test_overflow_inner(t, [0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x2], 0, -10, err_overflow)
    test_overflow_inner(t, [0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x1, 0, 0], 0, -11, err_overflow)
    test_overflow_inner(t, [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF], (1 << 64) - 1, -11, err_overflow)
}

export function test_non_canonical_zero(mutable t: &testing::T) {
    let buf: [byte] = [0x80, 0x80, 0x80, 0]
    let (x, n) = uvarint(buf)
    if x != 0 or n != 4 {
        t.common.errorf("Uvarint(%v): got x = %d, n = %d; want 0, 4", buf, x, n)
    }
}

export function benchmark_put_uvarint32(mutable b: &testing::B) {
    let buf = ([byte])::with_length(MAX_VARINT_LEN32)
    b.set_bytes(4)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0 as uint
                while j < MAX_VARINT_LEN32 {
                    put_uvarint(buf, 1 << (j * 7))
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_put_uvarint64(mutable b: &testing::B) {
    let buf = ([byte])::with_length(MAX_VARINT_LEN64)
    b.set_bytes(8)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0 as uint
                while j < MAX_VARINT_LEN64 {
                    put_uvarint(buf, 1 << (j * 7))
                    j += 1
                }
            }
            i += 1
        }
    }
}
