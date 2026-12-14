// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package image implements a basic 2-D image library.
//
// The fundamental interface is called [Image]. An [Image] contains colors, which
// are described in the image/color package.
//
// Values of the [Image] interface are created either by calling functions such
// as [NewRGBA] and [NewPaletted], or by calling [Decode] on an [io.Reader] containing
// image data in a format such as GIF, JPEG or PNG. Decoding any particular
// image format requires the prior registration of a decoder function.
// Registration is typically automatic as a side effect of initializing that
// format's package so that, to decode a PNG image, it suffices to have
//
//	import _ "image/png"
//
// in a program's main package. The _ means to import a package purely for its
// initialization side effects.
//
// See "The Go image package" for more details:
// https://golang.org/doc/articles/image_package.html
//
// # Security Considerations
//
// The image package can be used to parse arbitrarily large images, which can
// cause resource exhaustion on machines which do not have enough memory to
// store them. When operating on arbitrary images, [DecodeConfig] should be called
// before [Decode], so that the program can decide whether the image, as defined
// in the returned header, can be safely decoded with the available resources. A
// call to [Decode] which produces an extremely large image, as defined in the
// header returned by [DecodeConfig], is not considered a security issue,
// regardless of whether the image is itself malformed or not. A call to
// [DecodeConfig] which returns a header which does not match the image returned
// by [Decode] may be considered a security issue, and should be reported per the
// [Go Security Policy].
//
// [Go Security Policy]: https://go.dev/security/policy

// Translated from go1.27.5 src/image/image.go
module image

import image.color

// Config holds an image's color model and dimensions.
export struct Config {
    export color_model: color::Model,
    export width: integer,
    export height: integer,
}

// Image is a finite rectangular grid of `color::Color` values taken from a color
// model.
export interface Image {
    function color_model() -> color::Model
    function bounds() -> Rectangle
    function at(x: integer, y: integer) -> color::Color
}

// RGBA64Image is an `Image` whose pixels can be converted directly to a
// color.RGBA64.
export interface RGBA64Image extends Image {
    function rgba64_at(x: integer, y: integer) -> color::RGBA64
}

// PalettedImage is an image whose colors may come from a limited palette.
// If m is a PalettedImage and m.ColorModel() returns a `color::Palette` p,
// then m.At(x, y) should be equivalent to p[m.ColorIndexAt(x, y)]. If m's
// color model is not a color.Palette, then ColorIndexAt's behavior is
// undefined.
export interface PalettedImage extends Image {
    function color_index_at(x: integer, y: integer) -> uint8
}

// pixel_buffer_length returns the length of the []uint8 typed Pix slice field
// for the NewXxx functions. Conceptually, this is just (bpp * width * height),
// but this function panics if at least one of those is negative or if the
// computation would overflow the int type.
// This panics instead of returning an error because of backwards
// compatibility. The NewXxx functions do not return an error.
function pixel_buffer_length(bytes_per_pixel: integer, r: Rectangle, image_type_name: string) -> integer {
    let total_length = mul3_non_neg(bytes_per_pixel, r.dx(), r.dy())
    if total_length < 0 {
        panic("image: New" + image_type_name + " Rectangle has huge or negative dimensions")
    }
    return total_length
}

// RGBA is an in-memory image whose At method returns `color::RGBA` values.
export struct RGBA {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &RGBA).color_model() -> color::Model {
    return color::rgba_model
}

export function (p: &RGBA).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &RGBA).at(x: integer, y: integer) -> color::Color {
    return p.rgba_at(x, y)
}

export function (mutable p: &RGBA).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    if not Point { x: x, y: y }.in(p.rect) {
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

export function (mutable p: &RGBA).rgba_at(x: integer, y: integer) -> color::RGBA {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::RGBA {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 4].clip()
    return color::RGBA { r: s[0], g: s[1], b: s[2], a: s[3] }
}

// RGBA.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &RGBA).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 4
}

