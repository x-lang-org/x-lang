// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/color/ycbcr_test.go
module color

import fmt
import testing

function delta(x: uint8, y: uint8) -> uint8 {
    if x >= y {
        return x - y
    }
    return y - x
}

function eq(c0: Color, c1: Color) -> Error {
    let (r0, g0, b0, a0) = c0.rgba()
    let (r1, g1, b1, a1) = c1.rgba()
    if r0 != r1 or g0 != g1 or b0 != b1 or a0 != a1 {
        return fmt::errorf("got  0x%04x 0x%04x 0x%04x 0x%04x\nwant 0x%04x 0x%04x 0x%04x 0x%04x", r0, g0, b0, a0, r1, g1, b1, a1)
    }
    return nil
}

// test_y_cb_cr_roundtrip tests that a subset of RGB space can be converted to YCbCr
// and back to within 2/256 tolerance.
export function test_y_cb_cr_roundtrip(mutable t: &testing::T) {
    {
        let mutable r = 0
        while r < 256 {
            {
                let mutable g = 0
                while g < 256 {
                    {
                        let mutable b = 0
                        while b < 256 {
                            let r0 = r as uint8
                            let g0 = g as uint8
                            let b0 = b as uint8
                            let (y, cb, cr) = rgb_to_y_cb_cr(r0, g0, b0)
                            let (r1, g1, b1) = y_cb_cr_to_rgb(y, cb, cr)
                            if delta(r0, r1) > 2 or delta(g0, g1) > 2 or delta(b0, b1) > 2 {
                                t.common.fatalf("\nr0, g0, b0 = %d, %d, %d\ny,  cb, cr = %d, %d, %d\nr1, g1, b1 = %d, %d, %d", r0, g0, b0, y, cb, cr, r1, g1, b1)
                            }
                            b += 3
                        }
                    }
                    g += 5
                }
            }
            r += 7
        }
    }
}

// test_y_cb_cr_to_rgb_consistency tests that calling the RGBA method (16 bit color)
// then truncating to 8 bits is equivalent to calling the YCbCrToRGB function (8
// bit color).
export function test_y_cb_cr_to_rgb_consistency(mutable t: &testing::T) {
    {
        let mutable y = 0
        while y < 256 {
            {
                let mutable cb = 0
                while cb < 256 {
                    {
                        let mutable cr = 0
                        while cr < 256 {
                            let x = YCbCr { y: y as uint8, cb: cb as uint8, cr: cr as uint8 }
                            let (r0, g0, b0, _) = x.rgba()
                            let r1 = (r0 >> 8) as uint8
                            let g1 = (g0 >> 8) as uint8
                            let b1 = (b0 >> 8) as uint8
                            let (r2, g2, b2) = y_cb_cr_to_rgb(x.y, x.cb, x.cr)
                            if r1 != r2 or g1 != g2 or b1 != b2 {
                                t.common.fatalf("y, cb, cr = %d, %d, %d\nr1, g1, b1 = %d, %d, %d\nr2, g2, b2 = %d, %d, %d", y, cb, cr, r1, g1, b1, r2, g2, b2)
                            }
                            cr += 3
                        }
                    }
                    cb += 5
                }
            }
            y += 7
        }
    }
}

// test_y_cb_cr_gray tests that YCbCr colors are a superset of Gray colors.
export function test_y_cb_cr_gray(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let c0 = YCbCr { y: i as uint8, cb: 0x80, cr: 0x80 }
            let c1 = Gray { y: i as uint8 }
            {
                let err = eq(c0, c1)
                if err != nil {
                    t.common.errorf("i=0x%02x:\n%v", i, err)
                }
            }
            i += 1
        }
    }
}

// test_ny_cb_cr_a_alpha tests that NYCbCrA colors are a superset of Alpha colors.
export function test_ny_cb_cr_a_alpha(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let c0 = NYCbCrA { y_cb_cr: YCbCr { y: 0xff, cb: 0x80, cr: 0x80 }, a: i as uint8 }
            let c1 = Alpha { a: i as uint8 }
            {
                let err = eq(c0, c1)
                if err != nil {
                    t.common.errorf("i=0x%02x:\n%v", i, err)
                }
            }
            i += 1
        }
    }
}

