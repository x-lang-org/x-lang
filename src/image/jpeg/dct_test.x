// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/jpeg/dct_test.go
module jpeg

import fmt
import math
import math.big
import math.rand
import strings
import testing

function benchmark_dct(mutable b: &testing::B, f: (&Block) -> unit) {
    let mutable blk: Block = Block::zero()
    while b.loop() {
        for blk in test_blocks {
            f(&blk)
        }
    }
}

export function benchmark_fdct(b: &testing::B) {
    benchmark_dct(b, fdct)
}

export function benchmark_idct(b: &testing::B) {
    benchmark_dct(b, idct)
}

const TEST_SLOW_VS_BIG = true

export function test_dct(t: &testing::T) {
    let mutable blocks = ([Block])::with_length(test_blocks.length())
    blocks.copy_from(test_blocks[..])
    blocks = blocks.appending(Block::zero())
    for i in 0..<BLOCK_SIZE {
        let mutable b: Block = Block::zero()
        b[i] = 255
        blocks = blocks.appending(b)
    }
    let mutable ones: Block = Block::zero()
    for i in 0..<ones.length() {
        ones[i] = 255
    }
    blocks = blocks.appending(ones)
    for i in 0..<BLOCK_SIZE {
        ones[i] = 0
        blocks = blocks.appending(ones)
        ones[i] = 255
    }
    let mutable r = rand::new(rand::new_source(123))
    {
        let mutable i = 0
        while i < 100 {
            let mutable b = Block::zero()
            let n = r.int() % 64
            {
                let mutable j = 0
                while j < n {
                    b[r.int() % b.length()] = r.int31() % 256
                    j += 1
                }
            }
            blocks = blocks.appending(b)
            i += 1
        }
    }
    let slow_round_trip = function(mutable b: &Block) {
        slow_fdct(b)
        slow_idct(b)
        for j in 0..<b.length() {
            b[j] = b[j] / 8 + 128
        }
    }
    let nop = function(_: &Block) {
    }
    test_dct_inner(t, "IDCT(FDCT)", blocks, slow_round_trip, nop, 1, 8)
    if TEST_SLOW_VS_BIG {
        test_dct_inner(t, "slowFDCT", blocks, slow_fdct, slower_fdct, 0, 64)
        test_dct_inner(t, "slowIDCT", blocks, slow_idct, slower_idct, 0, 64)
    }
    test_dct_inner(t, "FDCT", blocks, fdct, slow_fdct, 1, 8)
    test_dct_inner(t, "IDCT", blocks, idct, slow_idct, 1, 8)
}

function test_dct_inner(mutable t: &testing::T, name: string, blocks: [Block], fhave: (&Block) -> unit, fwant: (&Block) -> unit, tolerance: int32, max_close_calls: integer) {
    t.run(name, function(mutable t: &testing::T) {
        let mutable total_close = 0
        for (i, b) in blocks {
            let mutable have = b
            let mutable want = b
            fhave(&have)
            fwant(&want)
            let (d, n) = differ(&have, &want, tolerance)
            if d >= 0 or n > max_close_calls {
                let mutable fail = ""
                if d >= 0 {
                    fail = fmt::sprintf("diff at %d,%d", d / 8, d % 8)
                }
                if n > max_close_calls {
                    if fail != "" {
                        fail += "; "
                    }
                    fail += fmt::sprintf("%d close calls", n)
                }
                t.common.errorf("i=%d: %s (%s)\nsrc\n%s\nhave\n%s\nwant\n%s\n", i, name, fail, &b, &have, &want)
            }
            total_close += n
        }
        if tolerance > 0 {
            t.common.logf("%d/%d total close calls", total_close, blocks.length() * BLOCK_SIZE)
        }
    })
}

// differ returns the index of the first pair-wise elements in b0 and b1
// that differ by more than 'ok', along with the total number of elements
// that differ by at least ok ("close calls").
// There isn't a single definitive decoding of a given JPEG image,
// even before the YCbCr to RGB conversion; implementations
// can have different IDCT rounding errors.
// If there are no differences, differ returns -1, 0.
function differ(b0: &Block, b1: &Block, ok: int32) -> (integer, integer) {
    let mutable index: integer = 0
    let mutable close_calls: integer = 0
    index = -1
    for i in 0..<b0.length() {
        let delta = b0[i] - b1[i]
        if delta < -ok or ok < delta {
            if index < 0 {
                index = i
            }
        }
        if delta <= -ok or ok <= delta {
            close_calls += 1
        }
    }
    return (index, close_calls)
}

