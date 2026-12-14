// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/png/writer_test.go
module png

import bytes
import compress.zlib
import encoding.binary
import fmt
import image
import image.color
import image.draw
import io
import testing

function diff(m0: image::Image, m1: image::Image) -> Error {
    let b0 = m0.bounds()
    let b1 = m1.bounds()
    if not b0.size().eq(b1.size()) {
        return fmt::errorf("dimensions differ: %v vs %v", b0, b1)
    }
    let dx = b1.min.x - b0.min.x
    let dy = b1.min.y - b0.min.y
    {
        let mutable y = b0.min.y
        while y < b0.max.y {
            {
                let mutable x = b0.min.x
                while x < b0.max.x {
                    let c0 = m0.at(x, y)
                    let c1 = m1.at(x + dx, y + dy)
                    let (r0, g0, b0, a0) = c0.rgba()
                    let (r1, g1, b1, a1) = c1.rgba()
                    if r0 != r1 or g0 != g1 or b0 != b1 or a0 != a1 {
                        return fmt::errorf("colors differ at (%d, %d): %T%v vs %T%v", x, y, c0, c0, c1, c1)
                    }
                    x += 1
                }
            }
            y += 1
        }
    }
    return nil
}

function encode_decode(m: image::Image) -> (image::Image, Error) {
    let mutable b = bytes::Buffer {}
    let err = encode(&b, m)
    if err != nil {
        return (nil, err)
    }
    return decode(&b)
}

function convert_to_nrgba(m: image::Image) -> &image::NRGBA {
    let b = m.bounds()
    let ret = image::new_nrgba(b)
    draw::draw(ret, b, m, b.min, draw::SRC)
    return ret
}

export function test_writer(mutable t: &testing::T) {
    let mutable names = filenames
    if testing::short() {
        names = filenames_short
    }
    for fn in names {
        let qfn = "testdata/pngsuite/" + fn + ".png"
        let (m0, mutable err) = read_png(qfn)
        if err != nil {
            t.common.error(fn, err)
            continue
        }
        let mutable m1: image::Image = nil
        (m1, err) = read_png(qfn)
        if err != nil {
            t.common.error(fn, err)
            continue
        }
        let mutable m2: image::Image = nil
        (m2, err) = encode_decode(m1)
        if err != nil {
            t.common.error(fn, err)
            continue
        }
        err = diff(m0, m2)
        if err != nil {
            t.common.error(fn, err)
            continue
        }
    }
}

