// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/draw/draw_test.go
module draw

import image
import image.color
import image.png
import os
import testing
import testing.quick

// SlowestRGBA is a draw.Image like image.RGBA, but it is a different type and
// therefore does not trigger the draw.go fastest code paths.
// Unlike slowerRGBA, it does not implement the draw.RGBA64Image interface.
struct SlowestRGBA {
    export pix: [uint8],
    export stride: integer,
    export rect: image::Rectangle,
}

export function (p: &SlowestRGBA).color_model() -> color::Model {
    return color::rgba_model
}

export function (p: &SlowestRGBA).bounds() -> image::Rectangle {
    return p.rect
}

export function (mutable p: &SlowestRGBA).at(x: integer, y: integer) -> color::Color {
    return p.rgba64_at(x, y)
}

export function (mutable p: &SlowestRGBA).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    if not image::Point { x: x, y: y }.in(p.rect) {
        return color::RGBA64 {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 4].clip()
    let r = s[0] as uint16
    let g = s[1] as uint16
    let b = s[2] as uint16
    let a = s[3] as uint16
    return color::RGBA64 { r: (r << 8) | r, g: (g << 8) | g, b: (b << 8) | b, a: (a << 8) | a }
}

export function (mutable p: &SlowestRGBA).set(x: integer, y: integer, c: color::Color) {
    if not image::Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::RGBA>(color::rgba_model.convert(c))
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c1.r
    s[1] = c1.g
    s[2] = c1.b
    s[3] = c1.a
}

export function (p: &SlowestRGBA).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 4
}

function convert_to_slowest_rgba(m: image::Image) -> &SlowestRGBA {
    {
        let (rgba, ok) = try_as<&image::RGBA>(m)
        if ok {
            return &SlowestRGBA { pix: (nil as [byte]).extend(rgba.pix), stride: rgba.stride, rect: rgba.rect }
        }
    }
    let mutable rgba = image::new_rgba(m.bounds())
    draw(rgba, rgba.bounds(), m, m.bounds().min, SRC)
    return &SlowestRGBA { pix: rgba.pix, stride: rgba.stride, rect: rgba.rect }
}

function init() {
    let p: any = nil as &SlowestRGBA
    {
        let (_, ok) = try_as<RGBA64Image>(p)
        if ok {
            panic("slowestRGBA should not be an RGBA64Image")
        }
    }
}

// SlowerRGBA is a draw.Image like image.RGBA but it is a different type and
// therefore does not trigger the draw.go fastest code paths.
// Unlike slowestRGBA, it still implements the draw.RGBA64Image interface.
struct SlowerRGBA {
    export pix: [uint8],
    export stride: integer,
    export rect: image::Rectangle,
}

export function (p: &SlowerRGBA).color_model() -> color::Model {
    return color::rgba_model
}

export function (p: &SlowerRGBA).bounds() -> image::Rectangle {
    return p.rect
}

export function (mutable p: &SlowerRGBA).at(x: integer, y: integer) -> color::Color {
    return p.rgba64_at(x, y)
}

export function (mutable p: &SlowerRGBA).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    if not image::Point { x: x, y: y }.in(p.rect) {
        return color::RGBA64 {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 4].clip()
    let r = s[0] as uint16
    let g = s[1] as uint16
    let b = s[2] as uint16
    let a = s[3] as uint16
    return color::RGBA64 { r: (r << 8) | r, g: (g << 8) | g, b: (b << 8) | b, a: (a << 8) | a }
}

export function (mutable p: &SlowerRGBA).set(x: integer, y: integer, c: color::Color) {
    if not image::Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::RGBA>(color::rgba_model.convert(c))
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c1.r
    s[1] = c1.g
    s[2] = c1.b
    s[3] = c1.a
}

export function (mutable p: &SlowerRGBA).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not image::Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = (c.r >> 8) as uint8
    s[1] = (c.g >> 8) as uint8
    s[2] = (c.b >> 8) as uint8
    s[3] = (c.a >> 8) as uint8
}

export function (p: &SlowerRGBA).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 4
}

function convert_to_slower_rgba(m: image::Image) -> &SlowerRGBA {
    {
        let (rgba, ok) = try_as<&image::RGBA>(m)
        if ok {
            return &SlowerRGBA { pix: (nil as [byte]).extend(rgba.pix), stride: rgba.stride, rect: rgba.rect }
        }
    }
    let mutable rgba = image::new_rgba(m.bounds())
    draw(rgba, rgba.bounds(), m, m.bounds().min, SRC)
    return &SlowerRGBA { pix: rgba.pix, stride: rgba.stride, rect: rgba.rect }
}

