// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/gif/reader_test.go
module gif

import bytes
import compress.lzw
import encoding.hex
import image
import image.color
import image.color.palette
import io
import os
import reflect
import runtime
import runtime.debug
import strings
import testing

const HEADER_STR = "GIF89a" + "\x02\x00\x01\x00" + "\x80\x00\x00"

const PALETTE_STR = "\x10\x20\x30\x40\x50\x60"

const TRAILER_STR = "\x3b"

// lzw_encode returns an LZW encoding (with 2-bit literals) of in.
function lzw_encode(in: [byte]) -> [byte] {
    let mutable b = &bytes::Buffer {}
    let w = lzw::new_writer(b, lzw::LSB, 2)
    {
        let (_, err) = w.write(in)
        if err != nil {
            panic(err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            panic(err)
        }
    }
    return b.bytes()
}

export function test_decode(mutable t: &testing::T) {
    // EXTRA contains superfluous bytes to inject into the GIF, either at the end
    // of an existing data sub-block (past the LZW End of Information code) or in
    // a separate data sub-block. The 0x02 values are arbitrary.
    const EXTRA = "\x02\x02\x02\x02"
    let test_cases: [struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error }] = [struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 0,
        extra_existing: 0,
        extra_separate: 0,
        want_err: err_not_enough,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 1,
        extra_existing: 0,
        extra_separate: 0,
        want_err: err_not_enough,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 2,
        extra_existing: 0,
        extra_separate: 0,
        want_err: nil,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 2,
        extra_existing: 0,
        extra_separate: 1,
        want_err: nil,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 2,
        extra_existing: 0,
        extra_separate: 2,
        want_err: err_too_much,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 3,
        extra_existing: 0,
        extra_separate: 0,
        want_err: err_too_much,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 2,
        extra_existing: 1,
        extra_separate: 0,
        want_err: nil,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 2,
        extra_existing: 2,
        extra_separate: 0,
        want_err: nil,
    }, struct { n_pix: integer, extra_existing: integer, extra_separate: integer, want_err: Error } {
        n_pix: 2,
        extra_existing: 1,
        extra_separate: 1,
        want_err: err_too_much,
    }]
    for tc in test_cases {
        let mutable b = &bytes::Buffer {}
        b.write_string(HEADER_STR)
        b.write_string(PALETTE_STR)
        b.write_string("\x2c\x00\x00\x00\x00\x02\x00\x01\x00\x00\x02")
        if tc.n_pix > 0 {
            let enc = lzw_encode(([byte])::with_length(tc.n_pix))
            if enc.length() + tc.extra_existing > 0xff {
                t.common.errorf("nPix=%d, extraExisting=%d, extraSeparate=%d: compressed length %d is too large", tc.n_pix, tc.extra_existing, tc.extra_separate, enc.length())
                continue
            }
            b.write_byte((enc.length() + tc.extra_existing) as byte)
            b.write(enc)
            b.write_string(EXTRA[..<tc.extra_existing])
        }
        if tc.extra_separate > 0 {
            b.write_byte(tc.extra_separate as byte)
            b.write_string(EXTRA[..<tc.extra_separate])
        }
        b.write_byte(0x00)
        b.write_string(TRAILER_STR)
        let (got, err) = decode(b)
        if err != tc.want_err {
            t.common.errorf("nPix=%d, extraExisting=%d, extraSeparate=%d\ngot  %v\nwant %v", tc.n_pix, tc.extra_existing, tc.extra_separate, err, tc.want_err)
        }
        if tc.want_err != nil {
            continue
        }
        let want = &image::Paletted {
            pix: [0, 0],
            stride: 2,
            rect: image::rect(0, 0, 2, 1),
            palette: [color::RGBA { r: 0x10, g: 0x20, b: 0x30, a: 0xff }, color::RGBA { r: 0x40, g: 0x50, b: 0x60, a: 0xff }],
        }
        if not reflect::deep_equal(got, want) {
            t.common.errorf("nPix=%d, extraExisting=%d, extraSeparate=%d\ngot  %v\nwant %v", tc.n_pix, tc.extra_existing, tc.extra_separate, got, want)
        }
    }
}