export function (mutable p: &RGBA).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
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

export function (mutable p: &RGBA).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = (c.r >> 8) as uint8
    s[1] = (c.g >> 8) as uint8
    s[2] = (c.b >> 8) as uint8
    s[3] = (c.a >> 8) as uint8
}

export function (mutable p: &RGBA).set_rgba(x: integer, y: integer, c: color::RGBA) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c.r
    s[1] = c.g
    s[2] = c.b
    s[3] = c.a
}

// RGBA.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &RGBA).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &RGBA {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &RGBA { pix: p.pix[i..], stride: p.stride, rect: r }
}

// RGBA.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &RGBA).opaque() -> boolean {
    if p.rect.empty() {
        return true
    }
    let mutable i0 = 3
    let mutable i1 = p.rect.dx() * 4
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    if p.pix[i] != 0xff {
                        return false
                    }
                    i += 4
                }
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    return true
}

// new_rgba returns a new `RGBA` image with the given bounds.
export function new_rgba(r: Rectangle) -> &RGBA {
    return &RGBA { pix: ([uint8])::with_length(pixel_buffer_length(4, r, "RGBA")), stride: 4 * r.dx(), rect: r }
}

// RGBA64 is an in-memory image whose At method returns `color::RGBA64` values.
export struct RGBA64 {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &RGBA64).color_model() -> color::Model {
    return color::rgba64_model
}

export function (p: &RGBA64).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &RGBA64).at(x: integer, y: integer) -> color::Color {
    return p.rgba64_at(x, y)
}

export function (mutable p: &RGBA64).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::RGBA64 {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 8].clip()
    return color::RGBA64 {
        r: ((s[0] as uint16) << 8) | (s[1] as uint16),
        g: ((s[2] as uint16) << 8) | (s[3] as uint16),
        b: ((s[4] as uint16) << 8) | (s[5] as uint16),
        a: ((s[6] as uint16) << 8) | (s[7] as uint16),
    }
}

// RGBA64.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &RGBA64).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 8
}

export function (mutable p: &RGBA64).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::RGBA64>(color::rgba64_model.convert(c))
    let mutable s = p.pix[i..<i + 8].clip()
    s[0] = (c1.r >> 8) as uint8
    s[1] = c1.r as uint8
    s[2] = (c1.g >> 8) as uint8
    s[3] = c1.g as uint8
    s[4] = (c1.b >> 8) as uint8
    s[5] = c1.b as uint8
    s[6] = (c1.a >> 8) as uint8
    s[7] = c1.a as uint8
}

export function (mutable p: &RGBA64).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 8].clip()
    s[0] = (c.r >> 8) as uint8
    s[1] = c.r as uint8
    s[2] = (c.g >> 8) as uint8
    s[3] = c.g as uint8
    s[4] = (c.b >> 8) as uint8
    s[5] = c.b as uint8
    s[6] = (c.a >> 8) as uint8
    s[7] = c.a as uint8
}

// RGBA64.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &RGBA64).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &RGBA64 {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &RGBA64 { pix: p.pix[i..], stride: p.stride, rect: r }
}

// RGBA64.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &RGBA64).opaque() -> boolean {
    if p.rect.empty() {
        return true
    }
    let mutable i0 = 6
    let mutable i1 = p.rect.dx() * 8
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    if p.pix[i + 0] != 0xff or p.pix[i + 1] != 0xff {
                        return false
                    }
                    i += 8
                }
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    return true
}

// new_rgba64 returns a new `RGBA64` image with the given bounds.
export function new_rgba64(r: Rectangle) -> &RGBA64 {
    return &RGBA64 { pix: ([uint8])::with_length(pixel_buffer_length(8, r, "RGBA64")), stride: 8 * r.dx(), rect: r }
}

// NRGBA is an in-memory image whose At method returns `color::NRGBA` values.
export struct NRGBA {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &NRGBA).color_model() -> color::Model {
    return color::nrgba_model
}