function init() {
    let p: any = nil as &SlowerRGBA
    {
        let (_, ok) = try_as<RGBA64Image>(p)
        if not ok {
            panic("slowerRGBA should be an RGBA64Image")
        }
    }
}

function eq(c0: color::Color, c1: color::Color) -> boolean {
    let (r0, g0, b0, a0) = c0.rgba()
    let (r1, g1, b1, a1) = c1.rgba()
    return r0 == r1 and g0 == g1 and b0 == b1 and a0 == a1
}

function fill_blue(alpha: integer) -> image::Image {
    return image::new_uniform(color::RGBA { r: 0, g: 0, b: alpha as uint8, a: alpha as uint8 })
}

function fill_alpha(alpha: integer) -> image::Image {
    return image::new_uniform(color::Alpha { a: alpha as uint8 })
}

function vgrad_green(alpha: integer) -> image::Image {
    let mutable m = image::new_rgba(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::RGBA { r: 0, g: (y * alpha / 15) as uint8, b: 0, a: alpha as uint8 })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function vgrad_alpha(alpha: integer) -> image::Image {
    let mutable m = image::new_alpha(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::Alpha { a: (y * alpha / 15) as uint8 })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function vgrad_green_nrgba(alpha: integer) -> image::Image {
    let mutable m = image::new_nrgba(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::RGBA { r: 0, g: (y * 0x11) as uint8, b: 0, a: alpha as uint8 })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function vgrad_cr() -> image::Image {
    let mutable m = &image::YCbCr {
        y: ([byte])::with_length(16 * 16),
        cb: ([byte])::with_length(16 * 16),
        cr: ([byte])::with_length(16 * 16),
        y_stride: 16,
        c_stride: 16,
        subsample_ratio: image::Y_CB_CR_SUBSAMPLE_RATIO444,
        rect: image::rect(0, 0, 16, 16),
    }
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.cr[y * m.c_stride + x] = (y * 0x11) as uint8
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function vgrad_gray() -> image::Image {
    let mutable m = image::new_gray(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::Gray { y: (y * 0x11) as uint8 })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function vgrad_magenta() -> image::Image {
    let mutable m = image::new_cmyk(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::CMYK { c: 0, m: (y * 0x11) as uint8, y: 0, k: 0x3f })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function hgrad_red(alpha: integer) -> Image {
    let mutable m = image::new_rgba(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::RGBA { r: (x * alpha / 15) as uint8, g: 0, b: 0, a: alpha as uint8 })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

function grad_yellow(alpha: integer) -> Image {
    let mutable m = image::new_rgba(image::rect(0, 0, 16, 16))
    {
        let mutable y = 0
        while y < 16 {
            {
                let mutable x = 0
                while x < 16 {
                    m.set(x, y, color::RGBA { r: (x * alpha / 15) as uint8, g: (y * alpha / 15) as uint8, b: 0, a: alpha as uint8 })
                    x += 1
                }
            }
            y += 1
        }
    }
    return m
}

struct DrawTest {
    desc: string,
    src: image::Image,
    mask: image::Image,
    op: Op,
    expected: color::Color,
}

let draw_tests: [DrawTest] = [DrawTest {
    desc: "nop",
    src: vgrad_green(255),
    mask: fill_alpha(0),
    op: OVER,
    expected: color::RGBA { r: 136, g: 0, b: 0, a: 255 },
}, DrawTest {
    desc: "clear",
    src: vgrad_green(255),
    mask: fill_alpha(0),
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 0, a: 0 },
}, DrawTest {
    desc: "fill",
    src: fill_blue(90),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 88, g: 0, b: 90, a: 255 },
}, DrawTest {
    desc: "fillSrc",
    src: fill_blue(90),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 90, a: 90 },
}, DrawTest {
    desc: "fillAlpha",
    src: fill_blue(90),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 100, g: 0, b: 68, a: 255 },
}, DrawTest {
    desc: "fillAlphaSrc",
    src: fill_blue(90),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 68, a: 68 },
}, DrawTest {
    desc: "fillNil",
    src: fill_blue(90),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 88, g: 0, b: 90, a: 255 },
}, DrawTest {
    desc: "fillNilSrc",
    src: fill_blue(90),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 90, a: 90 },
}, DrawTest {
    desc: "copy",
    src: vgrad_green(90),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 88, g: 48, b: 0, a: 255 },
}, DrawTest {
    desc: "copySrc",
    src: vgrad_green(90),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 0, g: 48, b: 0, a: 90 },
}, DrawTest {
    desc: "copyAlpha",
    src: vgrad_green(90),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 100, g: 36, b: 0, a: 255 },
}, DrawTest {
    desc: "copyAlphaSrc",
    src: vgrad_green(90),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 0, g: 36, b: 0, a: 68 },
}, DrawTest {
    desc: "copyNil",
    src: vgrad_green(90),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 88, g: 48, b: 0, a: 255 },
}, DrawTest {
    desc: "copyNilSrc",
    src: vgrad_green(90),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 0, g: 48, b: 0, a: 90 },
}, DrawTest {
    desc: "nrgba",
    src: vgrad_green_nrgba(90),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 88, g: 46, b: 0, a: 255 },
}, DrawTest {
    desc: "nrgbaSrc",
    src: vgrad_green_nrgba(90),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 0, g: 46, b: 0, a: 90 },
}, DrawTest {
    desc: "nrgbaAlpha",
    src: vgrad_green_nrgba(90),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 100, g: 34, b: 0, a: 255 },
}, DrawTest {
    desc: "nrgbaAlphaSrc",
    src: vgrad_green_nrgba(90),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 0, g: 34, b: 0, a: 68 },
}, DrawTest {
    desc: "nrgbaNil",
    src: vgrad_green_nrgba(90),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 88, g: 46, b: 0, a: 255 },
}, DrawTest {
    desc: "nrgbaNilSrc",
    src: vgrad_green_nrgba(90),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 0, g: 46, b: 0, a: 90 },
}, DrawTest {
    desc: "ycbcr",
    src: vgrad_cr(),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 11, g: 38, b: 0, a: 255 },
}, DrawTest {
    desc: "ycbcrSrc",
    src: vgrad_cr(),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 11, g: 38, b: 0, a: 255 },
}, DrawTest {
    desc: "ycbcrAlpha",
    src: vgrad_cr(),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 42, g: 28, b: 0, a: 255 },
}, DrawTest {
    desc: "ycbcrAlphaSrc",
    src: vgrad_cr(),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 8, g: 28, b: 0, a: 192 },
}, DrawTest {
    desc: "ycbcrNil",
    src: vgrad_cr(),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 11, g: 38, b: 0, a: 255 },
}, DrawTest {
    desc: "ycbcrNilSrc",
    src: vgrad_cr(),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 11, g: 38, b: 0, a: 255 },
}, DrawTest {
    desc: "gray",
    src: vgrad_gray(),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "graySrc",
    src: vgrad_gray(),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "grayAlpha",
    src: vgrad_gray(),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 136, g: 102, b: 102, a: 255 },
}, DrawTest {
    desc: "grayAlphaSrc",
    src: vgrad_gray(),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 102, g: 102, b: 102, a: 192 },
}, DrawTest {
    desc: "grayNil",
    src: vgrad_gray(),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "grayNilSrc",
    src: vgrad_gray(),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "graySlower",
    src: convert_to_slower_rgba(vgrad_gray()),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "graySrcSlower",
    src: convert_to_slower_rgba(vgrad_gray()),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "grayAlphaSlower",
    src: convert_to_slower_rgba(vgrad_gray()),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 136, g: 102, b: 102, a: 255 },
}, DrawTest {
    desc: "grayAlphaSrcSlower",
    src: convert_to_slower_rgba(vgrad_gray()),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 102, g: 102, b: 102, a: 192 },
}, DrawTest {
    desc: "grayNilSlower",
    src: convert_to_slower_rgba(vgrad_gray()),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "grayNilSrcSlower",
    src: convert_to_slower_rgba(vgrad_gray()),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "graySlowest",
    src: convert_to_slowest_rgba(vgrad_gray()),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "graySrcSlowest",
    src: convert_to_slowest_rgba(vgrad_gray()),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "grayAlphaSlowest",
    src: convert_to_slowest_rgba(vgrad_gray()),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 136, g: 102, b: 102, a: 255 },
}, DrawTest {
    desc: "grayAlphaSrcSlowest",
    src: convert_to_slowest_rgba(vgrad_gray()),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 102, g: 102, b: 102, a: 192 },
}, DrawTest {
    desc: "grayNilSlowest",
    src: convert_to_slowest_rgba(vgrad_gray()),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "grayNilSrcSlowest",
    src: convert_to_slowest_rgba(vgrad_gray()),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 136, g: 136, b: 136, a: 255 },
}, DrawTest {
    desc: "cmyk",
    src: vgrad_magenta(),
    mask: fill_alpha(255),
    op: OVER,
    expected: color::RGBA { r: 192, g: 89, b: 192, a: 255 },
}, DrawTest {
    desc: "cmykSrc",
    src: vgrad_magenta(),
    mask: fill_alpha(255),
    op: SRC,
    expected: color::RGBA { r: 192, g: 89, b: 192, a: 255 },
}, DrawTest {
    desc: "cmykAlpha",
    src: vgrad_magenta(),
    mask: fill_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 178, g: 67, b: 145, a: 255 },
}, DrawTest {
    desc: "cmykAlphaSrc",
    src: vgrad_magenta(),
    mask: fill_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 145, g: 67, b: 145, a: 192 },
}, DrawTest {
    desc: "cmykNil",
    src: vgrad_magenta(),
    mask: nil,
    op: OVER,
    expected: color::RGBA { r: 192, g: 89, b: 192, a: 255 },
}, DrawTest {
    desc: "cmykNilSrc",
    src: vgrad_magenta(),
    mask: nil,
    op: SRC,
    expected: color::RGBA { r: 192, g: 89, b: 192, a: 255 },
}, DrawTest {
    desc: "generic",
    src: fill_blue(255),
    mask: vgrad_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 81, g: 0, b: 102, a: 255 },
}, DrawTest {
    desc: "genericSrc",
    src: fill_blue(255),
    mask: vgrad_alpha(192),
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 102, a: 102 },
}, DrawTest {
    desc: "genericSlower",
    src: fill_blue(255),
    mask: convert_to_slower_rgba(vgrad_alpha(192)),
    op: OVER,
    expected: color::RGBA { r: 81, g: 0, b: 102, a: 255 },
}, DrawTest {
    desc: "genericSrcSlower",
    src: fill_blue(255),
    mask: convert_to_slower_rgba(vgrad_alpha(192)),
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 102, a: 102 },
}, DrawTest {
    desc: "genericSlowest",
    src: fill_blue(255),
    mask: convert_to_slowest_rgba(vgrad_alpha(192)),
    op: OVER,
    expected: color::RGBA { r: 81, g: 0, b: 102, a: 255 },
}, DrawTest {
    desc: "genericSrcSlowest",
    src: fill_blue(255),
    mask: convert_to_slowest_rgba(vgrad_alpha(192)),
    op: SRC,
    expected: color::RGBA { r: 0, g: 0, b: 102, a: 102 },
}, DrawTest {
    desc: "rgbaVariableMaskOver",
    src: vgrad_green(90),
    mask: vgrad_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 117, g: 19, b: 0, a: 255 },
}, DrawTest {
    desc: "grayVariableMaskOver",
    src: vgrad_gray(),
    mask: vgrad_alpha(192),
    op: OVER,
    expected: color::RGBA { r: 136, g: 54, b: 54, a: 255 },
}]

