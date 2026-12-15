// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/image/ycbcr.x
module image

import image.color

// YCbCrSubsampleRatio is the chroma subsample ratio used in a YCbCr image.
export type YCbCrSubsampleRatio = integer

export const Y_CB_CR_SUBSAMPLE_RATIO444: YCbCrSubsampleRatio = 0

export const Y_CB_CR_SUBSAMPLE_RATIO422: YCbCrSubsampleRatio = 1

export const Y_CB_CR_SUBSAMPLE_RATIO420: YCbCrSubsampleRatio = 2

export const Y_CB_CR_SUBSAMPLE_RATIO440: YCbCrSubsampleRatio = 3

export const Y_CB_CR_SUBSAMPLE_RATIO411: YCbCrSubsampleRatio = 4

export const Y_CB_CR_SUBSAMPLE_RATIO410: YCbCrSubsampleRatio = 5

export function (s: YCbCrSubsampleRatio).string() -> string {
    when s is {
        Y_CB_CR_SUBSAMPLE_RATIO444 => {
            return "YCbCrSubsampleRatio444"
        }
        Y_CB_CR_SUBSAMPLE_RATIO422 => {
            return "YCbCrSubsampleRatio422"
        }
        Y_CB_CR_SUBSAMPLE_RATIO420 => {
            return "YCbCrSubsampleRatio420"
        }
        Y_CB_CR_SUBSAMPLE_RATIO440 => {
            return "YCbCrSubsampleRatio440"
        }
        Y_CB_CR_SUBSAMPLE_RATIO411 => {
            return "YCbCrSubsampleRatio411"
        }
        Y_CB_CR_SUBSAMPLE_RATIO410 => {
            return "YCbCrSubsampleRatio410"
        }
    }
    return "YCbCrSubsampleRatioUnknown"
}

// YCbCr is an in-memory image of Y'CbCr colors. There is one Y sample per
// pixel, but each Cb and Cr sample can span one or more pixels.
// YStride is the Y slice index delta between vertically adjacent pixels.
// CStride is the Cb and Cr slice index delta between vertically adjacent pixels
// that map to separate chroma samples.
// It is not an absolute requirement, but YStride and Y.length() are typically
// multiples of 8, and:
// For 4:4:4, CStride == YStride/1 && Cb.length() == Cr.length() == Y.length()/1.
// For 4:2:2, CStride == YStride/2 && Cb.length() == Cr.length() == Y.length()/2.
// For 4:2:0, CStride == YStride/2 && Cb.length() == Cr.length() == Y.length()/4.
// For 4:4:0, CStride == YStride/1 && Cb.length() == Cr.length() == Y.length()/2.
// For 4:1:1, CStride == YStride/4 && Cb.length() == Cr.length() == Y.length()/4.
// For 4:1:0, CStride == YStride/4 && Cb.length() == Cr.length() == Y.length()/8.
export struct YCbCr {
    export y: [uint8],
    export cb: [uint8],
    export cr: [uint8],
    export y_stride: integer,
    export c_stride: integer,
    export subsample_ratio: YCbCrSubsampleRatio,
    export rect: Rectangle,
}

export function (p: &YCbCr).color_model() -> color::Model {
    return color::y_cb_cr_model
}

export function (p: &YCbCr).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &YCbCr).at(x: integer, y: integer) -> color::Color {
    return p.y_cb_cr_at(x, y)
}

export function (mutable p: &YCbCr).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let (r, g, b, a) = p.y_cb_cr_at(x, y).rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

export function (mutable p: &YCbCr).y_cb_cr_at(x: integer, y: integer) -> color::YCbCr {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::YCbCr {}
    }
    let yi = p.y_offset(x, y)
    let ci = p.c_offset(x, y)
    return color::YCbCr { y: p.y[yi], cb: p.cb[ci], cr: p.cr[ci] }
}

// YCbCr.y_offset returns the index of the first element of Y that corresponds to
// the pixel at (x, y).
export function (p: &YCbCr).y_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.y_stride + (x - p.rect.min.x)
}