export function (p: &NRGBA).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &NRGBA).at(x: integer, y: integer) -> color::Color {
    return p.nrgba_at(x, y)
}

export function (mutable p: &NRGBA).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let (r, g, b, a) = p.nrgba_at(x, y).rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

export function (mutable p: &NRGBA).nrgba_at(x: integer, y: integer) -> color::NRGBA {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::NRGBA {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 4].clip()
    return color::NRGBA { r: s[0], g: s[1], b: s[2], a: s[3] }
}

// NRGBA.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &NRGBA).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 4
}

export function (mutable p: &NRGBA).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::NRGBA>(color::nrgba_model.convert(c))
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c1.r
    s[1] = c1.g
    s[2] = c1.b
    s[3] = c1.a
}

export function (mutable p: &NRGBA).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let mutable r = c.r as uint32
    let mutable g = c.g as uint32
    let mutable b = c.b as uint32
    let a = c.a as uint32
    if a != 0 and a != 0xffff {
        r = r * 0xffff / a
        g = g * 0xffff / a
        b = b * 0xffff / a
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = (r >> 8) as uint8
    s[1] = (g >> 8) as uint8
    s[2] = (b >> 8) as uint8
    s[3] = (a >> 8) as uint8
}

export function (mutable p: &NRGBA).set_nrgba(x: integer, y: integer, c: color::NRGBA) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c.r
    s[1] = c.g
    s[2] = c.b
    s[3] = c.a
}

// NRGBA.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &NRGBA).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &NRGBA {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &NRGBA { pix: p.pix[i..], stride: p.stride, rect: r }
}

// NRGBA.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &NRGBA).opaque() -> boolean {
    if p.rect.empty() {
        return true
    }
    let mutable i0 = 3
    let mutable i1 = p.rect.dx() * 4
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    if p.pix[i] != 0xff {
                        return false
                    }
                    i += 4
                }
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    return true
}

// new_nrgba returns a new `NRGBA` image with the given bounds.
export function new_nrgba(r: Rectangle) -> &NRGBA {
    return &NRGBA { pix: ([uint8])::with_length(pixel_buffer_length(4, r, "NRGBA")), stride: 4 * r.dx(), rect: r }
}

// NRGBA64 is an in-memory image whose At method returns `color::NRGBA64` values.
export struct NRGBA64 {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &NRGBA64).color_model() -> color::Model {
    return color::nrgba64_model
}

export function (p: &NRGBA64).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &NRGBA64).at(x: integer, y: integer) -> color::Color {
    return p.nrgba64_at(x, y)
}

export function (mutable p: &NRGBA64).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let (r, g, b, a) = p.nrgba64_at(x, y).rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

export function (mutable p: &NRGBA64).nrgba64_at(x: integer, y: integer) -> color::NRGBA64 {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::NRGBA64 {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 8].clip()
    return color::NRGBA64 {
        r: ((s[0] as uint16) << 8) | (s[1] as uint16),
        g: ((s[2] as uint16) << 8) | (s[3] as uint16),
        b: ((s[4] as uint16) << 8) | (s[5] as uint16),
        a: ((s[6] as uint16) << 8) | (s[7] as uint16),
    }
}

// NRGBA64.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &NRGBA64).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 8
}

export function (mutable p: &NRGBA64).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::NRGBA64>(color::nrgba64_model.convert(c))
    let mutable s = p.pix[i..<i + 8].clip()
    s[0] = (c1.r >> 8) as uint8
    s[1] = c1.r as uint8
    s[2] = (c1.g >> 8) as uint8
    s[3] = c1.g as uint8
    s[4] = (c1.b >> 8) as uint8
    s[5] = c1.b as uint8
    s[6] = (c1.a >> 8) as uint8
    s[7] = c1.a as uint8
}