function make_golden(dst: image::Image, r: image::Rectangle, src: image::Image, sp: image::Point, mask: image::Image, mp: image::Point, op: Op) -> image::Image {
    let b = dst.bounds()
    let sb = src.bounds()
    let mutable mb = image::rect(-1e9, -1e9, 1e9, 1e9)
    if mask != nil {
        mb = mask.bounds()
    }
    let mutable golden = image::new_rgba(image::rect(0, 0, b.max.x, b.max.y))
    {
        let mutable y = r.min.y
        while y < r.max.y {
            let sy = y + sp.y - r.min.y
            let my = y + mp.y - r.min.y
            {
                let mutable x = r.min.x
                while x < r.max.x {
                    if not image::pt(x, y).in(b) {
                        x += 1
                        continue
                    }
                    let sx = x + sp.x - r.min.x
                    if not image::pt(sx, sy).in(sb) {
                        x += 1
                        continue
                    }
                    let mx = x + mp.x - r.min.x
                    if not image::pt(mx, my).in(mb) {
                        x += 1
                        continue
                    }
                    const M = (1 << 16) - 1
                    let mutable dr: uint32 = 0
                    let mutable dg: uint32 = 0
                    let mutable db: uint32 = 0
                    let mutable da: uint32 = 0
                    if op == OVER {
                        (dr, dg, db, da) = dst.at(x, y).rgba()
                    }
                    let (sr, sg, sb, sa) = src.at(sx, sy).rgba()
                    let mutable ma = M as uint32
                    if mask != nil {
                        (_, _, _, ma) = mask.at(mx, my).rgba()
                    }
                    let a = M - sa * ma / M
                    golden.set(x, y, color::RGBA64 {
                        r: ((dr * a + sr * ma) / M) as uint16,
                        g: ((dg * a + sg * ma) / M) as uint16,
                        b: ((db * a + sb * ma) / M) as uint16,
                        a: ((da * a + sa * ma) / M) as uint16,
                    })
                    x += 1
                }
            }
            y += 1
        }
    }
    return golden.sub_image(b)
}