// alpha returns 1 if i is 0 and returns √2 otherwise.
function alpha(i: integer) -> float {
    if i == 0 {
        return 1
    }
    return math::SQRT2
}

// big_alpha returns 1 if i is 0 and returns √2 otherwise.
function big_alpha(i: integer) -> &big::FloatValue {
    if i == 0 {
        return big_float1
    }
    return big_float_sqrt2
}

let cosines: [float; 32] = [
    +1.0000000000000000000000000000000000000000000000000000000000000000,
    +0.9807852804032304491261822361342390369739337308933360950029160885,
    +0.9238795325112867561281831893967882868224166258636424861150977312,
    +0.8314696123025452370787883776179057567385608119872499634461245902,
    +0.7071067811865475244008443621048490392848359376884740365883398689,
    +0.5555702330196022247428308139485328743749371907548040459241535282,
    +0.3826834323650897717284599840303988667613445624856270414338006356,
    +0.1950903220161282678482848684770222409276916177519548077545020894,
    -0.0000000000000000000000000000000000000000000000000000000000000000,
    -0.1950903220161282678482848684770222409276916177519548077545020894,
    -0.3826834323650897717284599840303988667613445624856270414338006356,
    -0.5555702330196022247428308139485328743749371907548040459241535282,
    -0.7071067811865475244008443621048490392848359376884740365883398689,
    -0.8314696123025452370787883776179057567385608119872499634461245902,
    -0.9238795325112867561281831893967882868224166258636424861150977312,
    -0.9807852804032304491261822361342390369739337308933360950029160885,
    -1.0000000000000000000000000000000000000000000000000000000000000000,
    -0.9807852804032304491261822361342390369739337308933360950029160885,
    -0.9238795325112867561281831893967882868224166258636424861150977312,
    -0.8314696123025452370787883776179057567385608119872499634461245902,
    -0.7071067811865475244008443621048490392848359376884740365883398689,
    -0.5555702330196022247428308139485328743749371907548040459241535282,
    -0.3826834323650897717284599840303988667613445624856270414338006356,
    -0.1950903220161282678482848684770222409276916177519548077545020894,
    +0.0000000000000000000000000000000000000000000000000000000000000000,
    +0.1950903220161282678482848684770222409276916177519548077545020894,
    +0.3826834323650897717284599840303988667613445624856270414338006356,
    +0.5555702330196022247428308139485328743749371907548040459241535282,
    +0.7071067811865475244008443621048490392848359376884740365883398689,
    +0.8314696123025452370787883776179057567385608119872499634461245902,
    +0.9238795325112867561281831893967882868224166258636424861150977312,
    +0.9807852804032304491261822361342390369739337308933360950029160885
]

function big_float(s: string) -> &big::FloatValue {
    let (f, ok) = (&big::FloatValue {}).set_string(s)
    if not ok {
        panic("bad float")
    }
    return f
}

let big_float1 = big::new_float(1)

let big_float_sqrt2 = big_float("1.41421356237309504880168872420969807856967187537694807317667974")