export function (mutable p: &NRGBA64).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let mutable r = c.r as uint32
    let mutable g = c.g as uint32
    let mutable b = c.b as uint32
    let a = c.a as uint32
    if a != 0 and a != 0xffff {
        r = r * 0xffff / a
        g = g * 0xffff / a
        b = b * 0xffff / a
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 8].clip()
    s[0] = (r >> 8) as uint8
    s[1] = r as uint8
    s[2] = (g >> 8) as uint8
    s[3] = g as uint8
    s[4] = (b >> 8) as uint8
    s[5] = b as uint8
    s[6] = (a >> 8) as uint8
    s[7] = a as uint8
}

export function (mutable p: &NRGBA64).set_nrgba64(x: integer, y: integer, c: color::NRGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 8].clip()
    s[0] = (c.r >> 8) as uint8
    s[1] = c.r as uint8
    s[2] = (c.g >> 8) as uint8
    s[3] = c.g as uint8
    s[4] = (c.b >> 8) as uint8
    s[5] = c.b as uint8
    s[6] = (c.a >> 8) as uint8
    s[7] = c.a as uint8
}

// NRGBA64.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &NRGBA64).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &NRGBA64 {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &NRGBA64 { pix: p.pix[i..], stride: p.stride, rect: r }
}

// NRGBA64.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &NRGBA64).opaque() -> boolean {
    if p.rect.empty() {
        return true
    }
    let mutable i0 = 6
    let mutable i1 = p.rect.dx() * 8
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    if p.pix[i + 0] != 0xff or p.pix[i + 1] != 0xff {
                        return false
                    }
                    i += 8
                }
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    return true
}

// new_nrgba64 returns a new `NRGBA64` image with the given bounds.
export function new_nrgba64(r: Rectangle) -> &NRGBA64 {
    return &NRGBA64 { pix: ([uint8])::with_length(pixel_buffer_length(8, r, "NRGBA64")), stride: 8 * r.dx(), rect: r }
}

// Alpha is an in-memory image whose At method returns `color::Alpha` values.
export struct Alpha {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &Alpha).color_model() -> color::Model {
    return color::alpha_model
}

export function (p: &Alpha).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &Alpha).at(x: integer, y: integer) -> color::Color {
    return p.alpha_at(x, y)
}

export function (mutable p: &Alpha).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let mutable a = p.alpha_at(x, y).a as uint16
    a |= a << 8
    return color::RGBA64 { r: a, g: a, b: a, a: a }
}

export function (mutable p: &Alpha).alpha_at(x: integer, y: integer) -> color::Alpha {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::Alpha {}
    }
    let i = p.pix_offset(x, y)
    return color::Alpha { a: p.pix[i] }
}

// Alpha.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &Alpha).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 1
}

export function (mutable p: &Alpha).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = (assert_as<color::Alpha>(color::alpha_model.convert(c))).a
}

export function (mutable p: &Alpha).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = (c.a >> 8) as uint8
}

export function (mutable p: &Alpha).set_alpha(x: integer, y: integer, c: color::Alpha) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = c.a
}

// Alpha.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &Alpha).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &Alpha {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &Alpha { pix: p.pix[i..], stride: p.stride, rect: r }
}

// Alpha.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &Alpha).opaque() -> boolean {
    if p.rect.empty() {
        return true
    }
    let mutable i0 = 0
    let mutable i1 = p.rect.dx()
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    if p.pix[i] != 0xff {
                        return false
                    }
                    i += 1
                }
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    return true
}

// new_alpha returns a new `Alpha` image with the given bounds.
export function new_alpha(r: Rectangle) -> &Alpha {
    return &Alpha { pix: ([uint8])::with_length(pixel_buffer_length(1, r, "Alpha")), stride: 1 * r.dx(), rect: r }
}

// Alpha16 is an in-memory image whose At method returns `color::Alpha16` values.
export struct Alpha16 {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &Alpha16).color_model() -> color::Model {
    return color::alpha16_model
}

export function (p: &Alpha16).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &Alpha16).at(x: integer, y: integer) -> color::Color {
    return p.alpha16_at(x, y)
}