export function test_draw(mutable t: &testing::T) {
    let rr: [image::Rectangle] = [
        image::rect(0, 0, 0, 0), image::rect(0, 0, 16, 16), image::rect(3, 5, 12, 10),
        image::rect(0, 0, 9, 9), image::rect(8, 8, 16, 16), image::rect(8, 0, 9, 16),
        image::rect(0, 8, 16, 9), image::rect(8, 8, 9, 9), image::rect(8, 8, 8, 8)
    ]
    for r in rr {
        label 'loop:
        for test in draw_tests {
            {
                let mutable i = 0
                while i < 3 {
                    let mutable dst = assert_as<Image>((assert_as<&image::RGBA>(hgrad_red(255))).sub_image(r))
                    when i is {
                        1 => {
                            dst = convert_to_slower_rgba(dst)
                        }
                        2 => {
                            dst = convert_to_slowest_rgba(dst)
                        }
                    }
                    let golden = make_golden(dst, image::rect(0, 0, 16, 16), test.src, image::Point {}, test.mask, image::Point {}, test.op)
                    let b = dst.bounds()
                    if not b.eq(golden.bounds()) {
                        t.common.errorf("draw %v %s on %T: bounds %v versus %v", r, test.desc, dst, dst.bounds(), golden.bounds())
                        i += 1
                        continue
                    }
                    draw_mask(dst, image::rect(0, 0, 16, 16), test.src, image::Point {}, test.mask, image::Point {}, test.op)
                    if image::pt(8, 8).in(r) {
                        if not eq(dst.at(8, 8), test.expected) {
                            t.common.errorf("draw %v %s on %T: at (8, 8) %v versus %v", r, test.desc, dst, dst.at(8, 8), test.expected)
                            i += 1
                            continue
                        }
                    }
                    {
                        let mutable y = b.min.y
                        while y < b.max.y {
                            {
                                let mutable x = b.min.x
                                while x < b.max.x {
                                    if not eq(dst.at(x, y), golden.at(x, y)) {
                                        t.common.errorf("draw %v %s on %T: at (%d, %d), %v versus golden %v", r, test.desc, dst, x, y, dst.at(x, y), golden.at(x, y))
                                        continue 'loop
                                    }
                                    x += 1
                                }
                            }
                            y += 1
                        }
                    }
                    i += 1
                }
            }
        }
    }
}