export function test_transparent_index(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    b.write_string(HEADER_STR)
    b.write_string(PALETTE_STR)
    {
        let mutable transparent_index = 0
        while transparent_index < 3 {
            if transparent_index < 2 {
                b.write_string("\x21\xf9\x04\x01\x00\x00")
                b.write_byte(transparent_index as byte)
                b.write_byte(0)
            }
            b.write_string("\x2c\x00\x00\x00\x00\x02\x00\x01\x00\x00\x02")
            let enc = lzw_encode([0x00, 0x00])
            if enc.length() > 0xff {
                t.common.fatalf("compressed length %d is too large", enc.length())
            }
            b.write_byte(enc.length() as byte)
            b.write(enc)
            b.write_byte(0x00)
            transparent_index += 1
        }
    }
    b.write_string(TRAILER_STR)
    let (g, err) = decode_all(b)
    if err != nil {
        t.common.fatalf("DecodeAll: %v", err)
    }
    let c0 = color::RGBA { r: PALETTE_STR[0], g: PALETTE_STR[1], b: PALETTE_STR[2], a: 0xff }
    let c1 = color::RGBA { r: PALETTE_STR[3], g: PALETTE_STR[4], b: PALETTE_STR[5], a: 0xff }
    let cz = color::RGBA {}
    let wants: [color::Palette] = [[cz, c1], [c0, cz], [c0, c1]]
    if g.image.length() != wants.length() {
        t.common.fatalf("got %d images, want %d", g.image.length(), wants.length())
    }
    for (i, want) in wants {
        let got = g.image[i].palette
        if not reflect::deep_equal(got, want) {
            t.common.errorf("palette #%d:\ngot  %v\nwant %v", i, got, want)
        }
    }
}

// test_gif is a simple GIF that we can modify to test different scenarios.
let test_gif: [byte] = [
    'G', 'I', 'F', '8', '9', 'a', 1, 0, 1, 0, 128, 0, 0, 0, 0, 0, 1, 1, 1, 0x21, 0xf9, 0x04,
    0x00, 0x00, 0x00, 0xff, 0x00, 0x2c, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
    0x02, 0x02, 0x4c, 0x01, 0x00, 0x3b
]

function try(mutable t: &testing::T, b: [byte], want: string) {
    let (_, err) = decode_all(bytes::new_reader(b))
    let mutable got: string = ""
    if err != nil {
        got = err.error()
    }
    if got != want {
        t.common.fatalf("got %v, want %v", got, want)
    }
}

export function test_bounds(t: &testing::T) {
    let mutable gif = ([byte])::with_length(test_gif.length())
    gif.copy_from(test_gif)
    gif[32] = 2
    let mutable want = "gif: frame bounds larger than image bounds"
    try(t, gif, want)
    gif[32] = 0
    want = "gif: too much image data"
    try(t, gif, want)
    gif[32] = 1
    want = "gif: frame bounds larger than image bounds"
    {
        let mutable i = 0
        while i < 4 {
            gif[32 + i] = 0xff
            i += 1
        }
    }
    try(t, gif, want)
}

export function test_no_palette(t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    b.write_string(HEADER_STR[..<HEADER_STR.length() - 3])
    b.write_string("\x00\x00\x00")
    b.write_string("\x2c\x00\x00\x00\x00\x02\x00\x01\x00\x00\x02")
    let enc = lzw_encode([0x00, 0x03])
    b.write_byte(enc.length() as byte)
    b.write(enc)
    b.write_byte(0x00)
    b.write_string(TRAILER_STR)
    try(t, b.bytes(), "gif: no color table")
}

export function test_pixel_outside_palette_range(t: &testing::T) {
    for pval in [0, 1, 2, 3] {
        let mutable b = &bytes::Buffer {}
        b.write_string(HEADER_STR)
        b.write_string(PALETTE_STR)
        b.write_string("\x2c\x00\x00\x00\x00\x02\x00\x01\x00\x00\x02")
        let enc = lzw_encode([pval, pval])
        b.write_byte(enc.length() as byte)
        b.write(enc)
        b.write_byte(0x00)
        b.write_string(TRAILER_STR)
        let mutable want = ""
        if pval >= 2 {
            want = "gif: invalid pixel value"
        }
        try(t, b.bytes(), want)
    }
}

export function test_transparent_pixel_outside_palette_range(t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    b.write_string(HEADER_STR)
    b.write_string(PALETTE_STR)
    b.write_string("\x21\xf9\x04\x01\x00\x00\x03\x00")
    b.write_string("\x2c\x00\x00\x00\x00\x02\x00\x01\x00\x00\x02")
    let enc = lzw_encode([0x03, 0x03])
    b.write_byte(enc.length() as byte)
    b.write(enc)
    b.write_byte(0x00)
    b.write_string(TRAILER_STR)
    try(t, b.bytes(), "")
}

