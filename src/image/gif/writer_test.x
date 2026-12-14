// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/gif/writer_test.go
module gif

import bytes
import image
import image.color
import image.color.palette
import image.draw
import image.png as _
import io
import math.rand
import os
import reflect
import testing

function read_img(filename: string) -> (image::Image, Error) {
    let (mutable f, mutable err) = os::open(filename)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let mutable m: image::Image = nil
    (m, _, err) = image::decode(f)
    return (m, err)
}

function read_gif(filename: string) -> (&GIF, Error) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return decode_all(f)
}

function delta(u0: uint32, u1: uint32) -> int64 {
    let d = (u0 as int64) - (u1 as int64)
    if d < 0 {
        return -d
    }
    return d
}

// average_delta returns the average delta in RGB space. The two images must
// have the same bounds.
function average_delta(m0: image::Image, m1: image::Image) -> int64 {
    let b = m0.bounds()
    return average_delta_bound(m0, m1, b, b)
}

// average_delta_bound returns the average delta in RGB space. The average delta is
// calculated in the specified bounds.
function average_delta_bound(m0: image::Image, m1: image::Image, b0: image::Rectangle, b1: image::Rectangle) -> int64 {
    let mutable sum: int64 = 0
    let mutable n: int64 = 0
    {
        let mutable y = b0.min.y
        while y < b0.max.y {
            {
                let mutable x = b0.min.x
                while x < b0.max.x {
                    let c0 = m0.at(x, y)
                    let c1 = m1.at(x - b0.min.x + b1.min.x, y - b0.min.y + b1.min.y)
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

let test_case: [struct { filename: string, tolerance: int64 }] = [struct { filename: string, tolerance: int64 } { filename: "../testdata/video-001.png", tolerance: 1 << 12 }, struct { filename: string, tolerance: int64 } { filename: "../testdata/video-001.gif", tolerance: 0 }, struct { filename: string, tolerance: int64 } { filename: "../testdata/video-001.interlaced.gif", tolerance: 0 }]

export function test_writer(mutable t: &testing::T) {
    for tc in test_case {
        let (m0, mutable err) = read_img(tc.filename)
        if err != nil {
            t.common.error(tc.filename, err)
            continue
        }
        let mutable buf = bytes::Buffer {}
        err = encode(&buf, m0, nil)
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
        let avg_delta = average_delta(m0, m1)
        if avg_delta > tc.tolerance {
            t.common.errorf("%s: average delta is too high. expected: %d, got %d", tc.filename, tc.tolerance, avg_delta)
            continue
        }
    }
}

export function test_sub_image(mutable t: &testing::T) {
    let (mutable m0, mutable err) = read_img("../testdata/video-001.gif")
    if err != nil {
        t.common.fatalf("readImg: %v", err)
    }
    m0 = (assert_as<&image::Paletted>(m0)).sub_image(image::rect(0, 0, 50, 30))
    let mutable buf = bytes::Buffer {}
    err = encode(&buf, m0, nil)
    if err != nil {
        t.common.fatalf("Encode: %v", err)
    }
    let mutable m1: image::Image = nil
    (m1, err) = decode(&buf)
    if err != nil {
        t.common.fatalf("Decode: %v", err)
    }
    if m0.bounds() != m1.bounds() {
        t.common.fatalf("bounds differ: %v and %v", m0.bounds(), m1.bounds())
    }
    if average_delta(m0, m1) != 0 {
        t.common.fatalf("images differ")
    }
}

// palettes_equal reports whether two color.Palette values are equal, ignoring
// any trailing opaque-black palette entries.
function palettes_equal(p: color::Palette, q: color::Palette) -> boolean {
    let mutable n = p.length()
    if n > q.length() {
        n = q.length()
    }
    {
        let mutable i = 0
        while i < n {
            if p[i] != q[i] {
                return false
            }
            i += 1
        }
    }
    {
        let mutable i = n
        while i < p.length() {
            let (r, g, b, a) = p[i].rgba()
            if r != 0 or g != 0 or b != 0 or a != 0xffff {
                return false
            }
            i += 1
        }
    }
    {
        let mutable i = n
        while i < q.length() {
            let (r, g, b, a) = q[i].rgba()
            if r != 0 or g != 0 or b != 0 or a != 0xffff {
                return false
            }
            i += 1
        }
    }
    return true
}

let frames = ["../testdata/video-001.gif", "../testdata/video-005.gray.gif"]

function test_encode_all(mutable t: &testing::T, go1_dot5_fields: boolean, use_global_color_model: boolean) {
    const WIDTH = 150
    const HEIGHT = 103
    let mutable g0 = &GIF { image: ([&image::Paletted])::with_length(frames.length()), delay: ([integer])::with_length(frames.length()), loop_count: 5 }
    for (i, f) in frames {
        let (g, err) = read_gif(f)
        if err != nil {
            t.common.fatal(f, err)
        }
        let mutable m = g.image[0]
        if m.bounds().dx() != WIDTH or m.bounds().dy() != HEIGHT {
            t.common.fatalf("frame %d had unexpected bounds: got %v, want width/height = %d/%d", i, m.bounds(), WIDTH, HEIGHT)
        }
        g0.image[i] = m
    }
    let mutable global_color_model = nil as color::Palette as color::Model
    let mutable background_index = 0 as uint8
    if use_global_color_model {
        (global_color_model, background_index) = (palette::web_safe as color::Palette, 1 as uint8)
    }
    if go1_dot5_fields {
        g0.disposal = ([byte])::with_length(g0.image.length())
        for i in 0..<g0.disposal.length() {
            g0.disposal[i] = DISPOSAL_NONE
        }
        g0.config = image::Config { color_model: global_color_model, width: WIDTH, height: HEIGHT }
        g0.background_index = background_index
    }
    let mutable buf = bytes::Buffer {}
    {
        let err = encode_all(&buf, g0)
        if err != nil {
            t.common.fatal("EncodeAll:", err)
        }
    }
    let encoded = buf.bytes()
    let (config, mutable err) = decode_config(bytes::new_reader(encoded))
    if err != nil {
        t.common.fatal("DecodeConfig:", err)
    }
    let mutable g1: &GIF = nil
    (g1, err) = decode_all(bytes::new_reader(encoded))
    if err != nil {
        t.common.fatal("DecodeAll:", err)
    }
    if not reflect::deep_equal(config, g1.config) {
        t.common.errorf("DecodeConfig inconsistent with DecodeAll")
    }
    if not palettes_equal(assert_as<color::Palette>(g1.config.color_model), assert_as<color::Palette>(global_color_model)) {
        t.common.errorf("unexpected global color model")
    }
    {
        let w = g1.config.width
        let h = g1.config.height
        if w != WIDTH or h != HEIGHT {
            t.common.errorf("got config width * height = %d * %d, want %d * %d", w, h, WIDTH, HEIGHT)
        }
    }
    if g0.loop_count != g1.loop_count {
        t.common.errorf("loop counts differ: %d and %d", g0.loop_count, g1.loop_count)
    }
    if background_index != g1.background_index {
        t.common.errorf("background indexes differ: %d and %d", background_index, g1.background_index)
    }
    if g0.image.length() != g1.image.length() {
        t.common.fatalf("image lengths differ: %d and %d", g0.image.length(), g1.image.length())
    }
    if g1.image.length() != g1.delay.length() {
        t.common.fatalf("image and delay lengths differ: %d and %d", g1.image.length(), g1.delay.length())
    }
    if g1.image.length() != g1.disposal.length() {
        t.common.fatalf("image and disposal lengths differ: %d and %d", g1.image.length(), g1.disposal.length())
    }
    for i in 0..<g0.image.length() {
        let mutable m0 = g0.image[i]
        let mutable m1 = g1.image[i]
        if m0.bounds() != m1.bounds() {
            t.common.errorf("frame %d: bounds differ: %v and %v", i, m0.bounds(), m1.bounds())
        }
        let d0 = g0.delay[i]
        let d1 = g1.delay[i]
        if d0 != d1 {
            t.common.errorf("frame %d: delay values differ: %d and %d", i, d0, d1)
        }
        let mutable p0 = 0 as uint8
        let p1 = g1.disposal[i]
        if go1_dot5_fields {
            p0 = DISPOSAL_NONE
        }
        if p0 != p1 {
            t.common.errorf("frame %d: disposal values differ: %d and %d", i, p0, p1)
        }
    }
}

export function test_encode_all_go1_dot4(t: &testing::T) {
    test_encode_all(t, false, false)
}

export function test_encode_all_go1_dot5(t: &testing::T) {
    test_encode_all(t, true, false)
}

export function test_encode_all_go1_dot5_global_color_model(t: &testing::T) {
    test_encode_all(t, true, true)
}

export function test_encode_mismatch_delay(mutable t: &testing::T) {
    let mutable images = ([&image::Paletted])::with_length(2)
    for i in 0..<images.length() {
        images[i] = image::new_paletted(image::rect(0, 0, 5, 5), palette::plan9)
    }
    let g0 = &GIF { image: images, delay: ([integer])::with_length(1) }
    {
        let err = encode_all(io::discard, g0)
        if err == nil {
            t.common.error("expected error from mismatched delay and image slice lengths")
        }
    }
    let mutable g1 = &GIF { image: images, delay: ([integer])::with_length(images.length()), disposal: ([byte])::with_length(1) }
    for i in 0..<g1.disposal.length() {
        g1.disposal[i] = DISPOSAL_NONE
    }
    {
        let err = encode_all(io::discard, g1)
        if err == nil {
            t.common.error("expected error from mismatched disposal and image slice lengths")
        }
    }
}

export function test_encode_zero_gif(mutable t: &testing::T) {
    {
        let err = encode_all(io::discard, &GIF {})
        if err == nil {
            t.common.error("expected error from providing empty gif")
        }
    }
}

export function test_encode_all_frames_out_of_bounds(mutable t: &testing::T) {
    let images: [&image::Paletted] = [image::new_paletted(image::rect(0, 0, 5, 5), palette::plan9), image::new_paletted(image::rect(2, 2, 8, 8), palette::plan9), image::new_paletted(image::rect(3, 3, 4, 4), palette::plan9)]
    for upper_bound in [6, 10] {
        let g = &GIF {
            image: images,
            delay: ([integer])::with_length(images.length()),
            disposal: ([byte])::with_length(images.length()),
            config: image::Config { width: upper_bound, height: upper_bound },
        }
        let err = encode_all(io::discard, g)
        if upper_bound >= 8 {
            if err != nil {
                t.common.errorf("upperBound=%d: %v", upper_bound, err)
            }
        } else {
            if err == nil {
                t.common.errorf("upperBound=%d: got nil error, want non-nil", upper_bound)
            }
        }
    }
}

export function test_encode_non_zero_min_point(mutable t: &testing::T) {
    let points: [image::Point] = [
        image::Point { x: -8, y: -9 }, image::Point { x: -4, y: -4 },
        image::Point { x: -3, y: +3 }, image::Point { x: +0, y: +0 }, image::Point { x: +2, y: +2 }
    ]
    for p in points {
        let src = image::new_paletted(image::Rectangle { min: p, max: p.add(image::Point { x: 6, y: 6 }) }, palette::plan9)
        let mutable buf = bytes::Buffer {}
        {
            let err = encode(&buf, src, nil)
            if err != nil {
                t.common.errorf("p=%v: Encode: %v", p, err)
                continue
            }
        }
        let (m, err) = decode(&buf)
        if err != nil {
            t.common.errorf("p=%v: Decode: %v", p, err)
            continue
        }
        {
            let got = m.bounds()
            let want = image::rect(0, 0, 6, 6)
            if got != want {
                t.common.errorf("p=%v: got %v, want %v", p, got, want)
            }
        }
    }
    {
        let p = image::Point { x: +2, y: +2 }
        let mutable src = image::new_rgba(image::Rectangle { min: p, max: p.add(image::Point { x: 6, y: 6 }) })
        src.set_rgba(2, 2, color::RGBA { r: 0x22, g: 0x22, b: 0x22, a: 0xFF })
        src.set_rgba(3, 3, color::RGBA { r: 0x33, g: 0x33, b: 0x33, a: 0xFF })
        src.set_rgba(4, 4, color::RGBA { r: 0x44, g: 0x44, b: 0x44, a: 0xFF })
        src.set_rgba(5, 5, color::RGBA { r: 0x55, g: 0x55, b: 0x55, a: 0xFF })
        src.set_rgba(6, 6, color::RGBA { r: 0x66, g: 0x66, b: 0x66, a: 0xFF })
        src.set_rgba(7, 7, color::RGBA { r: 0x77, g: 0x77, b: 0x77, a: 0xFF })
        let mutable buf = bytes::Buffer {}
        {
            let err = encode(&buf, src, nil)
            if err != nil {
                t.common.errorf("gray-diagonal: Encode: %v", err)
                return
            }
        }
        let (m, err) = decode(&buf)
        if err != nil {
            t.common.errorf("gray-diagonal: Decode: %v", err)
            return
        }
        {
            let got = m.bounds()
            let want = image::rect(0, 0, 6, 6)
            if got != want {
                t.common.errorf("gray-diagonal: got %v, want %v", got, want)
                return
            }
        }
        let redness_at = function(x: integer, y: integer) -> uint32 {
            let (r, _, _, _) = m.at(x, y).rgba()
            return r >> 8
        }
        {
            let got = redness_at(0, 0)
            let want = 0x22 as uint32
            if got != want {
                t.common.errorf("gray-diagonal: rednessAt(0, 0): got 0x%02x, want 0x%02x", got, want)
            }
        }
        {
            let got = redness_at(5, 5)
            let want = 0x77 as uint32
            if got != want {
                t.common.errorf("gray-diagonal: rednessAt(5, 5): got 0x%02x, want 0x%02x", got, want)
            }
        }
    }
}

export function test_encode_implicit_config_size(mutable t: &testing::T) {
    for lower_bound in [-1, 0, 1] {
        let images: [&image::Paletted] = [image::new_paletted(image::rect(lower_bound, lower_bound, 4, 4), palette::plan9)]
        let g = &GIF { image: images, delay: ([integer])::with_length(images.length()) }
        let err = encode_all(io::discard, g)
        if lower_bound >= 0 {
            if err != nil {
                t.common.errorf("lowerBound=%d: %v", lower_bound, err)
            }
        } else {
            if err == nil {
                t.common.errorf("lowerBound=%d: got nil error, want non-nil", lower_bound)
            }
        }
    }
}

export function test_encode_palettes(mutable t: &testing::T) {
    const W = 5
    const H = 5
    let pals: [color::Palette] = [[color::RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0xff }, color::RGBA { r: 0x01, g: 0x00, b: 0x00, a: 0xff }, color::RGBA { r: 0x02, g: 0x00, b: 0x00, a: 0xff }], [color::RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0xff }, color::RGBA { r: 0x00, g: 0x01, b: 0x00, a: 0xff }], [color::RGBA { r: 0x00, g: 0x00, b: 0x03, a: 0xff }, color::RGBA { r: 0x00, g: 0x00, b: 0x02, a: 0xff }, color::RGBA { r: 0x00, g: 0x00, b: 0x01, a: 0xff }, color::RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0xff }], [
        color::RGBA { r: 0x10, g: 0x07, b: 0xf0, a: 0xff },
        color::RGBA { r: 0x20, g: 0x07, b: 0xf0, a: 0xff },
        color::RGBA { r: 0x30, g: 0x07, b: 0xf0, a: 0xff },
        color::RGBA { r: 0x40, g: 0x07, b: 0xf0, a: 0xff },
        color::RGBA { r: 0x50, g: 0x07, b: 0xf0, a: 0xff }
    ]]
    let g0 = &GIF {
        image: [image::new_paletted(image::rect(0, 0, W, H), pals[0]), image::new_paletted(image::rect(0, 0, W, H), pals[1]), image::new_paletted(image::rect(0, 0, W, H), pals[2]), image::new_paletted(image::rect(0, 0, W, H), pals[3])],
        delay: ([integer])::with_length(pals.length()),
        disposal: ([byte])::with_length(pals.length()),
        config: image::Config { color_model: pals[2], width: W, height: H },
    }
    let mutable buf = bytes::Buffer {}
    {
        let err = encode_all(&buf, g0)
        if err != nil {
            t.common.fatalf("EncodeAll: %v", err)
        }
    }
    let (g1, err) = decode_all(&buf)
    if err != nil {
        t.common.fatalf("DecodeAll: %v", err)
    }
    if g0.image.length() != g1.image.length() {
        t.common.fatalf("image lengths differ: %d and %d", g0.image.length(), g1.image.length())
    }
    for (i, m) in g1.image {
        {
            let got = m.palette
            let want = pals[i]
            if not palettes_equal(got, want) {
                t.common.errorf("frame %d:\ngot  %v\nwant %v", i, got, want)
            }
        }
    }
}

export function test_encode_bad_palettes(mutable t: &testing::T) {
    const W = 5
    const H = 5
    for n in [256, 257] {
        for nil_colors in [false, true] {
            let mutable pal = color::Palette::with_length(n)
            if not nil_colors {
                for i in 0..<pal.length() {
                    pal[i] = color::black
                }
            }
            let err = encode_all(io::discard, &GIF {
                image: [image::new_paletted(image::rect(0, 0, W, H), pal)],
                delay: ([integer])::with_length(1),
                disposal: ([byte])::with_length(1),
                config: image::Config { color_model: pal, width: W, height: H },
            })
            let got = err != nil
            let want = n > 256 or nil_colors
            if got != want {
                t.common.errorf("n=%d, nilColors=%t: err != nil: got %t, want %t", n, nil_colors, got, want)
            }
        }
    }
}

export function test_color_tables_match(mutable t: &testing::T) {
    const TR_IDX = 100
    let global = palette::plan9 as color::Palette
    {
        let rgb = assert_as<color::RGBA>(global[TR_IDX])
        if rgb.r == 0 and rgb.g == 0 and rgb.b == 0 {
            t.common.fatalf("trIdx (%d) is already black", TR_IDX)
        }
    }
    let mutable local = (nil as color::Palette).extend(global)
    local[TR_IDX] = color::RGBA {}
    const TEST_LEN = 3 * 256
    const PADDED = 7
    let mutable e = &Encoder {}
    {
        let (l, err) = encode_color_table(e.global_color_table[..], global, PADDED)
        if err != nil or l != TEST_LEN {
            t.common.fatalf("Failed to encode global color table: got %d, %v; want nil, %d", l, err, TEST_LEN)
        }
    }
    {
        let (l, err) = encode_color_table(e.local_color_table[..], local, PADDED)
        if err != nil or l != TEST_LEN {
            t.common.fatalf("Failed to encode local color table: got %d, %v; want nil, %d", l, err, TEST_LEN)
        }
    }
    if bytes::equal(e.global_color_table[..<TEST_LEN], e.local_color_table[..<TEST_LEN]) {
        t.common.fatal("Encoded color tables are equal, expected mismatch")
    }
    if not e.color_tables_match(local.length(), TR_IDX) {
        t.common.fatal("colorTablesMatch() == false, expected true")
    }
}

export function test_encode_cropped_sub_images(mutable t: &testing::T) {
    let mutable whole = image::new_paletted(image::rect(0, 0, 100, 100), palette::plan9)
    let sub_images: [image::Rectangle] = [
        image::rect(0, 0, 50, 50), image::rect(50, 0, 100, 50), image::rect(0, 50, 50, 50),
        image::rect(50, 50, 100, 100), image::rect(25, 25, 75, 75), image::rect(0, 0, 100, 50),
        image::rect(0, 50, 100, 100), image::rect(0, 0, 50, 100), image::rect(50, 0, 100, 100)
    ]
    for sr in sub_images {
        let si = whole.sub_image(sr)
        let buf = bytes::new_buffer(nil)
        {
            let err = encode(buf, si, nil)
            if err != nil {
                t.common.errorf("Encode: sr=%v: %v", sr, err)
                continue
            }
        }
        {
            let (_, err) = decode(buf)
            if err != nil {
                t.common.errorf("Decode: sr=%v: %v", sr, err)
            }
        }
    }
}

struct OffsetImage {
    export image: image::Image,
    export rect: image::Rectangle,
}

export function (self_recv: OffsetImage).at(x: integer, y: integer) -> color::Color {
    return self_recv.image.at(x, y)
}

export function (self_recv: OffsetImage).color_model() -> color::Model {
    return self_recv.image.color_model()
}

export function (i: OffsetImage).bounds() -> image::Rectangle {
    return i.rect
}

export function test_encode_wrapped_image(mutable t: &testing::T) {
    let (m0, mutable err) = read_img("../testdata/video-001.gif")
    if err != nil {
        t.common.fatalf("readImg: %v", err)
    }
    let mutable buf = &bytes::Buffer {}
    let mutable w0 = OffsetImage { image: m0, rect: m0.bounds() }
    err = encode(buf, w0, nil)
    if err != nil {
        t.common.fatalf("Encode: %v", err)
    }
    let mutable w1: image::Image = nil
    (w1, err) = decode(buf)
    if err != nil {
        t.common.fatalf("Dencode: %v", err)
    }
    let mutable avg_delta = average_delta(m0, w1)
    if avg_delta > 0 {
        t.common.fatalf("Wrapped: average delta is too high. expected: 0, got %d", avg_delta)
    }
    let b0 = image::Rectangle { min: image::Point { x: 128, y: 64 }, max: image::Point { x: 256, y: 128 } }
    w0 = OffsetImage { image: m0, rect: b0 }
    buf = &bytes::Buffer {}
    err = encode(buf, w0, nil)
    if err != nil {
        t.common.fatalf("Encode: %v", err)
    }
    (w1, err) = decode(buf)
    if err != nil {
        t.common.fatalf("Dencode: %v", err)
    }
    let b1 = image::Rectangle { min: image::Point { x: 0, y: 0 }, max: image::Point { x: 128, y: 64 } }
    avg_delta = average_delta_bound(m0, w1, b0, b1)
    if avg_delta > 0 {
        t.common.fatalf("Wrapped and offset: average delta is too high. expected: 0, got %d", avg_delta)
    }
}

export function benchmark_encode_random_paletted(mutable b: &testing::B) {
    let mutable paletted = image::new_paletted(image::rect(0, 0, 640, 480), palette::plan9)
    let mutable rnd = rand::new(rand::new_source(123))
    for i in 0..<paletted.pix.length() {
        paletted.pix[i] = rnd.intn(256) as uint8
    }
    b.set_bytes(640 * 480 * 1)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, paletted, nil)
            i += 1
        }
    }
}