export function test_draw_overlap(mutable t: &testing::T) {
    for op in [OVER, SRC] {
        {
            let mutable yoff = -2
            while yoff <= 2 {
                label 'loop:
                let mutable xoff = -2
                while xoff <= 2 {
                    let mutable m = assert_as<&image::RGBA>(grad_yellow(127))
                    let mutable dst = assert_as<&image::RGBA>(m.sub_image(image::rect(5, 5, 10, 10)))
                    let mutable src = assert_as<&image::RGBA>(m.sub_image(image::rect(5 + xoff, 5 + yoff, 10 + xoff, 10 + yoff)))
                    let b = dst.bounds()
                    let golden = make_golden(dst, b, src, src.bounds().min, nil, image::Point {}, op)
                    if not b.eq(golden.bounds()) {
                        t.common.errorf("drawOverlap xoff=%d,yoff=%d: bounds %v versus %v", xoff, yoff, dst.bounds(), golden.bounds())
                        xoff += 1
                        continue
                    }
                    draw_mask(dst, b, src, src.bounds().min, nil, image::Point {}, op)
                    {
                        let mutable y = b.min.y
                        while y < b.max.y {
                            {
                                let mutable x = b.min.x
                                while x < b.max.x {
                                    if not eq(dst.at(x, y), golden.at(x, y)) {
                                        t.common.errorf("drawOverlap xoff=%d,yoff=%d: at (%d, %d), %v versus golden %v", xoff, yoff, x, y, dst.at(x, y), golden.at(x, y))
                                        continue 'loop
                                    }
                                    x += 1
                                }
                            }
                            y += 1
                        }
                    }
                    xoff += 1
                }
                yoff += 1
            }
        }
    }
}

