// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/jpeg/writer_test.go
module jpeg

import bytes
import fmt
import image
import image.color
import image.png
import io
import math.rand
import os
import strings
import testing

// zigzag maps from the natural ordering to the zig-zag ordering. For example,
// zigzag[0*8 + 3] is the zig-zag sequence number of the element in the fourth
// column and first row.
let zigzag: [integer; 64] = [
    0, 1, 5, 6, 14, 15, 27, 28, 2, 4, 7, 13, 16, 26, 29, 42, 3, 8, 12, 17, 25, 30, 41, 43, 9,
    11, 18, 24, 31, 40, 44, 53, 10, 19, 23, 32, 39, 45, 52, 54, 20, 22, 33, 38, 46, 51, 55, 60,
    21, 34, 37, 47, 50, 56, 59, 61, 35, 36, 48, 49, 57, 58, 62, 63
]

export function test_zig_unzig(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < BLOCK_SIZE {
            if unzig[zigzag[i]] != i {
                t.common.errorf("unzig[zigzag[%d]] == %d", i, unzig[zigzag[i]])
            }
            if zigzag[unzig[i]] != i {
                t.common.errorf("zigzag[unzig[%d]] == %d", i, zigzag[unzig[i]])
            }
            i += 1
        }
    }
}

// unscaled_quant_in_natural_order are the unscaled quantization tables in
// natural (not zig-zag) order, as specified in section K.1.
let unscaled_quant_in_natural_order: [[byte; 64]; 2] = [[
    16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55, 14, 13, 16, 24, 40, 57, 69,
    56, 14, 17, 22, 29, 51, 87, 80, 62, 18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81,
    104, 113, 92, 49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99
], [
    17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99, 24, 26, 56, 99, 99, 99, 99,
    99, 47, 66, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99
]]

export function test_unscaled_quant(mutable t: &testing::T) {
    let mutable bad = false
    {
        let mutable i = 0 as QuantIndex
        while i < N_QUANT_INDEX {
            {
                let mutable zig = 0
                while zig < BLOCK_SIZE {
                    let got = unscaled_quant[i][zig]
                    let want = unscaled_quant_in_natural_order[i][unzig[zig]]
                    if got != want {
                        t.common.errorf("i=%d, zig=%d: got %d, want %d", i, zig, got, want)
                        bad = true
                    }
                    zig += 1
                }
            }
            i += 1
        }
    }
    if bad {
        let names: [string; 2] = ["Luminance", "Chrominance"]
        let mutable buf = &strings::Builder {}
        for (i, name) in names {
            fmt::fprintf(buf, "// %s.\n{\n", name)
            {
                let mutable zig = 0
                while zig < BLOCK_SIZE {
                    fmt::fprintf(buf, "%d, ", unscaled_quant_in_natural_order[i][unzig[zig]])
                    if zig % 8 == 7 {
                        buf.write_string("\n")
                    }
                    zig += 1
                }
            }
            buf.write_string("},\n")
        }
        t.common.logf("expected unscaledQuant values:\n%s", buf.string())
    }
}

let test_case: [struct { filename: string, quality: integer, tolerance: int64 }] = [
    struct { filename: string, quality: integer, tolerance: int64 } { filename: "../testdata/video-001.png", quality: 1, tolerance: 24 << 8 },
    struct { filename: string, quality: integer, tolerance: int64 } { filename: "../testdata/video-001.png", quality: 20, tolerance: 12 << 8 },
    struct { filename: string, quality: integer, tolerance: int64 } { filename: "../testdata/video-001.png", quality: 60, tolerance: 8 << 8 },
    struct { filename: string, quality: integer, tolerance: int64 } { filename: "../testdata/video-001.png", quality: 80, tolerance: 6 << 8 },
    struct { filename: string, quality: integer, tolerance: int64 } { filename: "../testdata/video-001.png", quality: 90, tolerance: 4 << 8 },
    struct { filename: string, quality: integer, tolerance: int64 } { filename: "../testdata/video-001.png", quality: 100, tolerance: 2 << 8 }
]

function delta(u0: uint32, u1: uint32) -> int64 {
    let d = (u0 as int64) - (u1 as int64)
    if d < 0 {
        return -d
    }
    return d
}

function read_png(filename: string) -> (image::Image, Error) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return png::decode(f)
}

export function test_writer(mutable t: &testing::T) {
    for tc in test_case {
        let (m0, mutable err) = read_png(tc.filename)
        if err != nil {
            t.common.error(tc.filename, err)
            continue
        }
        let mutable buf = bytes::Buffer {}
        err = encode(&buf, m0, &Options { quality: tc.quality })
        if err != nil {
            t.common.error(tc.filename, err)
            continue
        }
        let mutable m1: image::Image = nil
        (m1, err) = decode(&buf)
        if err != nil {
            t.common.error(tc.filename, err)
            continue
        }
        if m0.bounds() != m1.bounds() {
            t.common.errorf("%s, bounds differ: %v and %v", tc.filename, m0.bounds(), m1.bounds())
            continue
        }
        {
            let d = average_delta(m0, m1)
            if d > tc.tolerance {
                t.common.errorf("%s, quality=%d: average delta is too high (%d > %d)", tc.filename, tc.quality, d, tc.tolerance)
                continue
            }
        }
    }
}