export function test_loop_count(mutable t: &testing::T) {
    let test_cases: [struct { name: string, data: [byte], loop_count: integer }] = [struct { name: string, data: [byte], loop_count: integer } { name: "loopcount-missing", data: ("GIF89a000\x00000" + ",0\x00\x00\x00\n\x00\n\x00\x80000000" + "\x02\b\xf01u\xb9\xfdal\x05\x00;") as [byte], loop_count: -1 }, struct { name: string, data: [byte], loop_count: integer } { name: "loopcount-0", data: ("GIF89a000\x00000" + "!\xff\vNETSCAPE2.0\x03\x01\x00\x00\x00" + ",0\x00\x00\x00\n\x00\n\x00\x80000000" + "\x02\b\xf01u\xb9\xfdal\x05\x00" + ",0\x00\x00\x00\n\x00\n\x00\x80000000" + "\x02\b\xf01u\xb9\xfdal\x05\x00;") as [byte], loop_count: 0 }, struct { name: string, data: [byte], loop_count: integer } { name: "loopcount-1", data: ("GIF89a000\x00000" + "!\xff\vNETSCAPE2.0\x03\x01\x01\x00\x00" + ",0\x00\x00\x00\n\x00\n\x00\x80000000" + "\x02\b\xf01u\xb9\xfdal\x05\x00" + ",0\x00\x00\x00\n\x00\n\x00\x80000000" + "\x02\b\xf01u\xb9\xfdal\x05\x00;") as [byte], loop_count: 1 }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (img, mutable err) = decode_all(bytes::new_reader(tc.data))
            if err != nil {
                t.common.fatal("DecodeAll:", err)
            }
            let w = &bytes::Buffer {}
            err = encode_all(w, img)
            if err != nil {
                t.common.fatal("EncodeAll:", err)
            }
            let mutable img1: &GIF = nil
            (img1, err) = decode_all(w)
            if err != nil {
                t.common.fatal("DecodeAll:", err)
            }
            if img.loop_count != tc.loop_count {
                t.common.errorf("loop count mismatch: %d vs %d", img.loop_count, tc.loop_count)
            }
            if img.loop_count != img1.loop_count {
                t.common.errorf("loop count failed round-trip: %d vs %d", img.loop_count, img1.loop_count)
            }
        })
    }
}

export function test_unexpected_eof(mutable t: &testing::T) {
    {
        let mutable i = test_gif.length() - 1
        while i >= 0 {
            let (_, err) = decode_all(bytes::new_reader(test_gif[..<i]))
            if err == err_not_enough {
                i -= 1
                continue
            }
            let mutable text = ""
            if err != nil {
                text = err.error()
            }
            if not strings::has_prefix(text, "gif:") or not strings::has_suffix(text, ": unexpected EOF") {
                t.common.errorf("Decode(testGIF[:%d]) = %v, want gif: ...: unexpected EOF", i, err)
            }
            i -= 1
        }
    }
}

// See golang.org/issue/22237
export function test_decode_memory_consumption(mutable t: &testing::T) {
    const FRAMES = 3000
    let img = image::new_paletted(image::Rectangle { max: image::Point { x: 1, y: 1 } }, palette::web_safe)
    let mutable huge_gif = &GIF { image: ([&image::Paletted])::with_length(FRAMES), delay: ([integer])::with_length(FRAMES), disposal: ([byte])::with_length(FRAMES) }
    {
        let mutable i = 0
        while i < FRAMES {
            huge_gif.image[i] = img
            huge_gif.delay[i] = 60
            i += 1
        }
    }
    let buf = &bytes::Buffer {}
    {
        let err = encode_all(buf, huge_gif)
        if err != nil {
            t.common.fatal("EncodeAll:", err)
        }
    }
    let s0 = &runtime::MemStats {}
    let s1 = &runtime::MemStats {}
    runtime::gc()
    defer debug::set_gc_percent(debug::set_gc_percent(5))
    runtime::read_mem_stats(s0)
    {
        let (_, err) = decode(buf)
        if err != nil {
            t.common.fatal("Decode:", err)
        }
    }
    runtime::read_mem_stats(s1)
    {
        let heap_diff = (s1.heap_alloc - s0.heap_alloc) as int64
        if heap_diff > 30 << 20 {
            t.common.fatalf("Decode of %d frames increased heap by %dMB", FRAMES, heap_diff >> 20)
        }
    }
}

export function benchmark_decode(mutable b: &testing::B) {
    let (data, mutable err) = os::read_file("../testdata/video-001.gif")
    if err != nil {
        b.common.fatal(err)
    }
    let mutable cfg = image::Config {}
    (cfg, err) = decode_config(bytes::new_reader(data))
    if err != nil {
        b.common.fatal(err)
    }
    b.set_bytes((cfg.width * cfg.height) as int64)
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            decode(bytes::new_reader(data))
            i += 1
        }
    }
}

export function test_reencode_extended_palette(mutable t: &testing::T) {
    let (data, mutable err) = hex::decode_string("4749463839616c02020157220221ff0b280154ffffffff00000021474946306127dc213000ff84ff840000000000800021ffffffff8f4e4554530041508f8f0202020000000000000000000000000202020202020207020202022f31050000000000000021f904ab2c3826002c00000000c00001009800462b07fc1f02061202020602020202220202930202020202020202020202020286090222202222222222222222222222222222222222222222222222222220222222222222222222222222222222222222222222222222221a22222222332223222222222222222222222222222222222222224b222222222222002200002b474946312829021f0000000000cbff002f0202073121f904ab2c2c000021f92c3803002c00e0c0000000f932")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable img: image::Image = nil
    (img, err) = decode(bytes::new_reader(data))
    if err != nil {
        t.common.fatal(err)
    }
    err = encode(io::discard, img, &Options { num_colors: 1 })
    if err != nil {
        t.common.fatal(err)
    }
}