let big_cosines: [&big::FloatValue; 32] = [
    big_float("+1.0000000000000000000000000000000000000000000000000000000000000000"),
    big_float("+0.9807852804032304491261822361342390369739337308933360950029160885"),
    big_float("+0.9238795325112867561281831893967882868224166258636424861150977312"),
    big_float("+0.8314696123025452370787883776179057567385608119872499634461245902"),
    big_float("+0.7071067811865475244008443621048490392848359376884740365883398689"),
    big_float("+0.5555702330196022247428308139485328743749371907548040459241535282"),
    big_float("+0.3826834323650897717284599840303988667613445624856270414338006356"),
    big_float("+0.1950903220161282678482848684770222409276916177519548077545020894"),
    big_float("-0.0000000000000000000000000000000000000000000000000000000000000000"),
    big_float("-0.1950903220161282678482848684770222409276916177519548077545020894"),
    big_float("-0.3826834323650897717284599840303988667613445624856270414338006356"),
    big_float("-0.5555702330196022247428308139485328743749371907548040459241535282"),
    big_float("-0.7071067811865475244008443621048490392848359376884740365883398689"),
    big_float("-0.8314696123025452370787883776179057567385608119872499634461245902"),
    big_float("-0.9238795325112867561281831893967882868224166258636424861150977312"),
    big_float("-0.9807852804032304491261822361342390369739337308933360950029160885"),
    big_float("-1.0000000000000000000000000000000000000000000000000000000000000000"),
    big_float("-0.9807852804032304491261822361342390369739337308933360950029160885"),
    big_float("-0.9238795325112867561281831893967882868224166258636424861150977312"),
    big_float("-0.8314696123025452370787883776179057567385608119872499634461245902"),
    big_float("-0.7071067811865475244008443621048490392848359376884740365883398689"),
    big_float("-0.5555702330196022247428308139485328743749371907548040459241535282"),
    big_float("-0.3826834323650897717284599840303988667613445624856270414338006356"),
    big_float("-0.1950903220161282678482848684770222409276916177519548077545020894"),
    big_float("+0.0000000000000000000000000000000000000000000000000000000000000000"),
    big_float("+0.1950903220161282678482848684770222409276916177519548077545020894"),
    big_float("+0.3826834323650897717284599840303988667613445624856270414338006356"),
    big_float("+0.5555702330196022247428308139485328743749371907548040459241535282"),
    big_float("+0.7071067811865475244008443621048490392848359376884740365883398689"),
    big_float("+0.8314696123025452370787883776179057567385608119872499634461245902"),
    big_float("+0.9238795325112867561281831893967882868224166258636424861150977312"),
    big_float("+0.9807852804032304491261822361342390369739337308933360950029160885")
]

// slow_fdct performs the 8*8 2-dimensional forward discrete cosine transform:
// dst[u,v] = (1/8) * Σ_x Σ_y alpha(u) * alpha(v) * src[x,y] *
// cos((π/2) * (2*x + 1) * u / 8) *
// cos((π/2) * (2*y + 1) * v / 8)
// x and y are in pixel space, and u and v are in transform space.
// b acts as both dst and src.
function slow_fdct(mutable b: &Block) {
    let mutable dst: Block = Block::zero()
    {
        let mutable v = 0
        while v < 8 {
            {
                let mutable u = 0
                while u < 8 {
                    let mutable sum = 0.0
                    {
                        let mutable y = 0
                        while y < 8 {
                            {
                                let mutable x = 0
                                while x < 8 {
                                    sum += alpha(u) * alpha(v) * ((b[8 * y + x] - 128) as float) * cosines[(2 * x + 1) * u % 32] * cosines[(2 * y + 1) * v % 32]
                                    x += 1
                                }
                            }
                            y += 1
                        }
                    }
                    dst[8 * v + u] = math::round(sum) as int32
                    u += 1
                }
            }
            v += 1
        }
    }
    *b = dst
}

// slower_fdct is slowFDCT but using big.Floats to validate slowFDCT.
function slower_fdct(mutable b: &Block) {
    let mutable dst: Block = Block::zero()
    {
        let mutable v = 0
        while v < 8 {
            {
                let mutable u = 0
                while u < 8 {
                    let mutable sum = big::new_float(0)
                    {
                        let mutable y = 0
                        while y < 8 {
                            {
                                let mutable x = 0
                                while x < 8 {
                                    let mutable f = big::new_float((b[8 * y + x] - 128) as float)
                                    f = (&big::FloatValue {}).mul(f, big_alpha(u))
                                    f = (&big::FloatValue {}).mul(f, big_alpha(v))
                                    f = (&big::FloatValue {}).mul(f, big_cosines[(2 * x + 1) * u % 32])
                                    f = (&big::FloatValue {}).mul(f, big_cosines[(2 * y + 1) * v % 32])
                                    sum = (&big::FloatValue {}).add(sum, f)
                                    x += 1
                                }
                            }
                            y += 1
                        }
                    }
                    if sum.sign() > 0 {
                        sum = (&big::FloatValue {}).add(sum, big::new_float(+0.5))
                    } else {
                        sum = (&big::FloatValue {}).add(sum, big::new_float(-0.5))
                    }
                    let (i, _) = sum.int64()
                    dst[8 * v + u] = i as int32
                    u += 1
                }
            }
            v += 1
        }
    }
    *b = dst
}