// test_ny_cb_cr_ay_cb_cr tests that NYCbCrA colors are a superset of YCbCr colors.
export function test_ny_cb_cr_ay_cb_cr(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let c0 = NYCbCrA { y_cb_cr: YCbCr { y: i as uint8, cb: 0x40, cr: 0xc0 }, a: 0xff }
            let c1 = YCbCr { y: i as uint8, cb: 0x40, cr: 0xc0 }
            {
                let err = eq(c0, c1)
                if err != nil {
                    t.common.errorf("i=0x%02x:\n%v", i, err)
                }
            }
            i += 1
        }
    }
}

// test_cmyk_roundtrip tests that a subset of RGB space can be converted to CMYK
// and back to within 1/256 tolerance.
export function test_cmyk_roundtrip(mutable t: &testing::T) {
    {
        let mutable r = 0
        while r < 256 {
            {
                let mutable g = 0
                while g < 256 {
                    {
                        let mutable b = 0
                        while b < 256 {
                            let r0 = r as uint8
                            let g0 = g as uint8
                            let b0 = b as uint8
                            let (c, m, y, k) = rgb_to_cmyk(r0, g0, b0)
                            let (r1, g1, b1) = cmyk_to_rgb(c, m, y, k)
                            if delta(r0, r1) > 1 or delta(g0, g1) > 1 or delta(b0, b1) > 1 {
                                t.common.fatalf("\nr0, g0, b0 = %d, %d, %d\nc, m, y, k = %d, %d, %d, %d\nr1, g1, b1 = %d, %d, %d", r0, g0, b0, c, m, y, k, r1, g1, b1)
                            }
                            b += 3
                        }
                    }
                    g += 5
                }
            }
            r += 7
        }
    }
}

// test_cmyk_to_rgb_consistency tests that calling the RGBA method (16 bit color)
// then truncating to 8 bits is equivalent to calling the CMYKToRGB function (8
// bit color).
export function test_cmyk_to_rgb_consistency(mutable t: &testing::T) {
    {
        let mutable c = 0
        while c < 256 {
            {
                let mutable m = 0
                while m < 256 {
                    {
                        let mutable y = 0
                        while y < 256 {
                            {
                                let mutable k = 0
                                while k < 256 {
                                    let x = CMYK { c: c as uint8, m: m as uint8, y: y as uint8, k: k as uint8 }
                                    let (r0, g0, b0, _) = x.rgba()
                                    let r1 = (r0 >> 8) as uint8
                                    let g1 = (g0 >> 8) as uint8
                                    let b1 = (b0 >> 8) as uint8
                                    let (r2, g2, b2) = cmyk_to_rgb(x.c, x.m, x.y, x.k)
                                    if r1 != r2 or g1 != g2 or b1 != b2 {
                                        t.common.fatalf("c, m, y, k = %d, %d, %d, %d\nr1, g1, b1 = %d, %d, %d\nr2, g2, b2 = %d, %d, %d", c, m, y, k, r1, g1, b1, r2, g2, b2)
                                    }
                                    k += 11
                                }
                            }
                            y += 3
                        }
                    }
                    m += 5
                }
            }
            c += 7
        }
    }
}

// test_cmyk_gray tests that CMYK colors are a superset of Gray colors.
export function test_cmyk_gray(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            {
                let err = eq(CMYK { c: 0x00, m: 0x00, y: 0x00, k: (255 - i) as uint8 }, Gray { y: i as uint8 })
                if err != nil {
                    t.common.errorf("i=0x%02x:\n%v", i, err)
                }
            }
            i += 1
        }
    }
}