export function test_writer_paletted(mutable t: &testing::T) {
    const WIDTH = 32
    const HEIGHT = 16
    let test_cases: [struct { plen: integer, bitdepth: uint8, datalen: integer }] = [
        struct { plen: integer, bitdepth: byte, datalen: integer } { plen: 256, bitdepth: 8, datalen: (1 + WIDTH) * HEIGHT },
        struct { plen: integer, bitdepth: byte, datalen: integer } { plen: 128, bitdepth: 8, datalen: (1 + WIDTH) * HEIGHT },
        struct { plen: integer, bitdepth: byte, datalen: integer } { plen: 16, bitdepth: 4, datalen: (1 + WIDTH / 2) * HEIGHT },
        struct { plen: integer, bitdepth: byte, datalen: integer } { plen: 4, bitdepth: 2, datalen: (1 + WIDTH / 4) * HEIGHT },
        struct { plen: integer, bitdepth: byte, datalen: integer } { plen: 2, bitdepth: 1, datalen: (1 + WIDTH / 8) * HEIGHT }
    ]
    for tc in test_cases {
        t.run(fmt::sprintf("plen-%d", tc.plen), function(mutable t: &testing::T) {
            let mutable palette = color::Palette::with_length(tc.plen)
            for i in 0..<palette.length() {
                palette[i] = color::NRGBA { r: i as uint8, g: i as uint8, b: i as uint8, a: 255 }
            }
            let mutable m0 = image::new_paletted(image::rect(0, 0, WIDTH, HEIGHT), palette)
            let mutable i = 0
            {
                let mutable y = 0
                while y < HEIGHT {
                    {
                        let mutable x = 0
                        while x < WIDTH {
                            m0.set_color_index(x, y, (i % tc.plen) as uint8)
                            i += 1
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            let mutable b = bytes::Buffer {}
            {
                let err = encode(&b, m0)
                if err != nil {
                    t.common.error(err)
                    return
                }
            }
            const CHUNK_FIELDS_LENGTH = 12
            let data = b.bytes()
            i = PNG_HEADER.length()
            while i < data.length() - CHUNK_FIELDS_LENGTH {
                let length = binary::big_endian.uint32(data[i..<i + 4])
                let name = data[i + 4..<i + 8] as string
                when name is {
                    "IHDR" => {
                        let bitdepth = data[i + 8 + 8]
                        if bitdepth != tc.bitdepth {
                            t.common.errorf("got bitdepth %d, want %d", bitdepth, tc.bitdepth)
                        }
                    }
                    "IDAT" => {
                        let (r, mutable err) = zlib::new_reader(bytes::new_reader(data[i + 8..<i + 8 + (length as integer)]))
                        if err != nil {
                            t.common.error(err)
                            return
                        }
                        let mutable n: int64 = 0
                        (n, err) = io::copy(io::discard, r)
                        if err != nil {
                            t.common.errorf("got error while reading image data: %v", err)
                        }
                        if n != tc.datalen as int64 {
                            t.common.errorf("got uncompressed data length %d, want %d", n, tc.datalen)
                        }
                    }
                }
                i += CHUNK_FIELDS_LENGTH + (length as integer)
            }
        })
    }
}

export function test_writer_levels(mutable t: &testing::T) {
    let m = image::new_nrgba(image::rect(0, 0, 100, 100))
    let mutable b1 = bytes::Buffer {}
    let mutable b2 = bytes::Buffer {}
    {
        let err = (&Encoder {}).encode(&b1, m)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable noenc = &Encoder { compression_level: NO_COMPRESSION }
    {
        let err = noenc.encode(&b2, m)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if b2.len() <= b1.len() {
        t.common.error("DefaultCompression encoding was larger than NoCompression encoding")
    }
    {
        let (_, err) = decode(&b1)
        if err != nil {
            t.common.error("cannot decode DefaultCompression")
        }
    }
    {
        let (_, err) = decode(&b2)
        if err != nil {
            t.common.error("cannot decode NoCompression")
        }
    }
}

export function test_sub_image(mutable t: &testing::T) {
    let mutable m0 = image::new_rgba(image::rect(0, 0, 256, 256))
    {
        let mutable y = 0
        while y < 256 {
            {
                let mutable x = 0
                while x < 256 {
                    m0.set(x, y, color::RGBA { r: x as uint8, g: y as uint8, b: 0, a: 255 })
                    x += 1
                }
            }
            y += 1
        }
    }
    m0 = assert_as<&image::RGBA>(m0.sub_image(image::rect(50, 30, 250, 130)))
    let (m1, mutable err) = encode_decode(m0)
    if err != nil {
        t.common.error(err)
        return
    }
    err = diff(m0, m1)
    if err != nil {
        t.common.error(err)
        return
    }
}

export function test_write_rgba(mutable t: &testing::T) {
    const WIDTH = 640
    const HEIGHT = 480
    let transparent_img = image::new_rgba(image::rect(0, 0, WIDTH, HEIGHT))
    let mutable opaque_img = image::new_rgba(image::rect(0, 0, WIDTH, HEIGHT))
    let mutable mixed_img = image::new_rgba(image::rect(0, 0, WIDTH, HEIGHT))
    let mutable translucent_img = image::new_rgba(image::rect(0, 0, WIDTH, HEIGHT))
    {
        let mutable y = 0
        while y < HEIGHT {
            {
                let mutable x = 0
                while x < WIDTH {
                    let opaque_color = color::RGBA { r: x as uint8, g: y as uint8, b: (y + x) as uint8, a: 255 }
                    let translucent_color = color::RGBA { r: (x as uint8) % 128, g: (y as uint8) % 128, b: ((y + x) as uint8) % 128, a: 128 }
                    opaque_img.set(x, y, opaque_color)
                    translucent_img.set(x, y, translucent_color)
                    if y % 2 == 0 {
                        mixed_img.set(x, y, opaque_color)
                    }
                    x += 1
                }
            }
            y += 1
        }
    }
    let test_cases: [struct { name: string, img: image::Image }] = [struct { name: string, img: image::Image } { name: "Transparent RGBA", img: transparent_img }, struct { name: string, img: image::Image } { name: "Opaque RGBA", img: opaque_img }, struct { name: string, img: image::Image } { name: "50/50 Transparent/Opaque RGBA", img: mixed_img }, struct { name: string, img: image::Image } { name: "RGBA with variable alpha", img: translucent_img }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let m0 = tc.img
            let (m1, mutable err) = encode_decode(m0)
            if err != nil {
                t.common.fatal(err)
            }
            err = diff(convert_to_nrgba(m0), m1)
            if err != nil {
                t.common.error(err)
            }
        })
    }
}

export function benchmark_encode_gray(mutable b: &testing::B) {
    let img = image::new_gray(image::rect(0, 0, 640, 480))
    b.set_bytes(640 * 480 * 1)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img)
            i += 1
        }
    }
}

struct Pool {
    b: &EncoderBuffer,
}

export function (p: &Pool).get() -> &EncoderBuffer {
    return p.b
}

export function (mutable p: &Pool).put(b: &EncoderBuffer) {
    p.b = b
}

export function benchmark_encode_gray_with_buffer_pool(mutable b: &testing::B) {
    let img = image::new_gray(image::rect(0, 0, 640, 480))
    let mutable e = Encoder { buffer_pool: &Pool {} }
    b.set_bytes(640 * 480 * 1)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            e.encode(io::discard, img)
            i += 1
        }
    }
}

