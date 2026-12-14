// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/names.go
module image

import image.color

// black is an opaque black uniform image.
export let black = new_uniform(color::black)

// white is an opaque white uniform image.
export let white = new_uniform(color::white)

// transparent is a fully transparent uniform image.
export let transparent = new_uniform(color::transparent)

// opaque is a fully opaque uniform image.
export let opaque = new_uniform(color::opaque)

// Uniform is an infinite-sized `Image` of uniform color.
// It implements the `color::Color`, `color::Model`, and `Image` interfaces.
export struct Uniform {
    export c: color::Color,
}

export function (c: &Uniform).rgba() -> (uint32, uint32, uint32, uint32) {
    return c.c.rgba()
}

export function (c: &Uniform).color_model() -> color::Model {
    return c
}

export function (c: &Uniform).convert(_: color::Color) -> color::Color {
    return c.c
}

export function (c: &Uniform).bounds() -> Rectangle {
    return Rectangle { min: Point { x: -1e9, y: -1e9 }, max: Point { x: 1e9, y: 1e9 } }
}

export function (c: &Uniform).at(x: integer, y: integer) -> color::Color {
    return c.c
}

export function (c: &Uniform).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    let (r, g, b, a) = c.c.rgba()
    return color::RGBA64 { r: r as uint16, g: g as uint16, b: b as uint16, a: a as uint16 }
}

// Uniform.opaque scans the entire image and reports whether it is fully opaque.
export function (c: &Uniform).opaque() -> boolean {
    let (_, _, _, a) = c.c.rgba()
    return a == 0xffff
}

// new_uniform returns a new `Uniform` image of the given color.
export function new_uniform(c: color::Color) -> &Uniform {
    return &Uniform { c: c }
}