export function test_palette(mutable t: &testing::T) {
    let p: Palette = [
        RGBA { r: 0xff, g: 0xff, b: 0xff, a: 0xff }, RGBA { r: 0x80, g: 0x00, b: 0x00, a: 0xff },
        RGBA { r: 0x7f, g: 0x00, b: 0x00, a: 0x7f }, RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0x7f },
        RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0x00 }, RGBA { r: 0x40, g: 0x40, b: 0x40, a: 0x40 }
    ]
    for (i, c) in p {
        let j = p.index(c)
        if i != j {
            t.common.errorf("Index(%v): got %d (color = %v), want %d", c, j, p[j], i)
        }
    }
    let got = p.convert(RGBA { r: 0x80, g: 0x00, b: 0x00, a: 0x80 })
    let want = RGBA { r: 0x7f, g: 0x00, b: 0x00, a: 0x7f }
    if got != want {
        t.common.errorf("got %v, want %v", got, want)
    }
}

let mutable sink8: uint8 = 0

let mutable sink32: uint32 = 0

export function benchmark_y_cb_cr_to_rgb(mutable b: &testing::B) {
    b.run("0", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                (sink8, sink8, sink8) = y_cb_cr_to_rgb(0, 0, 0)
                i += 1
            }
        }
    })
    b.run("128", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                (sink8, sink8, sink8) = y_cb_cr_to_rgb(128, 128, 128)
                i += 1
            }
        }
    })
    b.run("255", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                (sink8, sink8, sink8) = y_cb_cr_to_rgb(255, 255, 255)
                i += 1
            }
        }
    })
}

export function benchmark_rgb_to_y_cb_cr(mutable b: &testing::B) {
    b.run("0", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                (sink8, sink8, sink8) = rgb_to_y_cb_cr(0, 0, 0)
                i += 1
            }
        }
    })
    b.run("Cb", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                (sink8, sink8, sink8) = rgb_to_y_cb_cr(0, 0, 255)
                i += 1
            }
        }
    })
    b.run("Cr", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                (sink8, sink8, sink8) = rgb_to_y_cb_cr(255, 0, 0)
                i += 1
            }
        }
    })
}

export function benchmark_y_cb_cr_to_rgba(mutable b: &testing::B) {
    b.run("0", function(b: &testing::B) {
        let c = YCbCr { y: 0, cb: 0, cr: 0 }
        {
            let mutable i = 0
            while i < b.n {
                (sink32, sink32, sink32, sink32) = c.rgba()
                i += 1
            }
        }
    })
    b.run("128", function(b: &testing::B) {
        let c = YCbCr { y: 128, cb: 128, cr: 128 }
        {
            let mutable i = 0
            while i < b.n {
                (sink32, sink32, sink32, sink32) = c.rgba()
                i += 1
            }
        }
    })
    b.run("255", function(b: &testing::B) {
        let c = YCbCr { y: 255, cb: 255, cr: 255 }
        {
            let mutable i = 0
            while i < b.n {
                (sink32, sink32, sink32, sink32) = c.rgba()
                i += 1
            }
        }
    })
}

export function benchmark_ny_cb_cr_a_to_rgba(mutable b: &testing::B) {
    b.run("0", function(b: &testing::B) {
        let c = NYCbCrA { y_cb_cr: YCbCr { y: 0, cb: 0, cr: 0 }, a: 0xff }
        {
            let mutable i = 0
            while i < b.n {
                (sink32, sink32, sink32, sink32) = c.rgba()
                i += 1
            }
        }
    })
    b.run("128", function(b: &testing::B) {
        let c = NYCbCrA { y_cb_cr: YCbCr { y: 128, cb: 128, cr: 128 }, a: 0xff }
        {
            let mutable i = 0
            while i < b.n {
                (sink32, sink32, sink32, sink32) = c.rgba()
                i += 1
            }
        }
    })
    b.run("255", function(b: &testing::B) {
        let c = NYCbCrA { y_cb_cr: YCbCr { y: 255, cb: 255, cr: 255 }, a: 0xff }
        {
            let mutable i = 0
            while i < b.n {
                (sink32, sink32, sink32, sink32) = c.rgba()
                i += 1
            }
        }
    })
}
