// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/subtle/xor_test.x
module subtle_test

import bytes
import crypto.internal.cryptotest
import crypto.rand
import crypto.subtle as .
import fmt
import testing

export function test_xor_bytes(mutable t: &testing::T) {
    {
        let mutable n = 1
        while n <= 1024 {
            if n > 16 and testing::short() {
                n += n >> 3
            }
            {
                let mutable align_p = 0
                while align_p < 8 {
                    {
                        let mutable align_q = 0
                        while align_q < 8 {
                            {
                                let mutable align_d = 0
                                while align_d < 8 {
                                    let mutable p = ([byte])::with_length_and_capacity(align_p + n, align_p + n + 100)[align_p..]
                                    let mutable q = ([byte])::with_length_and_capacity(align_q + n, align_q + n + 100)[align_q..]
                                    if n & 1 != 0 {
                                        p = p[..<n]
                                    } else {
                                        q = q[..<n]
                                    }
                                    rand::read(p)
                                    rand::read(q)
                                    let d = ([byte])::with_length(align_d + n + 100)
                                    rand::read(d)
                                    let mutable want = bytes::clone(d)
                                    for i in 0..<n {
                                        want[align_d + i] = p[i] ^ q[i]
                                    }
                                    {
                                        let nn = xor_bytes(d[align_d..], p, q)
                                        if not bytes::equal(d, want) {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d:\n\tp = %x\n\tq = %x\n\td = %x\n\twant %x\n", n, align_p, align_q, align_d, p, q, d, want)
                                        } else if nn != n {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %d, want %d", n, align_p, align_q, align_d, nn, n)
                                        }
                                    }
                                    let p1 = bytes::clone(p)
                                    {
                                        let nn = xor_bytes(p, p, q)
                                        if not bytes::equal(p, want[align_d..<align_d + n]) {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d:\n\tp = %x\n\tq = %x\n\td = %x\n\twant %x\n", n, align_p, align_q, align_d, p, q, d, want)
                                        } else if nn != n {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %d, want %d", n, align_p, align_q, align_d, nn, n)
                                        }
                                    }
                                    {
                                        let nn = xor_bytes(q, p1, q)
                                        if not bytes::equal(q, want[align_d..<align_d + n]) {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d:\n\tp = %x\n\tq = %x\n\td = %x\n\twant %x\n", n, align_p, align_q, align_d, p, q, d, want)
                                        } else if nn != n {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %d, want %d", n, align_p, align_q, align_d, nn, n)
                                        }
                                    }
                                    {
                                        let nn = xor_bytes(p, p, p)
                                        if not bytes::equal(p, ([byte])::with_length(n)) {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %x, want %x", n, align_p, align_q, align_d, p, ([byte])::with_length(n))
                                        } else if nn != n {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %d, want %d", n, align_p, align_q, align_d, nn, n)
                                        }
                                    }
                                    {
                                        let nn = xor_bytes(p1, q, q)
                                        if not bytes::equal(p1, ([byte])::with_length(n)) {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %x, want %x", n, align_p, align_q, align_d, p1, ([byte])::with_length(n))
                                        } else if nn != n {
                                            t.errorf("n=%d alignP=%d alignQ=%d alignD=%d: got %d, want %d", n, align_p, align_q, align_d, nn, n)
                                        }
                                    }
                                    align_d += 1
                                }
                            }
                            align_q += 1
                        }
                    }
                    align_p += 1
                }
            }
            n += 1
        }
    }
}

export function test_xor_bytes_panic(t: &testing::T) {
    must_panic(t, "subtle.XORBytes: dst too short", function() {
        xor_bytes(nil, ([byte])::with_length(1), ([byte])::with_length(1))
    })
    must_panic(t, "subtle.XORBytes: dst too short", function() {
        xor_bytes(([byte])::with_length(1), ([byte])::with_length(2), ([byte])::with_length(3))
    })
    must_panic(t, "subtle.XORBytes: invalid overlap", function() {
        let x = ([byte])::with_length(3)
        xor_bytes(x, x[1..], ([byte])::with_length(2))
    })
    must_panic(t, "subtle.XORBytes: invalid overlap", function() {
        let x = ([byte])::with_length(3)
        xor_bytes(x, ([byte])::with_length(2), x[1..])
    })
}

export function test_xor_bytes_boundary(t: &testing::T) {
    let safe = ([byte])::with_length(1000)
    let (start, end) = cryptotest::boundary_slices(t, 1000)
    {
        let mutable i = 1
        while i <= 1000 {
            let start = start[..<i]
            let end = end[end.length() - i..]
            xor_bytes(end, safe, safe[..<i])
            xor_bytes(start, safe, safe[..<i])
            xor_bytes(safe, start, safe)
            xor_bytes(safe, end, safe)
            xor_bytes(safe, safe, start)
            xor_bytes(safe, safe, end)
            i += 1
        }
    }
}

export function benchmark_xor_bytes(mutable b: &testing::B) {
    let dst = ([byte])::with_length(1 << 15)
    let data0 = ([byte])::with_length(1 << 15)
    let data1 = ([byte])::with_length(1 << 15)
    let sizes: [int64] = [1 << 3, 1 << 7, 1 << 11, 1 << 13, 1 << 15]
    for size in sizes {
        b.run(fmt::sprintf("%dBytes", size), function(mutable b: &testing::B) {
            let s0 = data0[..<size]
            let s1 = data1[..<size]
            b.set_bytes(size as int64)
            {
                let mutable i = 0
                while i < b.n {
                    xor_bytes(dst, s0, s1)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_xor_bytes_alignment(mutable b: &testing::B) {
    let dst = ([byte])::with_length(8 + (1 << 11))
    let data0 = ([byte])::with_length(8 + (1 << 11))
    let data1 = ([byte])::with_length(8 + (1 << 11))
    let sizes: [int64] = [1 << 3, 1 << 7, 1 << 11]
    for size in sizes {
        {
            let mutable offset_iter_0 = 0 as int64
            while offset_iter_0 < 8 {
                let mutable offset = offset_iter_0
                b.run(fmt::sprintf("%dBytes%dOffset", size, offset), function(mutable b: &testing::B) {
                    let d = dst[offset..<offset + size]
                    let s0 = data0[offset..<offset + size]
                    let s1 = data1[offset..<offset + size]
                    b.set_bytes(size as int64)
                    {
                        let mutable i = 0
                        while i < b.n {
                            xor_bytes(d, s0, s1)
                            i += 1
                        }
                    }
                })
                offset_iter_0 += 1
            }
        }
    }
}

function must_panic(mutable t: &testing::T, expected: string, f: () -> unit) {
    t.helper()
    defer function() {
        t.helper()
        {
            let msg = recover()
            when msg is {
                nil => {
                    t.errorf("expected panic(%q), but did not panic", expected)
                }
                string as msg => {
                    if msg != expected {
                        t.errorf("expected panic(%q), but got panic(%q)", expected, msg)
                    }
                }
                _ => {
                    t.errorf("expected panic(%q), but got panic(%T%v)", expected, msg, msg)
                }
            }
        }
    }()
    f()
}