// test_write_grayscale tests that a grayscale images survives a round-trip
// through encode/decode cycle.
export function test_write_grayscale(mutable t: &testing::T) {
    let mutable m0 = image::new_gray(image::rect(0, 0, 32, 32))
    for i in 0..<m0.pix.length() {
        m0.pix[i] = i as uint8
    }
    let mutable buf = bytes::Buffer {}
    {
        let err = encode(&buf, m0, nil)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (m1, err) = decode(&buf)
    if err != nil {
        t.common.fatal(err)
    }
    if m0.bounds() != m1.bounds() {
        t.common.fatalf("bounds differ: %v and %v", m0.bounds(), m1.bounds())
    }
    {
        let (_, ok) = try_as<&image::Gray>(m1)
        if not ok {
            t.common.errorf("got %T, want *image.Gray", m1)
        }
    }
    let want = (2 << 8) as int64
    {
        let got = average_delta(m0, m1)
        if got > want {
            t.common.errorf("average delta too high; got %d, want <= %d", got, want)
        }
    }
}

// average_delta returns the average delta in RGB space. The two images must
// have the same bounds.
function average_delta(m0: image::Image, m1: image::Image) -> int64 {
    let b = m0.bounds()
    let mutable sum: int64 = 0
    let mutable n: int64 = 0
    {
        let mutable y = b.min.y
        while y < b.max.y {
            {
                let mutable x = b.min.x
                while x < b.max.x {
                    let c0 = m0.at(x, y)
                    let c1 = m1.at(x, y)
                    let (r0, g0, b0, _) = c0.rgba()
                    let (r1, g1, b1, _) = c1.rgba()
                    sum += delta(r0, r1)
                    sum += delta(g0, g1)
                    sum += delta(b0, b1)
                    n += 3
                    x += 1
                }
            }
            y += 1
        }
    }
    return sum / n
}

export function test_encode_y_cb_cr(mutable t: &testing::T) {
    let bo = image::rect(0, 0, 640, 480)
    let mutable img_rgba = image::new_rgba(bo)
    let mutable img_y_cb_cr = image::new_y_cb_cr(bo, image::Y_CB_CR_SUBSAMPLE_RATIO444)
    let mutable rnd = rand::new(rand::new_source(123))
    {
        let mutable y = bo.min.y
        while y < bo.max.y {
            {
                let mutable x = bo.min.x
                while x < bo.max.x {
                    let col = color::RGBA { r: rnd.intn(256) as uint8, g: rnd.intn(256) as uint8, b: rnd.intn(256) as uint8, a: 255 }
                    img_rgba.set_rgba(x, y, col)
                    let yo = img_y_cb_cr.y_offset(x, y)
                    let co = img_y_cb_cr.c_offset(x, y)
                    let (cy, ccr, ccb) = color::rgb_to_y_cb_cr(col.r, col.g, col.b)
                    img_y_cb_cr.y[yo] = cy
                    img_y_cb_cr.cb[co] = ccr
                    img_y_cb_cr.cr[co] = ccb
                    x += 1
                }
            }
            y += 1
        }
    }
    let mutable buf_rgba = bytes::Buffer {}
    let mutable buf_y_cb_cr = bytes::Buffer {}
    encode(&buf_rgba, img_rgba, nil)
    encode(&buf_y_cb_cr, img_y_cb_cr, nil)
    if not bytes::equal(buf_rgba.bytes(), buf_y_cb_cr.bytes()) {
        t.common.errorf("RGBA and YCbCr encoded bytes differ")
    }
}

export function benchmark_encode_rgba(mutable b: &testing::B) {
    let mutable img = image::new_rgba(image::rect(0, 0, 640, 480))
    let bo = img.bounds()
    let mutable rnd = rand::new(rand::new_source(123))
    {
        let mutable y = bo.min.y
        while y < bo.max.y {
            {
                let mutable x = bo.min.x
                while x < bo.max.x {
                    img.set_rgba(x, y, color::RGBA { r: rnd.intn(256) as uint8, g: rnd.intn(256) as uint8, b: rnd.intn(256) as uint8, a: 255 })
                    x += 1
                }
            }
            y += 1
        }
    }
    b.set_bytes(640 * 480 * 4)
    b.report_allocs()
    b.reset_timer()
    let options = &Options { quality: 90 }
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img, options)
            i += 1
        }
    }
}

export function benchmark_encode_y_cb_cr(mutable b: &testing::B) {
    let mutable img = image::new_y_cb_cr(image::rect(0, 0, 640, 480), image::Y_CB_CR_SUBSAMPLE_RATIO420)
    let bo = img.bounds()
    let mutable rnd = rand::new(rand::new_source(123))
    {
        let mutable y = bo.min.y
        while y < bo.max.y {
            {
                let mutable x = bo.min.x
                while x < bo.max.x {
                    let cy = img.y_offset(x, y)
                    let ci = img.c_offset(x, y)
                    img.y[cy] = rnd.intn(256) as uint8
                    img.cb[ci] = rnd.intn(256) as uint8
                    img.cr[ci] = rnd.intn(256) as uint8
                    x += 1
                }
            }
            y += 1
        }
    }
    b.set_bytes(640 * 480 * 3)
    b.report_allocs()
    b.reset_timer()
    let options = &Options { quality: 90 }
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img, options)
            i += 1
        }
    }
}