// test_non_zero_src_pt checks drawing with a non-zero src point parameter.
export function test_non_zero_src_pt(mutable t: &testing::T) {
    let mutable a = image::new_rgba(image::rect(0, 0, 1, 1))
    let mutable b = image::new_rgba(image::rect(0, 0, 2, 2))
    b.set(0, 0, color::RGBA { r: 0, g: 0, b: 0, a: 5 })
    b.set(1, 0, color::RGBA { r: 0, g: 0, b: 5, a: 5 })
    b.set(0, 1, color::RGBA { r: 0, g: 5, b: 0, a: 5 })
    b.set(1, 1, color::RGBA { r: 5, g: 0, b: 0, a: 5 })
    draw(a, image::rect(0, 0, 1, 1), b, image::pt(1, 1), OVER)
    if not eq(color::RGBA { r: 5, g: 0, b: 0, a: 5 }, a.at(0, 0)) {
        t.common.errorf("non-zero src pt: want %v got %v", color::RGBA { r: 5, g: 0, b: 0, a: 5 }, a.at(0, 0))
    }
}

export function test_fill(mutable t: &testing::T) {
    let rr: [image::Rectangle] = [
        image::rect(0, 0, 0, 0), image::rect(0, 0, 40, 30), image::rect(10, 0, 40, 30),
        image::rect(0, 20, 40, 30), image::rect(10, 20, 40, 30), image::rect(10, 20, 15, 25),
        image::rect(10, 0, 35, 30), image::rect(0, 15, 40, 16), image::rect(24, 24, 25, 25),
        image::rect(23, 23, 26, 26), image::rect(22, 22, 27, 27), image::rect(21, 21, 28, 28),
        image::rect(20, 20, 29, 29)
    ]
    for r in rr {
        let mutable m = assert_as<&image::RGBA>(image::new_rgba(image::rect(0, 0, 40, 30)).sub_image(r))
        let b = m.bounds()
        let mutable c = color::RGBA { r: 11, g: 0, b: 0, a: 255 }
        let mutable src = &image::Uniform { c: c }
        let check = function(desc: string) {
            {
                let mutable y = b.min.y
                while y < b.max.y {
                    {
                        let mutable x = b.min.x
                        while x < b.max.x {
                            if not eq(c, m.at(x, y)) {
                                t.common.errorf("%s fill: at (%d, %d), sub-image bounds=%v: want %v got %v", desc, x, y, r, c, m.at(x, y))
                                return
                            }
                            x += 1
                        }
                    }
                    y += 1
                }
            }
        }
        {
            let mutable y = b.min.y
            while y < b.max.y {
                {
                    let mutable x = b.min.x
                    while x < b.max.x {
                        draw_mask(m, image::rect(x, y, x + 1, y + 1), src, image::Point {}, nil, image::Point {}, SRC)
                        x += 1
                    }
                }
                y += 1
            }
        }
        check("pixel")
        c = color::RGBA { r: 0, g: 22, b: 0, a: 255 }
        src = &image::Uniform { c: c }
        {
            let mutable y = b.min.y
            while y < b.max.y {
                draw_mask(m, image::rect(b.min.x, y, b.max.x, y + 1), src, image::Point {}, nil, image::Point {}, SRC)
                y += 1
            }
        }
        check("row")
        c = color::RGBA { r: 0, g: 0, b: 33, a: 255 }
        src = &image::Uniform { c: c }
        {
            let mutable x = b.min.x
            while x < b.max.x {
                draw_mask(m, image::rect(x, b.min.y, x + 1, b.max.y), src, image::Point {}, nil, image::Point {}, SRC)
                x += 1
            }
        }
        check("column")
        c = color::RGBA { r: 44, g: 55, b: 66, a: 77 }
        src = &image::Uniform { c: c }
        draw_mask(m, b, src, image::Point {}, nil, image::Point {}, SRC)
        check("whole")
    }
}