// YCbCr.c_offset returns the index of the first element of Cb or Cr that corresponds
// to the pixel at (x, y).
export function (p: &YCbCr).c_offset(x: integer, y: integer) -> integer {
    when p.subsample_ratio is {
        Y_CB_CR_SUBSAMPLE_RATIO422 => {
            return (y - p.rect.min.y) * p.c_stride + (x / 2 - p.rect.min.x / 2)
        }
        Y_CB_CR_SUBSAMPLE_RATIO420 => {
            return (y / 2 - p.rect.min.y / 2) * p.c_stride + (x / 2 - p.rect.min.x / 2)
        }
        Y_CB_CR_SUBSAMPLE_RATIO440 => {
            return (y / 2 - p.rect.min.y / 2) * p.c_stride + (x - p.rect.min.x)
        }
        Y_CB_CR_SUBSAMPLE_RATIO411 => {
            return (y - p.rect.min.y) * p.c_stride + (x / 4 - p.rect.min.x / 4)
        }
        Y_CB_CR_SUBSAMPLE_RATIO410 => {
            return (y / 2 - p.rect.min.y / 2) * p.c_stride + (x / 4 - p.rect.min.x / 4)
        }
    }
    return (y - p.rect.min.y) * p.c_stride + (x - p.rect.min.x)
}

// YCbCr.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &YCbCr).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &YCbCr { subsample_ratio: p.subsample_ratio }
    }
    let yi = p.y_offset(r.min.x, r.min.y)
    let ci = p.c_offset(r.min.x, r.min.y)
    return &YCbCr {
        y: p.y[yi..],
        cb: p.cb[ci..],
        cr: p.cr[ci..],
        subsample_ratio: p.subsample_ratio,
        y_stride: p.y_stride,
        c_stride: p.c_stride,
        rect: r,
    }
}

export function (p: &YCbCr).opaque() -> boolean {
    return true
}

function y_cb_cr_size(r: Rectangle, subsample_ratio: YCbCrSubsampleRatio) -> (integer, integer, integer, integer) {
    let mutable w: integer = 0
    let mutable h: integer = 0
    let mutable cw: integer = 0
    let mutable ch: integer = 0
    (w, h) = (r.dx(), r.dy())
    when subsample_ratio is {
        Y_CB_CR_SUBSAMPLE_RATIO422 => {
            cw = (r.max.x + 1) / 2 - r.min.x / 2
            ch = h
        }
        Y_CB_CR_SUBSAMPLE_RATIO420 => {
            cw = (r.max.x + 1) / 2 - r.min.x / 2
            ch = (r.max.y + 1) / 2 - r.min.y / 2
        }
        Y_CB_CR_SUBSAMPLE_RATIO440 => {
            cw = w
            ch = (r.max.y + 1) / 2 - r.min.y / 2
        }
        Y_CB_CR_SUBSAMPLE_RATIO411 => {
            cw = (r.max.x + 3) / 4 - r.min.x / 4
            ch = h
        }
        Y_CB_CR_SUBSAMPLE_RATIO410 => {
            cw = (r.max.x + 3) / 4 - r.min.x / 4
            ch = (r.max.y + 1) / 2 - r.min.y / 2
        }
        _ => {
            cw = w
            ch = h
        }
    }
    return (w, h, cw, ch)
}

// new_y_cb_cr returns a new YCbCr image with the given bounds and subsample
// ratio.
export function new_y_cb_cr(r: Rectangle, subsample_ratio: YCbCrSubsampleRatio) -> &YCbCr {
    let (w, h, cw, ch) = y_cb_cr_size(r, subsample_ratio)
    let total_length = add2_non_neg(mul3_non_neg(1, w, h), mul3_non_neg(2, cw, ch))
    if total_length < 0 {
        panic("image: NewYCbCr Rectangle has huge or negative dimensions")
    }
    let i0 = w * h + 0 * cw * ch
    let i1 = w * h + 1 * cw * ch
    let i2 = w * h + 2 * cw * ch
    let b = ([byte])::with_length(i2)
    return &YCbCr {
        y: b[..<i0].clip(),
        cb: b[i0..<i1].clip(),
        cr: b[i1..<i2].clip(),
        subsample_ratio: subsample_ratio,
        y_stride: w,
        c_stride: cw,
        rect: r,
    }
}

// NYCbCrA is an in-memory image of non-alpha-premultiplied Y'CbCr-with-alpha
// colors. A and AStride are analogous to the Y and YStride fields of the
// embedded YCbCr.
export struct NYCbCrA {
    export y_cb_cr: YCbCr,
    export a: [uint8],
    export a_stride: integer,
}

export function (self_recv: &NYCbCrA).bounds() -> Rectangle {
    return self_recv.y_cb_cr.bounds()
}

export function (self_recv: &NYCbCrA).c_offset(x: integer, y: integer) -> integer {
    return self_recv.y_cb_cr.c_offset(x, y)
}

