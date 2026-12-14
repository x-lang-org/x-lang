// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package color implements a basic color library.

// Translated from go1.27.5 src/image/color/color.go
module color

// Color can convert itself to alpha-premultiplied 16-bits per channel RGBA.
// The conversion may be lossy.
export interface Color {
    function rgba() -> (uint32, uint32, uint32, uint32)
}

// RGBA represents a traditional 32-bit alpha-premultiplied color, having 8
// bits for each of red, green, blue and alpha.
// An alpha-premultiplied color component C has been scaled by alpha (A), so
// has valid values 0 <= C <= A.
export struct RGBA {
    export r: uint8,
    export g: uint8,
    export b: uint8,
    export a: uint8,
}

export function (c: RGBA).rgba() -> (uint32, uint32, uint32, uint32) {
    let mutable r: uint32 = 0
    let mutable g: uint32 = 0
    let mutable b: uint32 = 0
    let mutable a: uint32 = 0
    r = c.r as uint32
    r |= r << 8
    g = c.g as uint32
    g |= g << 8
    b = c.b as uint32
    b |= b << 8
    a = c.a as uint32
    a |= a << 8
    return (r, g, b, a)
}

// RGBA64 represents a 64-bit alpha-premultiplied color, having 16 bits for
// each of red, green, blue and alpha.
// An alpha-premultiplied color component C has been scaled by alpha (A), so
// has valid values 0 <= C <= A.
export struct RGBA64 {
    export r: uint16,
    export g: uint16,
    export b: uint16,
    export a: uint16,
}

export function (c: RGBA64).rgba() -> (uint32, uint32, uint32, uint32) {
    return (c.r as uint32, c.g as uint32, c.b as uint32, c.a as uint32)
}

// NRGBA represents a non-alpha-premultiplied 32-bit color.
export struct NRGBA {
    export r: uint8,
    export g: uint8,
    export b: uint8,
    export a: uint8,
}

export function (c: NRGBA).rgba() -> (uint32, uint32, uint32, uint32) {
    let mutable r: uint32 = 0
    let mutable g: uint32 = 0
    let mutable b: uint32 = 0
    let mutable a: uint32 = 0
    r = c.r as uint32
    r |= r << 8
    r *= c.a as uint32
    r /= 0xff
    g = c.g as uint32
    g |= g << 8
    g *= c.a as uint32
    g /= 0xff
    b = c.b as uint32
    b |= b << 8
    b *= c.a as uint32
    b /= 0xff
    a = c.a as uint32
    a |= a << 8
    return (r, g, b, a)
}

// NRGBA64 represents a non-alpha-premultiplied 64-bit color,
// having 16 bits for each of red, green, blue and alpha.
export struct NRGBA64 {
    export r: uint16,
    export g: uint16,
    export b: uint16,
    export a: uint16,
}

export function (c: NRGBA64).rgba() -> (uint32, uint32, uint32, uint32) {
    let mutable r: uint32 = 0
    let mutable g: uint32 = 0
    let mutable b: uint32 = 0
    let mutable a: uint32 = 0
    r = c.r as uint32
    r *= c.a as uint32
    r /= 0xffff
    g = c.g as uint32
    g *= c.a as uint32
    g /= 0xffff
    b = c.b as uint32
    b *= c.a as uint32
    b /= 0xffff
    a = c.a as uint32
    return (r, g, b, a)
}

// Alpha represents an 8-bit alpha color.
export struct Alpha {
    export a: uint8,
}

export function (c: Alpha).rgba() -> (uint32, uint32, uint32, uint32) {
    let mutable a: uint32 = 0
    a = c.a as uint32
    a |= a << 8
    return (a, a, a, a)
}

// Alpha16 represents a 16-bit alpha color.
export struct Alpha16 {
    export a: uint16,
}

export function (c: Alpha16).rgba() -> (uint32, uint32, uint32, uint32) {
    let mutable a: uint32 = 0
    a = c.a as uint32
    return (a, a, a, a)
}

// Gray represents an 8-bit grayscale color.
export struct Gray {
    export y: uint8,
}

export function (c: Gray).rgba() -> (uint32, uint32, uint32, uint32) {
    let mutable y = c.y as uint32
    y |= y << 8
    return (y, y, y, 0xffff)
}

// Gray16 represents a 16-bit grayscale color.
export struct Gray16 {
    export y: uint16,
}

export function (c: Gray16).rgba() -> (uint32, uint32, uint32, uint32) {
    let y = c.y as uint32
    return (y, y, y, 0xffff)
}

// Model can convert any `Color` to one from its own color model. The conversion
// may be lossy.
export interface Model {
    function convert(c: Color) -> Color
}

// model_func returns a `Model` that invokes f to implement the conversion.
export function model_func(f: (Color) -> Color) -> Model {
    return &ModelFunc { f: f }
}

