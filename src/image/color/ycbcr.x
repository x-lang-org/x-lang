// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/color/ycbcr.go
module color

// rgb_to_y_cb_cr converts an RGB triple to a Y'CbCr triple.
export function rgb_to_y_cb_cr(r: uint8, g: uint8, b: uint8) -> (uint8, uint8, uint8) {
    let r1 = r as int32
    let g1 = g as int32
    let b1 = b as int32
    let yy = (19595 * r1 + 38470 * g1 + 7471 * b1 + (1 << 15)) >> 16
    let mutable cb = -11056 * r1 - 21712 * g1 + 32768 * b1 + (257 << 15)
    if (cb as uint32) & 0xff000000 == 0 {
        cb >>= 16
    } else {
        cb = ~(cb >> 31)
    }
    let mutable cr = 32768 * r1 - 27440 * g1 - 5328 * b1 + (257 << 15)
    if (cr as uint32) & 0xff000000 == 0 {
        cr >>= 16
    } else {
        cr = ~(cr >> 31)
    }
    return (yy as uint8, cb as uint8, cr as uint8)
}

// y_cb_cr_to_rgb converts a Y'CbCr triple to an RGB triple.
export function y_cb_cr_to_rgb(y: uint8, cb: uint8, cr: uint8) -> (uint8, uint8, uint8) {
    let yy1 = (y as int32) * 0x10101
    let cb1 = (cb as int32) - 128
    let cr1 = (cr as int32) - 128
    let mutable r = yy1 + 91881 * cr1
    if (r as uint32) & 0xff000000 == 0 {
        r >>= 16
    } else {
        r = ~(r >> 31)
    }
    let mutable g = yy1 - 22554 * cb1 - 46802 * cr1
    if (g as uint32) & 0xff000000 == 0 {
        g >>= 16
    } else {
        g = ~(g >> 31)
    }
    let mutable b = yy1 + 116130 * cb1
    if (b as uint32) & 0xff000000 == 0 {
        b >>= 16
    } else {
        b = ~(b >> 31)
    }
    return (r as uint8, g as uint8, b as uint8)
}

// YCbCr represents a fully opaque 24-bit Y'CbCr color, having 8 bits each for
// one luma and two chroma components.
// JPEG, VP8, the MPEG family and other codecs use this color model. Such
// codecs often use the terms YUV and Y'CbCr interchangeably, but strictly
// speaking, the term YUV applies only to analog video signals, and Y' (luma)
// is Y (luminance) after applying gamma correction.
// Conversion between RGB and Y'CbCr is lossy and there are multiple, slightly
// different formulae for converting between the two. This package follows
// the JFIF specification at https://www.w3.org/Graphics/JPEG/jfif3.pdf.
export struct YCbCr {
    export y: uint8,
    export cb: uint8,
    export cr: uint8,
}

export function (c: YCbCr).rgba() -> (uint32, uint32, uint32, uint32) {
    let yy1 = (c.y as int32) * 0x10101
    let cb1 = (c.cb as int32) - 128
    let cr1 = (c.cr as int32) - 128
    let mutable r = yy1 + 91881 * cr1
    if (r as uint32) & 0xff000000 == 0 {
        r >>= 8
    } else {
        r = ~(r >> 31) & 0xffff
    }
    let mutable g = yy1 - 22554 * cb1 - 46802 * cr1
    if (g as uint32) & 0xff000000 == 0 {
        g >>= 8
    } else {
        g = ~(g >> 31) & 0xffff
    }
    let mutable b = yy1 + 116130 * cb1
    if (b as uint32) & 0xff000000 == 0 {
        b >>= 8
    } else {
        b = ~(b >> 31) & 0xffff
    }
    return (r as uint32, g as uint32, b as uint32, 0xffff)
}

// y_cb_cr_model is the `Model` for Y'CbCr colors.
export let y_cb_cr_model: Model = model_func(y_cb_cr_model_inner)

function y_cb_cr_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<YCbCr>(c)
        if ok {
            return c
        }
    }
    let (r, g, b, _) = c.rgba()
    let (y, u, v) = rgb_to_y_cb_cr((r >> 8) as uint8, (g >> 8) as uint8, (b >> 8) as uint8)
    return YCbCr { y: y, cb: u, cr: v }
}

// NYCbCrA represents a non-alpha-premultiplied Y'CbCr-with-alpha color, having
// 8 bits each for one luma, two chroma and one alpha component.
export struct NYCbCrA {
    export y_cb_cr: YCbCr,
    export a: uint8,
}

