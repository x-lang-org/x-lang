// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Semi-exhaustive test for the copy predeclared function.

// X 0.0.1 — test/copy.x
module main

import fmt
import os

export const N = 40

let input8 = ([uint8])::with_length(N)

let output8 = ([uint8])::with_length(N)

let input16 = ([uint16])::with_length(N)

let output16 = ([uint16])::with_length(N)

let input32 = ([uint32])::with_length(N)

let output32 = ([uint32])::with_length(N)

let input64 = ([uint64])::with_length(N)

let output64 = ([uint64])::with_length(N)

let mutable input_s: string

let output_s = ([uint8])::with_length(N)

type My8 = [uint8]

type My16 = [uint16]

type My32 = [uint32]

type My32b = [uint32]

type My64 = [uint64]

type MyS = string

function u8(mutable i: integer) -> uint8 {
    i = 'a' + i % 26
    return i as uint8
}

function u16(ii: integer) -> uint16 {
    let mutable i = ii as uint16
    i = 'a' + i % 26
    i |= i << 8
    return i
}

function u32(ii: integer) -> uint32 {
    let mutable i = ii as uint32
    i = 'a' + i % 26
    i |= i << 8
    i |= i << 16
    return i
}

function u64(ii: integer) -> uint64 {
    let mutable i = ii as uint64
    i = 'a' + i % 26
    i |= i << 8
    i |= i << 16
    i |= i << 32
    return i
}

function reset() {
    (input8, output8) = (output8, input8)
    (input16, output16) = (output16, input16)
    (input32, output32) = (output32, input32)
    (input64, output64) = (output64, input64)
    let mutable in = 0
    let mutable out = 13
    for i in 0..<input8.length() {
        input8[i] = u8(in)
        output8[i] = u8(out)
        output_s[i] = u8(out)
        input16[i] = u16(in)
        output16[i] = u16(out)
        input32[i] = u32(in)
        output32[i] = u32(out)
        input64[i] = u64(in)
        output64[i] = u64(out)
        in += 1
        out += 1
    }
    input_s = input8 as string
}

function clamp(n: integer) -> integer {
    if n > N {
        return N
    }
    return n
}

function ncopied(length: integer, in: integer, out: integer) -> integer {
    let mutable n = length
    if in + n > N {
        n = N - in
    }
    if out + n > N {
        n = N - out
    }
    return n
}

function do_all_slices(length: integer, in: integer, out: integer) {
    reset()
    let mutable n = (output8[out..<clamp(out + length)] as My8).copy_from(input8[in..<clamp(in + length)])
    verify8(length, in, out, n)
    n = (output_s[out..<clamp(out + length)] as My8).copy_from(input_s[in..<clamp(in + length)] as MyS)
    verify_s(length, in, out, n)
    n = (output16[out..<clamp(out + length)] as My16).copy_from(input16[in..<clamp(in + length)])
    verify16(length, in, out, n)
    n = (output32[out..<clamp(out + length)] as My32).copy_from(input32[in..<clamp(in + length)] as My32b)
    verify32(length, in, out, n)
    n = (output64[out..<clamp(out + length)] as My64).copy_from(input64[in..<clamp(in + length)])
    verify64(length, in, out, n)
}

function bad8(state: string, i: integer, length: integer, in: integer, out: integer) {
    fmt::printf("%s bad(%d %d %d): %c not %c:\n\t%s\n\t%s\n", state, length, in, out, output8[i], (i + 13) as uint8, input8, output8)
    os::exit(1)
}

function verify8(length: integer, in: integer, out: integer, m: integer) {
    let n = ncopied(length, in, out)
    if m != n {
        fmt::printf("count bad(%d %d %d): %d not %d\n", length, in, out, m, n)
        os::exit(1)
        return
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < out {
            if output8[i] != u8(i + 13) {
                bad8("before8", i, length, in, out)
                return
            }
            i += 1
        }
    }
    while i < out + n {
        if output8[i] != u8(i + in - out) {
            bad8("copied8", i, length, in, out)
            return
        }
        i += 1
    }
    while i < output8.length() {
        if output8[i] != u8(i + 13) {
            bad8("after8", i, length, in, out)
            return
        }
        i += 1
    }
}

function bad_s(state: string, i: integer, length: integer, in: integer, out: integer) {
    fmt::printf("%s bad(%d %d %d): %c not %c:\n\t%s\n\t%s\n", state, length, in, out, output_s[i], (i + 13) as uint8, input_s, output_s)
    os::exit(1)
}