// slow_idct performs the 8*8 2-dimensional inverse discrete cosine transform:
// dst[x,y] = (1/8) * Σ_u Σ_v alpha(u) * alpha(v) * src[u,v] *
// cos((π/2) * (2*x + 1) * u / 8) *
// cos((π/2) * (2*y + 1) * v / 8)
// x and y are in pixel space, and u and v are in transform space.
// b acts as both dst and src.
function slow_idct(mutable b: &Block) {
    let mutable dst: Block = Block::zero()
    {
        let mutable y = 0
        while y < 8 {
            {
                let mutable x = 0
                while x < 8 {
                    let mutable sum = 0.0
                    {
                        let mutable v = 0
                        while v < 8 {
                            {
                                let mutable u = 0
                                while u < 8 {
                                    sum += alpha(u) * alpha(v) * (b[8 * v + u] as float) * cosines[(2 * x + 1) * u % 32] * cosines[(2 * y + 1) * v % 32]
                                    u += 1
                                }
                            }
                            v += 1
                        }
                    }
                    dst[8 * y + x] = math::round(sum / 8) as int32
                    x += 1
                }
            }
            y += 1
        }
    }
    *b = dst
}

// slower_idct is slowIDCT but using big.Floats to validate slowIDCT.
function slower_idct(mutable b: &Block) {
    let mutable dst: Block = Block::zero()
    {
        let mutable y = 0
        while y < 8 {
            {
                let mutable x = 0
                while x < 8 {
                    let mutable sum = big::new_float(0)
                    {
                        let mutable v = 0
                        while v < 8 {
                            {
                                let mutable u = 0
                                while u < 8 {
                                    let mutable f = big::new_float(b[8 * v + u] as float)
                                    f = (&big::FloatValue {}).mul(f, big_alpha(u))
                                    f = (&big::FloatValue {}).mul(f, big_alpha(v))
                                    f = (&big::FloatValue {}).mul(f, big_cosines[(2 * x + 1) * u % 32])
                                    f = (&big::FloatValue {}).mul(f, big_cosines[(2 * y + 1) * v % 32])
                                    f = (&big::FloatValue {}).quo(f, big::new_float(8))
                                    sum = (&big::FloatValue {}).add(sum, f)
                                    u += 1
                                }
                            }
                            v += 1
                        }
                    }
                    if sum.sign() > 0 {
                        sum = (&big::FloatValue {}).add(sum, big::new_float(+0.5))
                    } else {
                        sum = (&big::FloatValue {}).add(sum, big::new_float(-0.5))
                    }
                    let (i, _) = sum.int64()
                    dst[8 * y + x] = i as int32
                    x += 1
                }
            }
            y += 1
        }
    }
    *b = dst
}

export function (b: &Block).string() -> string {
    let mutable s = &strings::Builder {}
    fmt::fprintf(s, "{\n")
    {
        let mutable y = 0
        while y < 8 {
            fmt::fprintf(s, "\t")
            {
                let mutable x = 0
                while x < 8 {
                    fmt::fprintf(s, "0x%04x, ", b[8 * y + x] as uint16)
                    x += 1
                }
            }
            fmt::fprintln(s)
            y += 1
        }
    }
    fmt::fprintf(s, "}")
    return s.string()
}