export function test_draw_src_nonpremultiplied(mutable t: &testing::T) {
    let opaque_gray = color::NRGBA { r: 0x99, g: 0x99, b: 0x99, a: 0xff }
    let transparent_blue = color::NRGBA { r: 0x00, g: 0x00, b: 0xff, a: 0x00 }
    let transparent_green = color::NRGBA { r: 0x00, g: 0xff, b: 0x00, a: 0x00 }
    let transparent_red = color::NRGBA { r: 0xff, g: 0x00, b: 0x00, a: 0x00 }
    let opaque_gray64 = color::NRGBA64 { r: 0x9999, g: 0x9999, b: 0x9999, a: 0xffff }
    let transparent_purple64 = color::NRGBA64 { r: 0xfedc, g: 0x0000, b: 0x7654, a: 0x0000 }
    {
        let mutable dst = image::new_nrgba(image::rect(0, 10, 3, 11))
        dst.set_nrgba(0, 10, opaque_gray)
        let mutable src = image::new_nrgba(image::rect(1, 20, 4, 21))
        src.set_nrgba(1, 20, transparent_blue)
        src.set_nrgba(2, 20, transparent_green)
        src.set_nrgba(3, 20, transparent_red)
        let dr = image::rect(1, 10, 3, 11)
        draw(dst, dr, src, image::Point { x: 1, y: 20 }, SRC)
        {
            let got = dst.at(0, 10)
            let want = opaque_gray
            if got != want {
                t.common.errorf("At(0, 10):\ngot  %#v\nwant %#v", got, want)
            }
        }
        {
            let got = dst.at(1, 10)
            let want = transparent_blue
            if got != want {
                t.common.errorf("At(1, 10):\ngot  %#v\nwant %#v", got, want)
            }
        }
        {
            let got = dst.at(2, 10)
            let want = transparent_green
            if got != want {
                t.common.errorf("At(2, 10):\ngot  %#v\nwant %#v", got, want)
            }
        }
    }
    {
        let mutable dst = image::new_nrgba64(image::rect(0, 0, 1, 1))
        dst.set_nrgba64(0, 0, opaque_gray64)
        let mutable src = image::new_nrgba64(image::rect(0, 0, 1, 1))
        src.set_nrgba64(0, 0, transparent_purple64)
        draw(dst, dst.bounds(), src, image::Point { x: 0, y: 0 }, SRC)
        {
            let got = dst.at(0, 0)
            let want = transparent_purple64
            if got != want {
                t.common.errorf("At(0, 0):\ngot  %#v\nwant %#v", got, want)
            }
        }
    }
}

// test_floyd_steinberg_checkerboard tests that the result of Floyd-Steinberg
// error diffusion of a uniform 50% gray source image with a black-and-white
// palette is a checkerboard pattern.
export function test_floyd_steinberg_checkerboard(mutable t: &testing::T) {
    let b = image::rect(0, 0, 640, 480)
    let src = &image::Uniform { c: color::Gray16 { y: 0x7fff } }
    let mutable dst = image::new_paletted(b, [color::black, color::white])
    floyd_steinberg.draw(dst, b, src, image::Point {})
    let mutable n_err = 0
    {
        let mutable y = b.min.y
        while y < b.max.y {
            {
                let mutable x = b.min.x
                while x < b.max.x {
                    let got = dst.pix[dst.pix_offset(x, y)]
                    let want = ((x + y) as uint8) % 2
                    if got != want {
                        t.common.errorf("at (%d, %d): got %d, want %d", x, y, got, want)
                        {
                            n_err += 1
                            if n_err == 10 {
                                t.common.fatal("there may be more errors")
                            }
                        }
                    }
                    x += 1
                }
            }
            y += 1
        }
    }
}

// EmbeddedPaletted is an Image that behaves like an *image.Paletted but whose
// type is not *image.Paletted.
struct EmbeddedPaletted {
    export paletted: &image::Paletted,
}

export function (self_recv: EmbeddedPaletted).at(x: integer, y: integer) -> color::Color {
    return self_recv.paletted.at(x, y)
}

export function (self_recv: EmbeddedPaletted).bounds() -> image::Rectangle {
    return self_recv.paletted.bounds()
}