function verify_s(length: integer, in: integer, out: integer, m: integer) {
    let n = ncopied(length, in, out)
    if m != n {
        fmt::printf("count bad(%d %d %d): %d not %d\n", length, in, out, m, n)
        os::exit(1)
        return
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < out {
            if output_s[i] != u8(i + 13) {
                bad_s("beforeS", i, length, in, out)
                return
            }
            i += 1
        }
    }
    while i < out + n {
        if output_s[i] != u8(i + in - out) {
            bad_s("copiedS", i, length, in, out)
            return
        }
        i += 1
    }
    while i < output_s.length() {
        if output_s[i] != u8(i + 13) {
            bad_s("afterS", i, length, in, out)
            return
        }
        i += 1
    }
}

function bad16(state: string, i: integer, length: integer, in: integer, out: integer) {
    fmt::printf("%s bad(%d %d %d): %x not %x:\n\t%v\n\t%v\n", state, length, in, out, output16[i], (i + 13) as uint16, input16, output16)
    os::exit(1)
}

function verify16(length: integer, in: integer, out: integer, m: integer) {
    let n = ncopied(length, in, out)
    if m != n {
        fmt::printf("count bad(%d %d %d): %d not %d\n", length, in, out, m, n)
        os::exit(1)
        return
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < out {
            if output16[i] != u16(i + 13) {
                bad16("before16", i, length, in, out)
                return
            }
            i += 1
        }
    }
    while i < out + n {
        if output16[i] != u16(i + in - out) {
            bad16("copied16", i, length, in, out)
            return
        }
        i += 1
    }
    while i < output16.length() {
        if output16[i] != u16(i + 13) {
            bad16("after16", i, length, in, out)
            return
        }
        i += 1
    }
}

function bad32(state: string, i: integer, length: integer, in: integer, out: integer) {
    fmt::printf("%s bad(%d %d %d): %x not %x:\n\t%v\n\t%v\n", state, length, in, out, output32[i], (i + 13) as uint32, input32, output32)
    os::exit(1)
}

function verify32(length: integer, in: integer, out: integer, m: integer) {
    let n = ncopied(length, in, out)
    if m != n {
        fmt::printf("count bad(%d %d %d): %d not %d\n", length, in, out, m, n)
        os::exit(1)
        return
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < out {
            if output32[i] != u32(i + 13) {
                bad32("before32", i, length, in, out)
                return
            }
            i += 1
        }
    }
    while i < out + n {
        if output32[i] != u32(i + in - out) {
            bad32("copied32", i, length, in, out)
            return
        }
        i += 1
    }
    while i < output32.length() {
        if output32[i] != u32(i + 13) {
            bad32("after32", i, length, in, out)
            return
        }
        i += 1
    }
}

function bad64(state: string, i: integer, length: integer, in: integer, out: integer) {
    fmt::printf("%s bad(%d %d %d): %x not %x:\n\t%v\n\t%v\n", state, length, in, out, output64[i], (i + 13) as uint64, input64, output64)
    os::exit(1)
}

function verify64(length: integer, in: integer, out: integer, m: integer) {
    let n = ncopied(length, in, out)
    if m != n {
        fmt::printf("count bad(%d %d %d): %d not %d\n", length, in, out, m, n)
        os::exit(1)
        return
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < out {
            if output64[i] != u64(i + 13) {
                bad64("before64", i, length, in, out)
                return
            }
            i += 1
        }
    }
    while i < out + n {
        if output64[i] != u64(i + in - out) {
            bad64("copied64", i, length, in, out)
            return
        }
        i += 1
    }
    while i < output64.length() {
        if output64[i] != u64(i + 13) {
            bad64("after64", i, length, in, out)
            return
        }
        i += 1
    }
}

function slice() {
    {
        let mutable length = 0
        while length < N {
            {
                let mutable in = 0
                while in <= 32 {
                    {
                        let mutable out = 0
                        while out <= 32 {
                            do_all_slices(length, in, out)
                            out += 1
                        }
                    }
                    in += 1
                }
            }
            length += 1
        }
    }
}

// Array test. Can be much simpler. It's only checking for correct handling of [0:].
function array() {
    let array: [uint8; N] = ([byte; 40])::zero()
    reset()
    array[0..].copy_from(input8)
    {
        let mutable i = 0
        while i < N {
            output8[i] = 0
            i += 1
        }
    }
    output8.copy_from(array[0..])
    verify8(N, 0, 0, N)
}

function main() {
    slice()
    array()
}