struct ModelFunc {
    f: (Color) -> Color,
}

export function (m: &ModelFunc).convert(c: Color) -> Color {
    return m.f(c)
}

export let rgba_model: Model = model_func(rgba_model_inner)

export let rgba64_model: Model = model_func(rgba64_model_inner)

export let nrgba_model: Model = model_func(nrgba_model_inner)

export let nrgba64_model: Model = model_func(nrgba64_model_inner)

export let alpha_model: Model = model_func(alpha_model_inner)

export let alpha16_model: Model = model_func(alpha16_model_inner)

export let gray_model: Model = model_func(gray_model_inner)

export let gray16_model: Model = model_func(gray16_model_inner)

function rgba_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<RGBA>(c)
        if ok {
            return c
        }
    }
    let (r, g, b, a) = c.rgba()
    return RGBA { r: (r >> 8) as uint8, g: (g >> 8) as uint8, b: (b >> 8) as uint8, a: (a >> 8) as uint8 }
}

function rgba64_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<RGBA64>(c)
        if ok {
            return c
        }
    }
    let (r, g, b, a) = c.rgba()
    return RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

function nrgba_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<NRGBA>(c)
        if ok {
            return c
        }
    }
    let (mutable r, mutable g, mutable b, a) = c.rgba()
    if a == 0xffff {
        return NRGBA { r: (r >> 8) as uint8, g: (g >> 8) as uint8, b: (b >> 8) as uint8, a: 0xff }
    }
    if a == 0 {
        return NRGBA { r: 0, g: 0, b: 0, a: 0 }
    }
    r = r * 0xffff / a
    g = g * 0xffff / a
    b = b * 0xffff / a
    return NRGBA { r: (r >> 8) as uint8, g: (g >> 8) as uint8, b: (b >> 8) as uint8, a: (a >> 8) as uint8 }
}

function nrgba64_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<NRGBA64>(c)
        if ok {
            return c
        }
    }
    let (mutable r, mutable g, mutable b, a) = c.rgba()
    if a == 0xffff {
        return NRGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: 0xffff }
    }
    if a == 0 {
        return NRGBA64 { r: 0, g: 0, b: 0, a: 0 }
    }
    r = r * 0xffff / a
    g = g * 0xffff / a
    b = b * 0xffff / a
    return NRGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

function alpha_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<Alpha>(c)
        if ok {
            return c
        }
    }
    let (_, _, _, a) = c.rgba()
    return Alpha { a: (a >> 8) as uint8 }
}

function alpha16_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<Alpha16>(c)
        if ok {
            return c
        }
    }
    let (_, _, _, a) = c.rgba()
    return Alpha16 { a: a as uint16 }
}

function gray_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<Gray>(c)
        if ok {
            return c
        }
    }
    let (r, g, b, _) = c.rgba()
    let y = (19595 * r + 38470 * g + 7471 * b + (1 << 15)) >> 24
    return Gray { y: y as uint8 }
}

function gray16_model_inner(c: Color) -> Color {
    {
        let (_, ok) = try_as<Gray16>(c)
        if ok {
            return c
        }
    }
    let (r, g, b, _) = c.rgba()
    let y = (19595 * r + 38470 * g + 7471 * b + (1 << 15)) >> 16
    return Gray16 { y: y as uint16 }
}

// Palette is a palette of colors.
export type Palette = [Color]

// Palette.convert returns the palette color closest to c in Euclidean R,G,B space.
export function (p: Palette).convert(c: Color) -> Color {
    if p.length() == 0 {
        return nil
    }
    return p[p.index(c)]
}

// Palette.index returns the index of the palette color closest to c in Euclidean
// R,G,B,A space.
export function (p: Palette).index(c: Color) -> integer {
    let (cr, cg, cb, ca) = c.rgba()
    let mutable ret = 0
    let mutable best_sum = ((1 << 32) - 1) as uint32
    for (i, v) in p {
        let (vr, vg, vb, va) = v.rgba()
        let sum = sq_diff(cr, vr) + sq_diff(cg, vg) + sq_diff(cb, vb) + sq_diff(ca, va)
        if sum < best_sum {
            if sum == 0 {
                return i
            }
            (ret, best_sum) = (i, sum)
        }
    }
    return ret
}

// sq_diff returns the squared-difference of x and y, shifted by 2 so that
// adding four of those won't overflow a uint32.
// x and y are both assumed to be in the range [0, 0xffff].
function sq_diff(x: uint32, y: uint32) -> uint32 {
    let d = x - y
    return (d * d) >> 2
}

export let black = Gray16 { y: 0 }

export let white = Gray16 { y: 0xffff }

export let transparent = Alpha16 { a: 0 }

export let opaque = Alpha16 { a: 0xffff }