export function benchmark_encode_random_rgba(mutable b: &testing::B) {
    let mutable rgba = image::new_rgba(image::rect(0, 0, 640, 480))
    let bo = rgba.bounds()
    let mutable rnd = rand::new(rand::new_source(123))
    {
        let mutable y = bo.min.y
        while y < bo.max.y {
            {
                let mutable x = bo.min.x
                while x < bo.max.x {
                    rgba.set_rgba(x, y, color::RGBA { r: rnd.intn(256) as uint8, g: rnd.intn(256) as uint8, b: rnd.intn(256) as uint8, a: 255 })
                    x += 1
                }
            }
            y += 1
        }
    }
    b.set_bytes(640 * 480 * 4)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, rgba, nil)
            i += 1
        }
    }
}

export function benchmark_encode_realistic_paletted(mutable b: &testing::B) {
    let (img, err) = read_img("../testdata/video-001.png")
    if err != nil {
        b.common.fatalf("readImg: %v", err)
    }
    let bo = img.bounds()
    let paletted = image::new_paletted(bo, palette::plan9)
    draw::draw(paletted, bo, img, bo.min, draw::SRC)
    b.set_bytes((bo.dx() * bo.dy() * 1) as int64)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, paletted, nil)
            i += 1
        }
    }
}

export function benchmark_encode_realistic_rgba(mutable b: &testing::B) {
    let (img, err) = read_img("../testdata/video-001.png")
    if err != nil {
        b.common.fatalf("readImg: %v", err)
    }
    let bo = img.bounds()
    let rgba = image::new_rgba(bo)
    draw::draw(rgba, bo, img, bo.min, draw::SRC)
    b.set_bytes((bo.dx() * bo.dy() * 4) as int64)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, rgba, nil)
            i += 1
        }
    }
}