export function (mutable p: &Alpha16).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let a = p.alpha16_at(x, y).a
    return color::RGBA64 { r: a, g: a, b: a, a: a }
}

export function (mutable p: &Alpha16).alpha16_at(x: integer, y: integer) -> color::Alpha16 {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::Alpha16 {}
    }
    let i = p.pix_offset(x, y)
    return color::Alpha16 { a: ((p.pix[i + 0] as uint16) << 8) | (p.pix[i + 1] as uint16) }
}

// Alpha16.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &Alpha16).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 2
}

export function (mutable p: &Alpha16).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::Alpha16>(color::alpha16_model.convert(c))
    p.pix[i + 0] = (c1.a >> 8) as uint8
    p.pix[i + 1] = c1.a as uint8
}

export function (mutable p: &Alpha16).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i + 0] = (c.a >> 8) as uint8
    p.pix[i + 1] = c.a as uint8
}

export function (mutable p: &Alpha16).set_alpha16(x: integer, y: integer, c: color::Alpha16) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i + 0] = (c.a >> 8) as uint8
    p.pix[i + 1] = c.a as uint8
}

// Alpha16.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &Alpha16).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &Alpha16 {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &Alpha16 { pix: p.pix[i..], stride: p.stride, rect: r }
}

// Alpha16.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &Alpha16).opaque() -> boolean {
    if p.rect.empty() {
        return true
    }
    let mutable i0 = 0
    let mutable i1 = p.rect.dx() * 2
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            {
                let mutable i = i0
                while i < i1 {
                    if p.pix[i + 0] != 0xff or p.pix[i + 1] != 0xff {
                        return false
                    }
                    i += 2
                }
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    return true
}

// new_alpha16 returns a new `Alpha16` image with the given bounds.
export function new_alpha16(r: Rectangle) -> &Alpha16 {
    return &Alpha16 { pix: ([uint8])::with_length(pixel_buffer_length(2, r, "Alpha16")), stride: 2 * r.dx(), rect: r }
}

// Gray is an in-memory image whose At method returns `color::Gray` values.
export struct Gray {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &Gray).color_model() -> color::Model {
    return color::gray_model
}

export function (p: &Gray).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &Gray).at(x: integer, y: integer) -> color::Color {
    return p.gray_at(x, y)
}

export function (mutable p: &Gray).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let mutable gray = p.gray_at(x, y).y as uint16
    gray |= gray << 8
    return color::RGBA64 { r: gray, g: gray, b: gray, a: 0xffff }
}

export function (mutable p: &Gray).gray_at(x: integer, y: integer) -> color::Gray {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::Gray {}
    }
    let i = p.pix_offset(x, y)
    return color::Gray { y: p.pix[i] }
}

// Gray.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &Gray).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 1
}

export function (mutable p: &Gray).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = (assert_as<color::Gray>(color::gray_model.convert(c))).y
}

export function (mutable p: &Gray).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let gray = (19595 * (c.r as uint32) + 38470 * (c.g as uint32) + 7471 * (c.b as uint32) + (1 << 15)) >> 24
    let i = p.pix_offset(x, y)
    p.pix[i] = gray as uint8
}

export function (mutable p: &Gray).set_gray(x: integer, y: integer, c: color::Gray) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = c.y
}

// Gray.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &Gray).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &Gray {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &Gray { pix: p.pix[i..], stride: p.stride, rect: r }
}

// Gray.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &Gray).opaque() -> boolean {
    return true
}

// new_gray returns a new `Gray` image with the given bounds.
export function new_gray(r: Rectangle) -> &Gray {
    return &Gray { pix: ([uint8])::with_length(pixel_buffer_length(1, r, "Gray")), stride: 1 * r.dx(), rect: r }
}

// Gray16 is an in-memory image whose At method returns `color::Gray16` values.
export struct Gray16 {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &Gray16).color_model() -> color::Model {
    return color::gray16_model
}

