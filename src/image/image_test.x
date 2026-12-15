// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/image/image_test.x
module image

import image.color
import image.color.palette
import testing

interface Image_inner extends Image {
    function opaque() -> boolean
    function set(_: integer, _: integer, _: color::Color)
    function sub_image(_: Rectangle) -> Image
}

function cmp(cm: color::Model, c0: color::Color, c1: color::Color) -> boolean {
    let (r0, g0, b0, a0) = cm.convert(c0).rgba()
    let (r1, g1, b1, a1) = cm.convert(c1).rgba()
    return r0 == r1 and g0 == g1 and b0 == b1 and a0 == a1
}

let test_images: [struct { name: string, image: () -> Image_inner }] = [struct { name: string, image: () -> Image_inner } { name: "rgba", image: function() -> Image_inner {
    return new_rgba(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "rgba64", image: function() -> Image_inner {
    return new_rgba64(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "nrgba", image: function() -> Image_inner {
    return new_nrgba(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "nrgba64", image: function() -> Image_inner {
    return new_nrgba64(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "alpha", image: function() -> Image_inner {
    return new_alpha(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "alpha16", image: function() -> Image_inner {
    return new_alpha16(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "gray", image: function() -> Image_inner {
    return new_gray(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "gray16", image: function() -> Image_inner {
    return new_gray16(rect(0, 0, 10, 10))
} }, struct { name: string, image: () -> Image_inner } { name: "paletted", image: function() -> Image_inner {
    return new_paletted(rect(0, 0, 10, 10), color::Palette { transparent, opaque })
} }]

export function test_image(mutable t: &testing::T) {
    for tc in test_images {
        let mutable m = tc.image()
        if not rect(0, 0, 10, 10).eq(m.bounds()) {
            t.errorf("%T: want bounds %v, got %v", m, rect(0, 0, 10, 10), m.bounds())
            continue
        }
        if not cmp(m.color_model(), transparent, m.at(6, 3)) {
            t.errorf("%T: at (6, 3), want a zero color, got %v", m, m.at(6, 3))
            continue
        }
        m.set(6, 3, opaque)
        if not cmp(m.color_model(), opaque, m.at(6, 3)) {
            t.errorf("%T: at (6, 3), want a non-zero color, got %v", m, m.at(6, 3))
            continue
        }
        if not (assert_as<Image_inner>(m.sub_image(rect(6, 3, 7, 4)))).opaque() {
            t.errorf("%T: at (6, 3) was not opaque", m)
            continue
        }
        m = assert_as<Image_inner>(m.sub_image(rect(3, 2, 9, 8)))
        if not rect(3, 2, 9, 8).eq(m.bounds()) {
            t.errorf("%T: sub-image want bounds %v, got %v", m, rect(3, 2, 9, 8), m.bounds())
            continue
        }
        if not cmp(m.color_model(), opaque, m.at(6, 3)) {
            t.errorf("%T: sub-image at (6, 3), want a non-zero color, got %v", m, m.at(6, 3))
            continue
        }
        if not cmp(m.color_model(), transparent, m.at(3, 3)) {
            t.errorf("%T: sub-image at (3, 3), want a zero color, got %v", m, m.at(3, 3))
            continue
        }
        m.set(3, 3, opaque)
        if not cmp(m.color_model(), opaque, m.at(3, 3)) {
            t.errorf("%T: sub-image at (3, 3), want a non-zero color, got %v", m, m.at(3, 3))
            continue
        }
        m.sub_image(rect(0, 0, 0, 0))
        m.sub_image(rect(10, 0, 10, 0))
        m.sub_image(rect(0, 10, 0, 10))
        m.sub_image(rect(10, 10, 10, 10))
    }
}

export function test_new_xxx_bad_rectangle(mutable t: &testing::T) {
    let call = function(f: (Rectangle) -> unit, r: Rectangle) -> (mutable ok: boolean) {
        defer function() {
            if recover() != nil {
                ok = false
            }
        }()
        f(r)
        return true
    }
    let test_cases: [struct { name: string, f: (Rectangle) -> unit }] = [struct { name: string, f: (Rectangle) -> unit } { name: "RGBA", f: function(r: Rectangle) {
        new_rgba(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "RGBA64", f: function(r: Rectangle) {
        new_rgba64(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "NRGBA", f: function(r: Rectangle) {
        new_nrgba(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "NRGBA64", f: function(r: Rectangle) {
        new_nrgba64(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "Alpha", f: function(r: Rectangle) {
        new_alpha(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "Alpha16", f: function(r: Rectangle) {
        new_alpha16(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "Gray", f: function(r: Rectangle) {
        new_gray(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "Gray16", f: function(r: Rectangle) {
        new_gray16(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "CMYK", f: function(r: Rectangle) {
        new_cmyk(r)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "Paletted", f: function(r: Rectangle) {
        new_paletted(r, color::Palette { color::black, color::white })
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "YCbCr", f: function(r: Rectangle) {
        new_y_cb_cr(r, Y_CB_CR_SUBSAMPLE_RATIO422)
    } }, struct { name: string, f: (Rectangle) -> unit } { name: "NYCbCrA", f: function(r: Rectangle) {
        new_ny_cb_cr_a(r, Y_CB_CR_SUBSAMPLE_RATIO444)
    } }]
    for tc in test_cases {
        for neg_dx in (([boolean]) { false, true }) {
            for neg_dy in (([boolean]) { false, true }) {
                let mutable r = Rectangle { min: Point { x: 15, y: 28 }, max: Point { x: 16, y: 29 } }
                if neg_dx {
                    r.max.x = 14
                }
                if neg_dy {
                    r.max.y = 27
                }
                let got = call(tc.f, r)
                let want = not neg_dx and not neg_dy
                if got != want {
                    t.errorf("New%s: negDx=%t, negDy=%t: got %t, want %t", tc.name, neg_dx, neg_dy, got, want)
                }
            }
        }
        {
            let zero_as_uint = 0 as uint
            let max_uint = zero_as_uint - 1
            let max_int = (max_uint / 2) as integer
            let got = call(tc.f, Rectangle { min: Point { x: 0, y: 0 }, max: Point { x: max_int, y: max_int } })
            if got {
                t.errorf("New%s: overflow: got ok, want !ok", tc.name)
            }
        }
    }
}

export function test16_bits_per_color_channel(mutable t: &testing::T) {
    let test_color_model: [color::Model] = [color::rgba64_model, color::nrgba64_model, color::alpha16_model, color::gray16_model]
    for cm in test_color_model {
        let c = cm.convert(color::RGBA64 { r: 0x1234, g: 0x1234, b: 0x1234, a: 0x1234 })
        let (r, _, _, _) = c.rgba()
        if r != 0x1234 {
            t.errorf("%T: want red value 0x%04x got 0x%04x", c, 0x1234, r)
            continue
        }
    }
    let test_image: [Image_inner] = [new_rgba64(rect(0, 0, 10, 10)), new_nrgba64(rect(0, 0, 10, 10)), new_alpha16(rect(0, 0, 10, 10)), new_gray16(rect(0, 0, 10, 10))]
    for m in test_image {
        m.set(1, 2, color::NRGBA64 { r: 0xffff, g: 0xffff, b: 0xffff, a: 0x1357 })
        let (r, _, _, _) = m.at(1, 2).rgba()
        if r != 0x1357 {
            t.errorf("%T: want red value 0x%04x got 0x%04x", m, 0x1357, r)
            continue
        }
    }
}

export function test_rgba64_image(mutable t: &testing::T) {
    let memset = function(mutable s: [byte], v: byte) {
        for i in 0..<s.length() {
            s[i] = v
        }
    }
    let r = rect(0, 0, 3, 2)
    let test_cases: [Image] = [
        new_alpha(r), new_alpha16(r), new_cmyk(r), new_gray(r), new_gray16(r), new_nrgba(r),
        new_nrgba64(r), new_ny_cb_cr_a(r, Y_CB_CR_SUBSAMPLE_RATIO444),
        new_paletted(r, palette::plan9), new_rgba(r), new_rgba64(r), new_uniform(color::RGBA64 {}),
        new_y_cb_cr(r, Y_CB_CR_SUBSAMPLE_RATIO444), r
    ]
    for tc in test_cases {
        {
            let tc = tc
            when tc is {
                interface { function set_rgba64(x: integer, y: integer, c: color::RGBA64) } as tc => {
                    tc.set_rgba64(1, 1, color::RGBA64 { r: 0x7FFF, g: 0x3FFF, b: 0x0000, a: 0x7FFF })
                }
                &NYCbCrA as tc => {
                    memset(tc.y_cb_cr.y, 0x77)
                    memset(tc.y_cb_cr.cb, 0x88)
                    memset(tc.y_cb_cr.cr, 0x99)
                    memset(tc.a, 0xAA)
                }
                &Uniform as tc => {
                    tc.c = color::RGBA64 { r: 0x7FFF, g: 0x3FFF, b: 0x0000, a: 0x7FFF }
                }
                &YCbCr as tc => {
                    memset(tc.y, 0x77)
                    memset(tc.cb, 0x88)
                    memset(tc.cr, 0x99)
                }
                Rectangle => {
                }
                _ => {
                    t.errorf("could not initialize pixels for %T", tc)
                    continue
                }
            }
        }
        let (rgba64_image, ok) = try_as<RGBA64Image>(tc)
        if not ok {
            t.errorf("%T is not an RGBA64Image", tc)
            continue
        }
        let got = rgba64_image.rgba64_at(1, 1)
        let (want_r, want_g, want_b, want_a) = tc.at(1, 1).rgba()
        if got.r as uint32 != want_r or got.g as uint32 != want_g or got.b as uint32 != want_b or got.a as uint32 != want_a {
            t.errorf("%T:\ngot  (0x%04X, 0x%04X, 0x%04X, 0x%04X)\n" + "want (0x%04X, 0x%04X, 0x%04X, 0x%04X)", tc, got.r, got.g, got.b, got.a, want_r, want_g, want_b, want_a)
            continue
        }
    }
}

export function benchmark_at(mutable b: &testing::B) {
    for tc in test_images {
        b.run(tc.name, function(mutable b: &testing::B) {
            let m = tc.image()
            b.report_allocs()
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    m.at(4, 5)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_set(mutable b: &testing::B) {
    let c = color::Gray { y: 0xff }
    for tc in test_images {
        b.run(tc.name, function(mutable b: &testing::B) {
            let m = tc.image()
            b.report_allocs()
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    m.set(4, 5, c)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_rgba_at(mutable b: &testing::B) {
    let mutable m = new_rgba(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.rgba_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_rgba_set_rgba(mutable b: &testing::B) {
    let mutable m = new_rgba(rect(0, 0, 10, 10))
    let c = color::RGBA { r: 0xff, g: 0xff, b: 0xff, a: 0x13 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_rgba(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_rgba64_at(mutable b: &testing::B) {
    let mutable m = new_rgba64(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.rgba64_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_rgba64_set_rgba64(mutable b: &testing::B) {
    let mutable m = new_rgba64(rect(0, 0, 10, 10))
    let c = color::RGBA64 { r: 0xffff, g: 0xffff, b: 0xffff, a: 0x1357 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_rgba64(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_nrgba_at(mutable b: &testing::B) {
    let mutable m = new_nrgba(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.nrgba_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_nrgba_set_nrgba(mutable b: &testing::B) {
    let mutable m = new_nrgba(rect(0, 0, 10, 10))
    let c = color::NRGBA { r: 0xff, g: 0xff, b: 0xff, a: 0x13 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_nrgba(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_nrgba64_at(mutable b: &testing::B) {
    let mutable m = new_nrgba64(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.nrgba64_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_nrgba64_set_nrgba64(mutable b: &testing::B) {
    let mutable m = new_nrgba64(rect(0, 0, 10, 10))
    let c = color::NRGBA64 { r: 0xffff, g: 0xffff, b: 0xffff, a: 0x1357 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_nrgba64(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_alpha_at(mutable b: &testing::B) {
    let mutable m = new_alpha(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.alpha_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_alpha_set_alpha(mutable b: &testing::B) {
    let mutable m = new_alpha(rect(0, 0, 10, 10))
    let c = color::Alpha { a: 0x13 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_alpha(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_alpha16_at(mutable b: &testing::B) {
    let mutable m = new_alpha16(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.alpha16_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_alpha_set_alpha16(mutable b: &testing::B) {
    let mutable m = new_alpha16(rect(0, 0, 10, 10))
    let c = color::Alpha16 { a: 0x13 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_alpha16(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_gray_at(mutable b: &testing::B) {
    let mutable m = new_gray(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.gray_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_gray_set_gray(mutable b: &testing::B) {
    let mutable m = new_gray(rect(0, 0, 10, 10))
    let c = color::Gray { y: 0x13 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_gray(4, 5, c)
            i += 1
        }
    }
}

export function benchmark_gray16_at(mutable b: &testing::B) {
    let mutable m = new_gray16(rect(0, 0, 10, 10))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.gray16_at(4, 5)
            i += 1
        }
    }
}

export function benchmark_gray_set_gray16(mutable b: &testing::B) {
    let mutable m = new_gray16(rect(0, 0, 10, 10))
    let c = color::Gray16 { y: 0x13 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            m.set_gray16(4, 5, c)
            i += 1
        }
    }
}