export function (self_recv: &NYCbCrA).y_cb_cr_at(x: integer, y: integer) -> color::YCbCr {
    return self_recv.y_cb_cr.y_cb_cr_at(x, y)
}

export function (self_recv: &NYCbCrA).y_offset(x: integer, y: integer) -> integer {
    return self_recv.y_cb_cr.y_offset(x, y)
}

export function (p: &NYCbCrA).color_model() -> color::Model {
    return color::ny_cb_cr_a_model
}

export function (mutable p: &NYCbCrA).at(x: integer, y: integer) -> color::Color {
    return p.ny_cb_cr_a_at(x, y)
}

export function (mutable p: &NYCbCrA).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let (r, g, b, a) = p.ny_cb_cr_a_at(x, y).rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

export function (mutable p: &NYCbCrA).ny_cb_cr_a_at(x: integer, y: integer) -> color::NYCbCrA {
    if not Point { x: x, y: y }.in(p.y_cb_cr.rect) {
        return color::NYCbCrA {}
    }
    let yi = p.y_cb_cr.y_offset(x, y)
    let ci = p.y_cb_cr.c_offset(x, y)
    let ai = p.a_offset(x, y)
    return color::NYCbCrA { y_cb_cr: color::YCbCr { y: p.y_cb_cr.y[yi], cb: p.y_cb_cr.cb[ci], cr: p.y_cb_cr.cr[ci] }, a: p.a[ai] }
}

// NYCbCrA.a_offset returns the index of the first element of A that corresponds to the
// pixel at (x, y).
export function (p: &NYCbCrA).a_offset(x: integer, y: integer) -> integer {
    return (y - p.y_cb_cr.rect.min.y) * p.a_stride + (x - p.y_cb_cr.rect.min.x)
}

// NYCbCrA.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &NYCbCrA).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.y_cb_cr.rect)
    if r.empty() {
        return &NYCbCrA { y_cb_cr: YCbCr { subsample_ratio: p.y_cb_cr.subsample_ratio } }
    }
    let yi = p.y_cb_cr.y_offset(r.min.x, r.min.y)
    let ci = p.y_cb_cr.c_offset(r.min.x, r.min.y)
    let ai = p.a_offset(r.min.x, r.min.y)
    return &NYCbCrA { y_cb_cr: YCbCr {
        y: p.y_cb_cr.y[yi..],
        cb: p.y_cb_cr.cb[ci..],
        cr: p.y_cb_cr.cr[ci..],
        subsample_ratio: p.y_cb_cr.subsample_ratio,
        y_stride: p.y_cb_cr.y_stride,
        c_stride: p.y_cb_cr.c_stride,
        rect: r,
    }, a: p.a[ai..], a_stride: p.a_stride }
}

// NYCbCrA.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &NYCbCrA).opaque() -> boolean {
    if p.y_cb_cr.rect.empty() {
        return true
    }
    let mutable i0 = 0
    let mutable i1 = p.y_cb_cr.rect.dx()
    {
        let mutable y = p.y_cb_cr.rect.min.y
        while y < p.y_cb_cr.rect.max.y {
            for a in p.a[i0..<i1] {
                if a != 0xff {
                    return false
                }
            }
            i0 += p.a_stride
            i1 += p.a_stride
            y += 1
        }
    }
    return true
}

// new_ny_cb_cr_a returns a new `NYCbCrA` image with the given bounds and subsample
// ratio.
export function new_ny_cb_cr_a(r: Rectangle, subsample_ratio: YCbCrSubsampleRatio) -> &NYCbCrA {
    let (w, h, cw, ch) = y_cb_cr_size(r, subsample_ratio)
    let total_length = add2_non_neg(mul3_non_neg(2, w, h), mul3_non_neg(2, cw, ch))
    if total_length < 0 {
        panic("image: NewNYCbCrA Rectangle has huge or negative dimension")
    }
    let i0 = 1 * w * h + 0 * cw * ch
    let i1 = 1 * w * h + 1 * cw * ch
    let i2 = 1 * w * h + 2 * cw * ch
    let i3 = 2 * w * h + 2 * cw * ch
    let b = ([byte])::with_length(i3)
    return &NYCbCrA { y_cb_cr: YCbCr {
        y: b[..<i0].clip(),
        cb: b[i0..<i1].clip(),
        cr: b[i1..<i2].clip(),
        subsample_ratio: subsample_ratio,
        y_stride: w,
        c_stride: cw,
        rect: r,
    }, a: b[i2..], a_stride: w }
}