export function (p: &Gray16).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &Gray16).at(x: integer, y: integer) -> color::Color {
    return p.gray16_at(x, y)
}

export function (mutable p: &Gray16).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let gray = p.gray16_at(x, y).y
    return color::RGBA64 { r: gray, g: gray, b: gray, a: 0xffff }
}

export function (mutable p: &Gray16).gray16_at(x: integer, y: integer) -> color::Gray16 {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::Gray16 {}
    }
    let i = p.pix_offset(x, y)
    return color::Gray16 { y: ((p.pix[i + 0] as uint16) << 8) | (p.pix[i + 1] as uint16) }
}

// Gray16.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &Gray16).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 2
}

export function (mutable p: &Gray16).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::Gray16>(color::gray16_model.convert(c))
    p.pix[i + 0] = (c1.y >> 8) as uint8
    p.pix[i + 1] = c1.y as uint8
}

export function (mutable p: &Gray16).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let gray = (19595 * (c.r as uint32) + 38470 * (c.g as uint32) + 7471 * (c.b as uint32) + (1 << 15)) >> 16
    let i = p.pix_offset(x, y)
    p.pix[i + 0] = (gray >> 8) as uint8
    p.pix[i + 1] = gray as uint8
}

export function (mutable p: &Gray16).set_gray16(x: integer, y: integer, c: color::Gray16) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i + 0] = (c.y >> 8) as uint8
    p.pix[i + 1] = c.y as uint8
}

// Gray16.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &Gray16).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &Gray16 {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &Gray16 { pix: p.pix[i..], stride: p.stride, rect: r }
}

// Gray16.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &Gray16).opaque() -> boolean {
    return true
}

// new_gray16 returns a new `Gray16` image with the given bounds.
export function new_gray16(r: Rectangle) -> &Gray16 {
    return &Gray16 { pix: ([uint8])::with_length(pixel_buffer_length(2, r, "Gray16")), stride: 2 * r.dx(), rect: r }
}

// CMYK is an in-memory image whose At method returns `color::CMYK` values.
export struct CMYK {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
}

export function (p: &CMYK).color_model() -> color::Model {
    return color::cmyk_model
}

export function (p: &CMYK).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &CMYK).at(x: integer, y: integer) -> color::Color {
    return p.cmyk_at(x, y)
}

export function (mutable p: &CMYK).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let (r, g, b, a) = p.cmyk_at(x, y).rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

export function (mutable p: &CMYK).cmyk_at(x: integer, y: integer) -> color::CMYK {
    if not Point { x: x, y: y }.in(p.rect) {
        return color::CMYK {}
    }
    let i = p.pix_offset(x, y)
    let s = p.pix[i..<i + 4].clip()
    return color::CMYK { c: s[0], m: s[1], y: s[2], k: s[3] }
}

// CMYK.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &CMYK).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 4
}

export function (mutable p: &CMYK).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let c1 = assert_as<color::CMYK>(color::cmyk_model.convert(c))
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c1.c
    s[1] = c1.m
    s[2] = c1.y
    s[3] = c1.k
}

export function (mutable p: &CMYK).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let (cc, mm, yy, kk) = color::rgb_to_cmyk((c.r >> 8) as uint8, (c.g >> 8) as uint8, (c.b >> 8) as uint8)
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = cc
    s[1] = mm
    s[2] = yy
    s[3] = kk
}

export function (mutable p: &CMYK).set_cmyk(x: integer, y: integer, c: color::CMYK) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    let mutable s = p.pix[i..<i + 4].clip()
    s[0] = c.c
    s[1] = c.m
    s[2] = c.y
    s[3] = c.k
}

// CMYK.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &CMYK).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &CMYK {}
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &CMYK { pix: p.pix[i..], stride: p.stride, rect: r }
}

// CMYK.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &CMYK).opaque() -> boolean {
    return true
}