export function (self_recv: EmbeddedPaletted).color_index_at(x: integer, y: integer) -> byte {
    return self_recv.paletted.color_index_at(x, y)
}

export function (self_recv: EmbeddedPaletted).color_model() -> color::Model {
    return self_recv.paletted.color_model()
}

export function (self_recv: EmbeddedPaletted).opaque() -> boolean {
    return self_recv.paletted.opaque()
}

export function (self_recv: EmbeddedPaletted).pix_offset(x: integer, y: integer) -> integer {
    return self_recv.paletted.pix_offset(x, y)
}

export function (self_recv: EmbeddedPaletted).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    return self_recv.paletted.rgba64_at(x, y)
}

export function (self_recv: EmbeddedPaletted).set(x: integer, y: integer, c: color::Color) {
    self_recv.paletted.set(x, y, c)
}

export function (self_recv: EmbeddedPaletted).set_color_index(x: integer, y: integer, index: byte) {
    self_recv.paletted.set_color_index(x, y, index)
}

export function (self_recv: EmbeddedPaletted).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    self_recv.paletted.set_rgba64(x, y, c)
}

export function (self_recv: EmbeddedPaletted).sub_image(r: image::Rectangle) -> image::Image {
    return self_recv.paletted.sub_image(r)
}

// test_paletted tests that the drawPaletted function behaves the same
// regardless of whether dst is an *image.Paletted.
export function test_paletted(mutable t: &testing::T) {
    let (mutable f, mutable err) = os::open("../testdata/video-001.png")
    if err != nil {
        t.common.fatalf("open: %v", err)
    }
    defer f.close()
    let mutable video001: image::Image = nil
    (video001, err) = png::decode(f)
    if err != nil {
        t.common.fatalf("decode: %v", err)
    }
    let b = video001.bounds()
    let cga_palette: color::Palette = [color::RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0xff }, color::RGBA { r: 0x55, g: 0xff, b: 0xff, a: 0xff }, color::RGBA { r: 0xff, g: 0x55, b: 0xff, a: 0xff }, color::RGBA { r: 0xff, g: 0xff, b: 0xff, a: 0xff }]
    let drawers = { "src": SRC, "floyd-steinberg": floyd_steinberg }
    let sources = { "uniform": &image::Uniform { c: color::RGBA { r: 0xff, g: 0x7f, b: 0xff, a: 0xff } }, "video001": video001 }
    for (d_name, d) in drawers {
        label 'loop:
        for (s_name, src) in sources {
            let mutable dst0 = image::new_paletted(b, cga_palette)
            let mutable dst1 = image::new_paletted(b, cga_palette)
            d.draw(dst0, b, src, image::Point {})
            d.draw(EmbeddedPaletted { paletted: dst1 }, b, src, image::Point {})
            {
                let mutable y = b.min.y
                while y < b.max.y {
                    {
                        let mutable x = b.min.x
                        while x < b.max.x {
                            if not eq(dst0.at(x, y), dst1.at(x, y)) {
                                t.common.errorf("%s / %s: at (%d, %d), %v versus %v", d_name, s_name, x, y, dst0.at(x, y), dst1.at(x, y))
                                continue 'loop
                            }
                            x += 1
                        }
                    }
                    y += 1
                }
            }
        }
    }
}

export function test_sq_diff(mutable t: &testing::T) {
    let orig = function(x: int32, y: int32) -> uint32 {
        let mutable d: uint32 = 0
        if x > y {
            d = (x - y) as uint32
        } else {
            d = (y - x) as uint32
        }
        return (d * d) >> 2
    }
    let test_cases: [int32] = [
        0, 1, 2, 0x0fffd, 0x0fffe, 0x0ffff, 0x10000, 0x10001, 0x10002, 0x7ffffffd, 0x7ffffffe,
        0x7fffffff, -0x7ffffffd, -0x7ffffffe, -0x80000000
    ]
    for x in test_cases {
        for y in test_cases {
            {
                let got = sq_diff(x, y)
                let want = orig(x, y)
                if got != want {
                    t.common.fatalf("sqDiff(%#x, %#x): got %d, want %d", x, y, got, want)
                }
            }
        }
    }
    {
        let err = quick::check_equal(orig, sq_diff, &quick::Config { max_count_scale: 10 })
        if err != nil {
            t.common.fatal(err)
        }
    }
}