export function benchmark_encode_nrgb_opaque(mutable b: &testing::B) {
    let mutable img = image::new_nrgba(image::rect(0, 0, 640, 480))
    let bo = img.bounds()
    {
        let mutable y = bo.min.y
        while y < bo.max.y {
            {
                let mutable x = bo.min.x
                while x < bo.max.x {
                    img.set(x, y, color::NRGBA { r: 0, g: 0, b: 0, a: 255 })
                    x += 1
                }
            }
            y += 1
        }
    }
    if not img.opaque() {
        b.common.fatal("expected image to be opaque")
    }
    b.set_bytes(640 * 480 * 4)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img)
            i += 1
        }
    }
}

export function benchmark_encode_nrgba(mutable b: &testing::B) {
    let mutable img = image::new_nrgba(image::rect(0, 0, 640, 480))
    if img.opaque() {
        b.common.fatal("expected image not to be opaque")
    }
    b.set_bytes(640 * 480 * 4)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img)
            i += 1
        }
    }
}

export function benchmark_encode_paletted(mutable b: &testing::B) {
    let img = image::new_paletted(image::rect(0, 0, 640, 480), [color::RGBA { r: 0, g: 0, b: 0, a: 255 }, color::RGBA { r: 255, g: 255, b: 255, a: 255 }])
    b.set_bytes(640 * 480 * 1)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img)
            i += 1
        }
    }
}

export function benchmark_encode_rgb_opaque(mutable b: &testing::B) {
    let mutable img = image::new_rgba(image::rect(0, 0, 640, 480))
    let bo = img.bounds()
    {
        let mutable y = bo.min.y
        while y < bo.max.y {
            {
                let mutable x = bo.min.x
                while x < bo.max.x {
                    img.set(x, y, color::RGBA { r: 0, g: 0, b: 0, a: 255 })
                    x += 1
                }
            }
            y += 1
        }
    }
    if not img.opaque() {
        b.common.fatal("expected image to be opaque")
    }
    b.set_bytes(640 * 480 * 4)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img)
            i += 1
        }
    }
}

export function benchmark_encode_rgba(mutable b: &testing::B) {
    const WIDTH = 640
    const HEIGHT = 480
    let mutable img = image::new_rgba(image::rect(0, 0, WIDTH, HEIGHT))
    {
        let mutable y = 0
        while y < HEIGHT {
            {
                let mutable x = 0
                while x < WIDTH {
                    let percent = (x + y) % 100
                    when {
                        percent < 10 => {
                            img.set(x, y, color::NRGBA { r: x as uint8, g: y as uint8, b: (x * y) as uint8, a: percent as uint8 })
                        }
                        percent < 40 => {
                            img.set(x, y, color::NRGBA { r: x as uint8, g: y as uint8, b: (x * y) as uint8, a: 0 })
                        }
                        _ => {
                            img.set(x, y, color::NRGBA { r: x as uint8, g: y as uint8, b: (x * y) as uint8, a: 255 })
                        }
                    }
                    x += 1
                }
            }
            y += 1
        }
    }
    if img.opaque() {
        b.common.fatal("expected image not to be opaque")
    }
    b.set_bytes(WIDTH * HEIGHT * 4)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            encode(io::discard, img)
            i += 1
        }
    }
}