// new_cmyk returns a new CMYK image with the given bounds.
export function new_cmyk(r: Rectangle) -> &CMYK {
    return &CMYK { pix: ([uint8])::with_length(pixel_buffer_length(4, r, "CMYK")), stride: 4 * r.dx(), rect: r }
}

// Paletted is an in-memory image of uint8 indices into a given palette.
export struct Paletted {
    export pix: [uint8],
    export stride: integer,
    export rect: Rectangle,
    export palette: color::Palette,
}

export function (p: &Paletted).color_model() -> color::Model {
    return p.palette
}

export function (p: &Paletted).bounds() -> Rectangle {
    return p.rect
}

export function (mutable p: &Paletted).at(x: integer, y: integer) -> color::Color {
    if p.palette.length() == 0 {
        return nil
    }
    if not Point { x: x, y: y }.in(p.rect) {
        return p.palette[0]
    }
    let i = p.pix_offset(x, y)
    return p.palette[p.pix[i]]
}

export function (mutable p: &Paletted).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    if p.palette.length() == 0 {
        return color::RGBA64 {}
    }
    let mutable c = nil as color::Color
    if not Point { x: x, y: y }.in(p.rect) {
        c = p.palette[0]
    } else {
        let i = p.pix_offset(x, y)
        c = p.palette[p.pix[i]]
    }
    let (r, g, b, a) = c.rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

// Paletted.pix_offset returns the index of the first element of Pix that corresponds to
// the pixel at (x, y).
export function (p: &Paletted).pix_offset(x: integer, y: integer) -> integer {
    return (y - p.rect.min.y) * p.stride + (x - p.rect.min.x) * 1
}

export function (mutable p: &Paletted).set(x: integer, y: integer, c: color::Color) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = p.palette.index(c) as uint8
}

export function (mutable p: &Paletted).set_rgba64(x: integer, y: integer, c: color::RGBA64) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = p.palette.index(c) as uint8
}

export function (mutable p: &Paletted).color_index_at(x: integer, y: integer) -> uint8 {
    if not Point { x: x, y: y }.in(p.rect) {
        return 0
    }
    let i = p.pix_offset(x, y)
    return p.pix[i]
}

export function (mutable p: &Paletted).set_color_index(x: integer, y: integer, index: uint8) {
    if not Point { x: x, y: y }.in(p.rect) {
        return
    }
    let i = p.pix_offset(x, y)
    p.pix[i] = index
}

// Paletted.sub_image returns an image representing the portion of the image p visible
// through r. The returned value shares pixels with the original image.
export function (mutable p: &Paletted).sub_image(mutable r: Rectangle) -> Image {
    r = r.intersect(p.rect)
    if r.empty() {
        return &Paletted { palette: p.palette }
    }
    let i = p.pix_offset(r.min.x, r.min.y)
    return &Paletted { pix: p.pix[i..], stride: p.stride, rect: p.rect.intersect(r), palette: p.palette }
}

// Paletted.opaque scans the entire image and reports whether it is fully opaque.
export function (p: &Paletted).opaque() -> boolean {
    let mutable present: [boolean; 256] = ([boolean; 256])::zero()
    let mutable i0 = 0
    let mutable i1 = p.rect.dx()
    {
        let mutable y = p.rect.min.y
        while y < p.rect.max.y {
            for c in p.pix[i0..<i1] {
                present[c] = true
            }
            i0 += p.stride
            i1 += p.stride
            y += 1
        }
    }
    for (i, c) in p.palette {
        if not present[i] {
            continue
        }
        let (_, _, _, a) = c.rgba()
        if a != 0xffff {
            return false
        }
    }
    return true
}

// new_paletted returns a new `Paletted` image with the given width, height and
// palette.
export function new_paletted(r: Rectangle, p: color::Palette) -> &Paletted {
    return &Paletted { pix: ([uint8])::with_length(pixel_buffer_length(1, r, "Paletted")), stride: 1 * r.dx(), rect: r, palette: p }
}