// test_blocks are the first 10 pre-IDCT blocks from ../testdata/video-001.jpeg.
let test_blocks: [Block; 10] = [[
    0x7f, 0xf6, 0x01, 0x07, 0xff, 0x00, 0x00, 0x00, 0xf5, 0x01, 0xfa, 0x01, 0xfe, 0x00, 0x01,
    0x00, 0x05, 0x05, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0xff, 0xf8, 0x00, 0x01, 0xff,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0xff, 0xff, 0x00, 0xff, 0x0c, 0x00, 0x00, 0x00,
    0x00, 0xff, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x01,
    0xff, 0x01, 0x00, 0xfe
], [
    0x29, 0x07, 0x00, 0xfc, 0x01, 0x01, 0x00, 0x00, 0x07, 0x00, 0x03, 0x00, 0x01, 0x00, 0xff,
    0xff, 0xff, 0xfd, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0x00, 0xff, 0x01,
    0x00, 0x00, 0x01, 0x00, 0x01, 0xff, 0x00, 0x00, 0x00, 0x00, 0x01, 0xfa, 0x01, 0x00, 0x01,
    0x00, 0x01, 0xff, 0x00, 0x00, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff,
    0x00, 0xff, 0x00, 0x02
], [
    0xc5, 0xfa, 0x01, 0x00, 0x00, 0x01, 0x00, 0xff, 0x02, 0xff, 0x01, 0x00, 0x01, 0x00, 0xff,
    0x00, 0xff, 0xff, 0x00, 0xff, 0x01, 0x00, 0x00, 0x00, 0xff, 0x00, 0x01, 0x00, 0x00, 0x00,
    0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff, 0x00, 0xff, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00
], [
    0x86, 0x05, 0x00, 0x02, 0x00, 0x00, 0x01, 0x00, 0xf2, 0x06, 0x00, 0x00, 0x01, 0x02, 0x00,
    0x00, 0xf6, 0xfa, 0xf9, 0x00, 0xff, 0x01, 0x00, 0x00, 0xf9, 0x00, 0x00, 0xff, 0x00, 0x00,
    0x00, 0x00, 0x00, 0xff, 0x00, 0xff, 0xff, 0xff, 0x00, 0x00, 0xff, 0x00, 0x00, 0x01, 0x00,
    0xff, 0x01, 0x00, 0x00, 0x00, 0x00, 0xff, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0xff, 0x01,
    0x00, 0xff, 0x00, 0x00
], [
    0x24, 0xfe, 0x00, 0xff, 0x00, 0xff, 0xff, 0x00, 0x08, 0xfd, 0x00, 0x01, 0x01, 0x00, 0x01,
    0x00, 0x06, 0x03, 0x03, 0xff, 0x00, 0x00, 0x00, 0x00, 0x04, 0xff, 0x00, 0x00, 0x00, 0x00,
    0x00, 0xff, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x01, 0x01, 0x00, 0x01, 0xff, 0x00,
    0x01, 0x00, 0x00, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,
    0x00, 0x00, 0xff, 0x01
], [
    0xcd, 0xff, 0x00, 0x00, 0x00, 0x00, 0x01, 0x01, 0x03, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00,
    0xff, 0x01, 0x01, 0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00,
    0x00, 0x00, 0x00, 0x00, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x01, 0x00, 0xff
], [
    0x81, 0xfe, 0x05, 0xff, 0x01, 0xff, 0x01, 0x00, 0xef, 0xf9, 0x00, 0xf9, 0x00, 0xff, 0x00,
    0xff, 0x05, 0xf9, 0x00, 0xf8, 0x01, 0xff, 0x01, 0xff, 0x00, 0xff, 0x07, 0x00, 0x01, 0x00,
    0x00, 0x00, 0x01, 0x00, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0xff,
    0xff, 0x00, 0x01, 0xff, 0x01, 0x01, 0x00, 0xff, 0x00, 0x00, 0x00, 0x01, 0x01, 0x00, 0xff,
    0x00, 0x00, 0x00, 0xff
], [
    0x28, 0x00, 0xfe, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0b, 0x02, 0x01, 0x03, 0x00, 0xff, 0x00,
    0x01, 0xfe, 0x02, 0x01, 0x03, 0xff, 0x00, 0x00, 0x00, 0x01, 0x00, 0xfd, 0x00, 0x01, 0x00,
    0xff, 0x00, 0x01, 0xff, 0x00, 0xff, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff, 0x01,
    0x01, 0x00, 0xff, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0x00, 0x00,
    0x00, 0xff, 0x00, 0x01
], [
    0xdf, 0xf9, 0xfe, 0x00, 0x03, 0x01, 0xff, 0xff, 0x04, 0x01, 0x00, 0x01, 0x00, 0x00, 0x00,
    0x00, 0xff, 0x01, 0x01, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0xfe, 0x01, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0xff, 0x01, 0x00, 0x00, 0x00, 0x01, 0xff, 0x00, 0x00, 0x00, 0x00,
    0x01, 0x00, 0x00, 0x00, 0xff, 0x00, 0xff, 0x01, 0x00, 0x00, 0x01, 0xff, 0xff, 0x00, 0x00,
    0x00, 0x01, 0x00, 0x00
], [
    0x88, 0xfd, 0x00, 0x00, 0xff, 0x00, 0x01, 0xff, 0xe1, 0x06, 0x06, 0x01, 0xff, 0x00, 0x01,
    0x00, 0x08, 0x00, 0xfa, 0x00, 0xff, 0xff, 0xff, 0xff, 0x08, 0x01, 0x00, 0xff, 0x01, 0xff,
    0x00, 0x00, 0xf5, 0xff, 0x00, 0x01, 0xff, 0x01, 0x01, 0x00, 0xff, 0xff, 0x01, 0xff, 0x01,
    0x00, 0x01, 0x00, 0x00, 0x01, 0x01, 0xff, 0x00, 0xff, 0x00, 0x01, 0x02, 0x00, 0x00, 0xff,
    0xff, 0x00, 0xff, 0x00
]]