export function (c: NYCbCrA).rgba() -> (uint32, uint32, uint32, uint32) {
    let yy1 = (c.y_cb_cr.y as int32) * 0x10101
    let cb1 = (c.y_cb_cr.cb as int32) - 128
    let cr1 = (c.y_cb_cr.cr as int32) - 128
    let mutable r = yy1 + 91881 * cr1
    if (r as uint32) & 0xff000000 == 0 {
        r >>= 8
    } else {
        r = ~(r >> 31) & 0xffff
    }
    let mutable g = yy1 - 22554 * cb1 - 46802 * cr1
    if (g as uint32) & 0xff000000 == 0 {
        g >>= 8
    } else {
        g = ~(g >> 31) & 0xffff
    }
    let mutable b = yy1 + 116130 * cb1
    if (b as uint32) & 0xff000000 == 0 {
        b >>= 8
    } else {
        b = ~(b >> 31) & 0xffff
    }
    let a = (c.a as uint32) * 0x101
    return ((r as uint32) * a / 0xffff, (g as uint32) * a / 0xffff, (b as uint32) * a / 0xffff, a)
}

// ny_cb_cr_a_model is the `Model` for non-alpha-premultiplied Y'CbCr-with-alpha
// colors.
export let ny_cb_cr_a_model: Model = model_func(n_y_cb_cr_a_model)

function n_y_cb_cr_a_model(c: Color) -> Color {
    when c is {
        NYCbCrA as c => {
            return c
        }
        YCbCr as c => {
            return NYCbCrA { y_cb_cr: c, a: 0xff }
        }
    }
    let (mutable r, mutable g, mutable b, a) = c.rgba()
    if a != 0 {
        r = r * 0xffff / a
        g = g * 0xffff / a
        b = b * 0xffff / a
    }
    let (y, u, v) = rgb_to_y_cb_cr((r >> 8) as uint8, (g >> 8) as uint8, (b >> 8) as uint8)
    return NYCbCrA { y_cb_cr: YCbCr { y: y, cb: u, cr: v }, a: (a >> 8) as uint8 }
}

// rgb_to_cmyk converts an RGB triple to a CMYK quadruple.
export function rgb_to_cmyk(r: uint8, g: uint8, b: uint8) -> (uint8, uint8, uint8, uint8) {
    let rr = r as uint32
    let gg = g as uint32
    let bb = b as uint32
    let mutable w = rr
    if w < gg {
        w = gg
    }
    if w < bb {
        w = bb
    }
    if w == 0 {
        return (0, 0, 0, 0xff)
    }
    let c = (w - rr) * 0xff / w
    let m = (w - gg) * 0xff / w
    let y = (w - bb) * 0xff / w
    return (c as uint8, m as uint8, y as uint8, (0xff - w) as uint8)
}

// cmyk_to_rgb converts a `CMYK` quadruple to an RGB triple.
export function cmyk_to_rgb(c: uint8, m: uint8, y: uint8, k: uint8) -> (uint8, uint8, uint8) {
    let w = 0xffff - (k as uint32) * 0x101
    let r = (0xffff - (c as uint32) * 0x101) * w / 0xffff
    let g = (0xffff - (m as uint32) * 0x101) * w / 0xffff
    let b = (0xffff - (y as uint32) * 0x101) * w / 0xffff
    return ((r >> 8) as uint8, (g >> 8) as uint8, (b >> 8) as uint8)
}

// CMYK represents a fully opaque CMYK color, having 8 bits for each of cyan,
// magenta, yellow and black.
// It is not associated with any particular color profile.
export struct CMYK {
    export c: uint8,
    export m: uint8,
    export y: uint8,
    export k: uint8,
}

export function (c: CMYK).rgba() -> (uint32, uint32, uint32, uint32) {
    let w = 0xffff - (c.k as uint32) * 0x101
    let r = (0xffff - (c.c as uint32) * 0x101) * w / 0xffff
    let g = (0xffff - (c.m as uint32) * 0x101) * w / 0xffff
    let b = (0xffff - (c.y as uint32) * 0x101) * w / 0xffff
    return (r, g, b, 0xffff)
}

// cmyk_model is the `Model` for CMYK colors.
export let cmyk_model: Model = model_func(cmyk_model_inner)

function cmyk_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<CMYK>(c)
        if ok {
            return c
        }
    }
    let (r, g, b, _) = c.rgba()
    let (cc, mm, yy, kk) = rgb_to_cmyk((r >> 8) as uint8, (g >> 8) as uint8, (b >> 8) as uint8)
    return CMYK { c: cc, m: mm, y: yy, k: kk }
}
