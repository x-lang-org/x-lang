// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/png/reader_test.go
module png

import bufio
import bytes
import fmt
import image
import image.color
import io
import os
import reflect
import strings
import testing

let filenames = [
    "basn0g01", "basn0g01-30", "basn0g02", "basn0g02-29", "basn0g04", "basn0g04-31",
    "basn0g08", "basn0g16", "basn2c08", "basn2c16", "basn3p01", "basn3p02", "basn3p04",
    "basn3p04-31i", "basn3p08", "basn3p08-trns", "basn4a08", "basn4a16", "basn6a08",
    "basn6a16", "ftbbn0g01", "ftbbn0g02", "ftbbn0g04", "ftbbn2c16", "ftbbn3p08", "ftbgn2c16",
    "ftbgn3p08", "ftbrn2c08", "ftbwn0g16", "ftbwn3p08", "ftbyn3p08", "ftp0n0g08", "ftp0n2c08",
    "ftp0n3p08", "ftp1n3p08"
]

let filenames_paletted = ["basn3p01", "basn3p02", "basn3p04", "basn3p08", "basn3p08-trns"]

let filenames_short = ["basn0g01", "basn0g04-31", "basn6a16"]

function read_png(filename: string) -> (image::Image, Error) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return decode(f)
}

// fakeb_kg_ds maps from filenames to fake bKGD chunks for our approximation to
// the sng command-line tool. Package png doesn't keep that metadata when
// png.Decode returns an image.Image.
let fakeb_kg_ds = {
    "ftbbn0g01": "bKGD {gray: 0;}\n",
    "ftbbn0g02": "bKGD {gray: 0;}\n",
    "ftbbn0g04": "bKGD {gray: 0;}\n",
    "ftbbn2c16": "bKGD {red: 0;  green: 0;  blue: 65535;}\n",
    "ftbbn3p08": "bKGD {index: 245}\n",
    "ftbgn2c16": "bKGD {red: 0;  green: 65535;  blue: 0;}\n",
    "ftbgn3p08": "bKGD {index: 245}\n",
    "ftbrn2c08": "bKGD {red: 255;  green: 0;  blue: 0;}\n",
    "ftbwn0g16": "bKGD {gray: 65535;}\n",
    "ftbwn3p08": "bKGD {index: 0}\n",
    "ftbyn3p08": "bKGD {index: 245}\n",
}

// fakeg_am_as maps from filenames to fake gAMA chunks for our approximation to
// the sng command-line tool. Package png doesn't keep that metadata when
// png.Decode returns an image.Image.
let fakeg_am_as = { "ftbbn0g01": "", "ftbbn0g02": "gAMA {0.45455}\n" }

// fake_ihdr_usings maps from filenames to fake IHDR "using" lines for our
// approximation to the sng command-line tool. The PNG model is that
// transparency (in the tRNS chunk) is separate to the color/grayscale/palette
// color model (in the IHDR chunk). The Go model is that the concrete
// image.Image type returned by png.Decode, such as image.RGBA (with all pixels
// having 100% alpha) or image.NRGBA, encapsulates whether or not the image has
// transparency. This map is a hack to work around the fact that the Go model
// can't otherwise discriminate PNG's "IHDR says color (with no alpha) but tRNS
// says alpha" and "IHDR says color with alpha".
let fake_ihdr_usings = {
    "ftbbn0g01": "    using grayscale;\n",
    "ftbbn0g02": "    using grayscale;\n",
    "ftbbn0g04": "    using grayscale;\n",
    "ftbbn2c16": "    using color;\n",
    "ftbgn2c16": "    using color;\n",
    "ftbrn2c08": "    using color;\n",
    "ftbwn0g16": "    using grayscale;\n",
}

// An approximation of the sng command-line tool.
function sng(w: io::WriteCloser, filename: string, png: image::Image) {
    defer w.close()
    let bounds = png.bounds()
    let cm = png.color_model()
    let mutable bitdepth: integer = 0
    when cm is {
        color::rgba_model | color::nrgba_model | color::alpha_model | color::gray_model => {
            bitdepth = 8
        }
        _ => {
            bitdepth = 16
        }
    }
    let (cpm, _) = try_as<color::Palette>(cm)
    let mutable paletted: &image::Paletted = nil
    if cpm != nil {
        when {
            cpm.length() <= 2 => {
                bitdepth = 1
            }
            cpm.length() <= 4 => {
                bitdepth = 2
            }
            cpm.length() <= 16 => {
                bitdepth = 4
            }
            _ => {
                bitdepth = 8
            }
        }
        paletted = assert_as<&image::Paletted>(png)
    }
    io::write_string(w, "#SNG: from " + filename + ".png\nIHDR {\n")
    fmt::fprintf(w, "    width: %d; height: %d; bitdepth: %d;\n", bounds.dx(), bounds.dy(), bitdepth)
    {
        let (s, ok) = fake_ihdr_usings[filename]
        if ok {
            io::write_string(w, s)
        } else {
            when {
                cm == color::rgba_model | cm == color::rgba64_model => {
                    io::write_string(w, "    using color;\n")
                }
                cm == color::nrgba_model | cm == color::nrgba64_model => {
                    io::write_string(w, "    using color alpha;\n")
                }
                cm == color::gray_model | cm == color::gray16_model => {
                    io::write_string(w, "    using grayscale;\n")
                }
                cpm != nil => {
                    io::write_string(w, "    using color palette;\n")
                }
                _ => {
                    io::write_string(w, "unknown PNG decoder color model\n")
                }
            }
        }
    }
    io::write_string(w, "}\n")
    {
        let (s, ok) = fakeg_am_as[filename]
        if ok {
            io::write_string(w, s)
        } else {
            io::write_string(w, "gAMA {1.0000}\n")
        }
    }
    let mutable use_transparent = false
    if cpm != nil {
        let mutable last_alpha = -1
        io::write_string(w, "PLTE {\n")
        for (i, c) in cpm {
            let mutable r: uint8 = 0
            let mutable g: uint8 = 0
            let mutable b: uint8 = 0
            let mutable a: uint8 = 0
            when c is {
                color::RGBA as c => {
                    (r, g, b, a) = (c.r, c.g, c.b, 0xff)
                }
                color::NRGBA as c => {
                    (r, g, b, a) = (c.r, c.g, c.b, c.a)
                }
                _ => {
                    panic("unknown palette color type")
                }
            }
            if a != 0xff {
                last_alpha = i
            }
            fmt::fprintf(w, "    (%3d,%3d,%3d)     # rgb = (0x%02x,0x%02x,0x%02x)\n", r, g, b, r, g, b)
        }
        io::write_string(w, "}\n")
        {
            let (s, ok) = fakeb_kg_ds[filename]
            if ok {
                io::write_string(w, s)
            }
        }
        if last_alpha != -1 {
            io::write_string(w, "tRNS {\n")
            {
                let mutable i = 0
                while i <= last_alpha {
                    let (_, _, _, mutable a) = cpm[i].rgba()
                    a >>= 8
                    fmt::fprintf(w, " %d", a)
                    i += 1
                }
            }
            io::write_string(w, "}\n")
        }
    } else if strings::has_prefix(filename, "ft") {
        {
            let (s, ok) = fakeb_kg_ds[filename]
            if ok {
                io::write_string(w, s)
            }
        }
        when png.at(0, 0) is {
            color::NRGBA as c => {
                if c.a == 0 {
                    use_transparent = true
                    io::write_string(w, "tRNS {\n")
                    when filename is {
                        "ftbbn0g01" | "ftbbn0g02" | "ftbbn0g04" => {
                            fmt::fprintf(w, "    gray: %d;\n", c.r)
                        }
                        _ => {
                            fmt::fprintf(w, "    red: %d; green: %d; blue: %d;\n", c.r, c.g, c.b)
                        }
                    }
                    io::write_string(w, "}\n")
                }
            }
            color::NRGBA64 as c => {
                if c.a == 0 {
                    use_transparent = true
                    io::write_string(w, "tRNS {\n")
                    when filename is {
                        "ftbwn0g16" => {
                            fmt::fprintf(w, "    gray: %d;\n", c.r)
                        }
                        _ => {
                            fmt::fprintf(w, "    red: %d; green: %d; blue: %d;\n", c.r, c.g, c.b)
                        }
                    }
                    io::write_string(w, "}\n")
                }
            }
        }
    }
    io::write_string(w, "IMAGE {\n    pixels hex\n")
    {
        let mutable y = bounds.min.y
        while y < bounds.max.y {
            when {
                cm == color::gray_model => {
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            let gray = assert_as<color::Gray>(png.at(x, y))
                            fmt::fprintf(w, "%02x", gray.y)
                            x += 1
                        }
                    }
                }
                cm == color::gray16_model => {
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            let gray16 = assert_as<color::Gray16>(png.at(x, y))
                            fmt::fprintf(w, "%04x ", gray16.y)
                            x += 1
                        }
                    }
                }
                cm == color::rgba_model => {
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            let rgba = assert_as<color::RGBA>(png.at(x, y))
                            fmt::fprintf(w, "%02x%02x%02x ", rgba.r, rgba.g, rgba.b)
                            x += 1
                        }
                    }
                }
                cm == color::rgba64_model => {
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            let rgba64 = assert_as<color::RGBA64>(png.at(x, y))
                            fmt::fprintf(w, "%04x%04x%04x ", rgba64.r, rgba64.g, rgba64.b)
                            x += 1
                        }
                    }
                }
                cm == color::nrgba_model => {
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            let nrgba = assert_as<color::NRGBA>(png.at(x, y))
                            when filename is {
                                "ftbbn0g01" | "ftbbn0g02" | "ftbbn0g04" => {
                                    fmt::fprintf(w, "%02x", nrgba.r)
                                }
                                _ => {
                                    if use_transparent {
                                        fmt::fprintf(w, "%02x%02x%02x ", nrgba.r, nrgba.g, nrgba.b)
                                    } else {
                                        fmt::fprintf(w, "%02x%02x%02x%02x ", nrgba.r, nrgba.g, nrgba.b, nrgba.a)
                                    }
                                }
                            }
                            x += 1
                        }
                    }
                }
                cm == color::nrgba64_model => {
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            let nrgba64 = assert_as<color::NRGBA64>(png.at(x, y))
                            when filename is {
                                "ftbwn0g16" => {
                                    fmt::fprintf(w, "%04x ", nrgba64.r)
                                }
                                _ => {
                                    if use_transparent {
                                        fmt::fprintf(w, "%04x%04x%04x ", nrgba64.r, nrgba64.g, nrgba64.b)
                                    } else {
                                        fmt::fprintf(w, "%04x%04x%04x%04x ", nrgba64.r, nrgba64.g, nrgba64.b, nrgba64.a)
                                    }
                                }
                            }
                            x += 1
                        }
                    }
                }
                cpm != nil => {
                    let mutable b: integer = 0
                    let mutable c: integer = 0
                    {
                        let mutable x = bounds.min.x
                        while x < bounds.max.x {
                            b = (b << (bitdepth as uint)) | (paletted.color_index_at(x, y) as integer)
                            c += 1
                            if c == 8 / bitdepth {
                                fmt::fprintf(w, "%02x", b)
                                b = 0
                                c = 0
                            }
                            x += 1
                        }
                    }
                    if c != 0 {
                        while c != 8 / bitdepth {
                            b = b << (bitdepth as uint)
                            c += 1
                        }
                        fmt::fprintf(w, "%02x", b)
                    }
                }
            }
            io::write_string(w, "\n")
            y += 1
        }
    }
    io::write_string(w, "}\n")
}

export function test_reader(mutable t: &testing::T) {
    let mutable names = filenames
    if testing::short() {
        names = filenames_short
    }
    for fn in names {
        let (img, mutable err) = read_png("testdata/pngsuite/" + fn + ".png")
        if err != nil {
            t.common.error(fn, err)
            continue
        }
        if fn == "basn4a16" {
            let c = assert_as<color::NRGBA64>(img.at(2, 1))
            if c.r != 0x11a7 or c.g != 0x11a7 or c.b != 0x11a7 or c.a != 0x1085 {
                t.common.error(fn, fmt::errorf("wrong pixel value at (2, 1): %x", c))
            }
            continue
        }
        let (mutable piper, pipew) = io::pipe()
        let mutable pb = bufio::new_scanner(piper)
        concurrently { sng(pipew, fn, img) }
        defer piper.close()
        let mutable sf: &os::File = nil
        (sf, err) = os::open("testdata/pngsuite/" + fn + ".sng")
        if err != nil {
            t.common.error(fn, err)
            continue
        }
        defer sf.close()
        let mutable sb = bufio::new_scanner(sf)
        loop {
            let pdone = not pb.scan()
            let sdone = not sb.scan()
            if pdone and sdone {
                break
            }
            if pdone or sdone {
                t.common.errorf("%s: Different sizes", fn)
                break
            }
            let ps = pb.text()
            let mutable ss = sb.text()
            if strings::contains(ss, "# rgb = (") and not strings::has_suffix(ss, ")") {
                {
                    let i = strings::last_index(ss, ") ")
                    if i >= 0 {
                        ss = ss[..<i + 1]
                    }
                }
            }
            if ps != ss {
                t.common.errorf("%s: Mismatch\n%s\nversus\n%s\n", fn, ps, ss)
                break
            }
        }
        if pb.err() != nil {
            t.common.error(fn, pb.err())
        }
        if sb.err() != nil {
            t.common.error(fn, sb.err())
        }
    }
}

let reader_errors: [struct { file: string, err: string }] = [struct { file: string, err: string } { file: "invalid-zlib.png", err: "zlib: invalid checksum" }, struct { file: string, err: string } { file: "invalid-crc32.png", err: "invalid checksum" }, struct { file: string, err: string } { file: "invalid-noend.png", err: "unexpected EOF" }, struct { file: string, err: string } { file: "invalid-trunc.png", err: "unexpected EOF" }]

export function test_reader_error(mutable t: &testing::T) {
    for tt in reader_errors {
        let (img, err) = read_png("testdata/" + tt.file)
        if err == nil {
            t.common.errorf("decoding %s: missing error", tt.file)
            continue
        }
        if not strings::contains(err.error(), tt.err) {
            t.common.errorf("decoding %s: %s, want %s", tt.file, err, tt.err)
        }
        if img != nil {
            t.common.errorf("decoding %s: have image + error", tt.file)
        }
    }
}

export function test_paletted_decode_config(mutable t: &testing::T) {
    for fn in filenames_paletted {
        let (mutable f, mutable err) = os::open("testdata/pngsuite/" + fn + ".png")
        if err != nil {
            t.common.errorf("%s: open failed: %v", fn, err)
            continue
        }
        defer f.close()
        let mutable cfg = image::Config {}
        (cfg, err) = decode_config(f)
        if err != nil {
            t.common.errorf("%s: %v", fn, err)
            continue
        }
        let (pal, ok) = try_as<color::Palette>(cfg.color_model)
        if not ok {
            t.common.errorf("%s: expected paletted color model", fn)
            continue
        }
        if pal == nil {
            t.common.errorf("%s: palette not initialized", fn)
            continue
        }
    }
}

export function test_interlaced(mutable t: &testing::T) {
    let (a, mutable err) = read_png("testdata/gray-gradient.png")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b: image::Image = nil
    (b, err) = read_png("testdata/gray-gradient.interlaced.png")
    if err != nil {
        t.common.fatal(err)
    }
    if not reflect::deep_equal(a, b) {
        t.common.fatalf("decodings differ:\nnon-interlaced:\n%#v\ninterlaced:\n%#v", a, b)
    }
}

export function test_incomplete_idat_on_row_boundary(mutable t: &testing::T) {
    const IHDR = "\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x02\x08\x00\x00\x00\x00\xbc\xea\xe9\xfb"
    const IDAT = "\x00\x00\x00\x0eIDAT\x78\x9c\x62\x62\x00\x04\x00\x00\xff\xff\x00\x06\x00\x03\xfa\xd0\x59\xae"
    const IEND = "\x00\x00\x00\x00IEND\xae\x42\x60\x82"
    let (_, err) = decode(strings::new_reader(PNG_HEADER + IHDR + IDAT + IEND))
    if err == nil {
        t.common.fatal("got nil error, want non-nil")
    }
}

export function test_trailing_idat_chunks(mutable t: &testing::T) {
    const IHDR = "\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x00\x00\x00\x00\x3a\x7e\x9b\x55"
    const IDAT_WHITE = "\x00\x00\x00\x0eIDAT\x78\x9c\x62\xfa\x0f\x08\x00\x00\xff\xff\x01\x05\x01\x02\x5a\xdd\x39\xcd"
    const IDAT_ZERO = "\x00\x00\x00\x00IDAT\x35\xaf\x06\x1e"
    const IEND = "\x00\x00\x00\x00IEND\xae\x42\x60\x82"
    let (_, mutable err) = decode(strings::new_reader(PNG_HEADER + IHDR + IDAT_WHITE + IDAT_ZERO + IEND))
    if err != nil {
        t.common.fatalf("decoding valid image: %v", err)
    }
    // Non-zero-length trailing IDAT chunks should be ignored (recoverable error).
    // The following chunk contains a single pixel with color.Gray{0}.
    const IDAT_BLACK = "\x00\x00\x00\x0eIDAT\x78\x9c\x62\x62\x00\x04\x00\x00\xff\xff\x00\x06\x00\x03\xfa\xd0\x59\xae"
    let mutable img: image::Image = nil
    (img, err) = decode(strings::new_reader(PNG_HEADER + IHDR + IDAT_WHITE + IDAT_BLACK + IEND))
    if err != nil {
        t.common.fatalf("trailing IDAT not ignored: %v", err)
    }
    if img.at(0, 0) == color::Gray { y: 0 } {
        t.common.fatal("decoded image from trailing IDAT chunk")
    }
}

export function test_multiplet_rns_chunks(mutable t: &testing::T) {
    const IHDR = "\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x03\x00\x00\x00\x28\xcb\x34\xbb"
    const PLTE = "\x00\x00\x00\x03PLTE\xff\x00\x00\x19\xe2\x09\x37"
    const TRNS = "\x00\x00\x00\x01tRNS\x7f\x80\x5c\xb4\xcb"
    const IDAT = "\x00\x00\x00\x0eIDAT\x78\x9c\x62\x62\x00\x04\x00\x00\xff\xff\x00\x06\x00\x03\xfa\xd0\x59\xae"
    const IEND = "\x00\x00\x00\x00IEND\xae\x42\x60\x82"
    {
        let mutable i = 0
        while i < 4 {
            let mutable b: [byte] = nil
            b = b.extend(PNG_HEADER)
            b = b.extend(IHDR)
            b = b.extend(PLTE)
            {
                let mutable j = 0
                while j < i {
                    b = b.extend(TRNS)
                    j += 1
                }
            }
            b = b.extend(IDAT)
            b = b.extend(IEND)
            let mutable want: color::Color = nil
            let (m, err) = decode(bytes::new_reader(b))
            when i is {
                0 => {
                    if err != nil {
                        t.common.errorf("%d tRNS chunks: %v", i, err)
                        i += 1
                        continue
                    }
                    want = color::RGBA { r: 0xff, g: 0x00, b: 0x00, a: 0xff }
                }
                1 => {
                    if err != nil {
                        t.common.errorf("%d tRNS chunks: %v", i, err)
                        i += 1
                        continue
                    }
                    want = color::NRGBA { r: 0xff, g: 0x00, b: 0x00, a: 0x7f }
                }
                _ => {
                    if err == nil {
                        t.common.errorf("%d tRNS chunks: got nil error, want non-nil", i)
                    }
                    i += 1
                    continue
                }
            }
            {
                let got = m.at(0, 0)
                if got != want {
                    t.common.errorf("%d tRNS chunks: got %T %v, want %T %v", i, got, got, want, want)
                }
            }
            i += 1
        }
    }
}

export function test_unknown_chunk_length_underflow(mutable t: &testing::T) {
    let data: [byte] = [
        0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        0xff, 0x06, 0xf4, 0x7c, 0x55, 0x04, 0x1a, 0xd3, 0x11, 0x9a, 0x73, 0x00, 0x00, 0xf8, 0x1e,
        0xf3, 0x2e, 0x00, 0x00, 0x01, 0x00, 0xff, 0xff, 0xff, 0xff, 0x07, 0xf4, 0x7c, 0x55, 0x04,
        0x1a, 0xd3
    ]
    let (_, err) = decode(bytes::new_reader(data))
    if err == nil {
        t.common.errorf("Didn't fail reading an unknown chunk with length 0xffffffff")
    }
}

export function test_paletted8_out_of_range_pixel(mutable t: &testing::T) {
    let (img, err) = read_png("testdata/invalid-palette.png")
    if err != nil {
        t.common.errorf("decoding invalid-palette.png: unexpected error %v", err)
        return
    }
    let want = color::RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0xff }
    {
        let got = img.at(15, 15)
        if got != want {
            t.common.errorf("got %F %v, expected %T %v", got, got, want, want)
        }
    }
}

export function test_gray8_transparent(mutable t: &testing::T) {
    let (m, err) = decode(bytes::new_reader([
        0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44,
        0x52, 0x00, 0x00, 0x00, 0x0f, 0x00, 0x00, 0x00, 0x0b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x85,
        0x2c, 0x88, 0x80, 0x00, 0x00, 0x00, 0x02, 0x74, 0x52, 0x4e, 0x53, 0x00, 0xff, 0x5b, 0x91,
        0x22, 0xb5, 0x00, 0x00, 0x00, 0x02, 0x62, 0x4b, 0x47, 0x44, 0x00, 0xff, 0x87, 0x8f, 0xcc,
        0xbf, 0x00, 0x00, 0x00, 0x09, 0x70, 0x48, 0x59, 0x73, 0x00, 0x00, 0x0a, 0xf0, 0x00, 0x00,
        0x0a, 0xf0, 0x01, 0x42, 0xac, 0x34, 0x98, 0x00, 0x00, 0x00, 0x07, 0x74, 0x49, 0x4d, 0x45,
        0x07, 0xd5, 0x04, 0x02, 0x12, 0x11, 0x11, 0xf7, 0x65, 0x3d, 0x8b, 0x00, 0x00, 0x00, 0x4f,
        0x49, 0x44, 0x41, 0x54, 0x08, 0xd7, 0x63, 0xf8, 0xff, 0xff, 0xff, 0xb9, 0xbd, 0x70, 0xf0,
        0x8c, 0x01, 0xc8, 0xaf, 0x6e, 0x99, 0x02, 0x05, 0xd9, 0x7b, 0xc1, 0xfc, 0x6b, 0xff, 0xa1,
        0xa0, 0x87, 0x30, 0xff, 0xd9, 0xde, 0xbd, 0xd5, 0x4b, 0xf7, 0xee, 0xfd, 0x0e, 0xe3, 0xef,
        0xcd, 0x06, 0x19, 0x14, 0xf5, 0x1e, 0xce, 0xef, 0x01, 0x31, 0x92, 0xd7, 0x82, 0x41, 0x31,
        0x9c, 0x3f, 0x07, 0x02, 0xee, 0xa1, 0xaa, 0xff, 0xff, 0x9f, 0xe1, 0xd9, 0x56, 0x30, 0xf8,
        0x0e, 0xe5, 0x03, 0x00, 0xa9, 0x42, 0x84, 0x3d, 0xdf, 0x8f, 0xa6, 0x8f, 0x00, 0x00, 0x00,
        0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82
    ]))
    if err != nil {
        t.common.fatalf("Decode: %v", err)
    }
    const HEX = "0123456789abcdef"
    let mutable got: [byte] = nil
    let bounds = m.bounds()
    {
        let mutable y = bounds.min.y
        while y < bounds.max.y {
            {
                let mutable x = bounds.min.x
                while x < bounds.max.x {
                    {
                        let (r, _, _, a) = m.at(x, y).rgba()
                        if a != 0 {
                            got = got.appending_all([HEX[0x0f & (r >> 12)], HEX[0x0f & (r >> 8)], ' '])
                        } else {
                            got = got.appending_all(['.', '.', ' '])
                        }
                    }
                    x += 1
                }
            }
            got = got.appending('\n')
            y += 1
        }
    }
    const WANT = "" + ".. .. .. ce bd bd bd bd bd bd bd bd bd bd e6 \n" + ".. .. .. 7b 84 94 94 94 94 94 94 94 94 6b bd \n" + ".. .. .. 7b d6 .. .. .. .. .. .. .. .. 8c bd \n" + ".. .. .. 7b d6 .. .. .. .. .. .. .. .. 8c bd \n" + ".. .. .. 7b d6 .. .. .. .. .. .. .. .. 8c bd \n" + "e6 bd bd 7b a5 bd bd f7 .. .. .. .. .. 8c bd \n" + "bd 6b 94 94 94 94 5a ef .. .. .. .. .. 8c bd \n" + "bd 8c .. .. .. .. 63 ad ad ad ad ad ad 73 bd \n" + "bd 8c .. .. .. .. 63 9c 9c 9c 9c 9c 9c 9c de \n" + "bd 6b 94 94 94 94 5a ef .. .. .. .. .. .. .. \n" + "e6 b5 b5 b5 b5 b5 b5 f7 .. .. .. .. .. .. .. \n"
    if got as string != WANT {
        t.common.errorf("got:\n%swant:\n%s", got, WANT)
    }
}

export function test_dimension_overflow(mutable t: &testing::T) {
    let max_int32_as_int = ((1 << 31) - 1) as integer
    let have32_bit_ints = 0 > 1 + max_int32_as_int
    let test_cases: [struct { src: [byte], unsupported_config: boolean, width: integer, height: integer }] = [struct { src: [byte], unsupported_config: boolean, width: integer, height: integer } {
        src: [
            0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44,
            0x52, 0x7f, 0xff, 0xff, 0xfe, 0x7f, 0xff, 0xff, 0xfe, 0x08, 0x06, 0x00, 0x00, 0x00, 0x30,
            0x57, 0xb3, 0xfd, 0x00, 0x00, 0x00, 0x15, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x62, 0x62,
            0x20, 0x12, 0x8c, 0x2a, 0xa4, 0xb3, 0x42, 0x40, 0x00, 0x00, 0x00, 0xff, 0xff, 0x13, 0x38,
            0x00, 0x15, 0x2d, 0xef, 0x5f, 0x0f, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
            0x42, 0x60, 0x82
        ],
        unsupported_config: true,
        width: 0x7ffffffe,
        height: 0x7ffffffe,
    }, struct { src: [byte], unsupported_config: boolean, width: integer, height: integer } {
        src: [
            0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44,
            0x52, 0x00, 0x00, 0xb5, 0x04, 0x00, 0x00, 0xb5, 0x04, 0x08, 0x06, 0x00, 0x00, 0x00, 0xf5,
            0x60, 0x2c, 0xb8, 0x00, 0x00, 0x00, 0x15, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x62, 0x62,
            0x20, 0x12, 0x8c, 0x2a, 0xa4, 0xb3, 0x42, 0x40, 0x00, 0x00, 0x00, 0xff, 0xff, 0x13, 0x38,
            0x00, 0x15, 0x2d, 0xef, 0x5f, 0x0f, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
            0x42, 0x60, 0x82
        ],
        unsupported_config: have32_bit_ints,
        width: 0x0000b504,
        height: 0x0000b504,
    }, struct { src: [byte], unsupported_config: boolean, width: integer, height: integer } {
        src: [
            0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44,
            0x52, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x30,
            0x6e, 0xc5, 0x21, 0x00, 0x00, 0x00, 0x15, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x62, 0x62,
            0x20, 0x12, 0x8c, 0x2a, 0xa4, 0xb3, 0x42, 0x40, 0x00, 0x00, 0x00, 0xff, 0xff, 0x13, 0x38,
            0x00, 0x15, 0x2d, 0xef, 0x5f, 0x0f, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
            0x42, 0x60, 0x82
        ],
        unsupported_config: false,
        width: 0x04000000,
        height: 0x00000001,
    }, struct { src: [byte], unsupported_config: boolean, width: integer, height: integer } {
        src: [
            0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44,
            0x52, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0xaa,
            0xd4, 0x7c, 0xda, 0x00, 0x00, 0x00, 0x15, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x62, 0x66,
            0x20, 0x12, 0x30, 0x8d, 0x2a, 0xa4, 0xaf, 0x42, 0x40, 0x00, 0x00, 0x00, 0xff, 0xff, 0x14,
            0xd2, 0x00, 0x16, 0x00, 0x00, 0x00
        ],
        unsupported_config: false,
        width: 0x08000000,
        height: 0x00000001,
    }]
    for (i, tc) in test_cases {
        let (cfg, err) = decode_config(bytes::new_reader(tc.src))
        if tc.unsupported_config {
            if err == nil {
                t.common.errorf("i=%d: DecodeConfig: got nil error, want non-nil", i)
            } else {
                {
                    let (_, ok) = try_as<UnsupportedError>(err)
                    if not ok {
                        t.common.fatalf("Decode: got %v (of type %T), want non-nil error (of type png.UnsupportedError)", err, err)
                    }
                }
            }
            continue
        } else if err != nil {
            t.common.errorf("i=%d: DecodeConfig: %v", i, err)
            continue
        } else if cfg.width != tc.width {
            t.common.errorf("i=%d: width: got %d, want %d", i, cfg.width, tc.width)
            continue
        } else if cfg.height != tc.height {
            t.common.errorf("i=%d: height: got %d, want %d", i, cfg.height, tc.height)
            continue
        }
        {
            let n_pixels = (cfg.width as int64) * (cfg.height as int64)
            if n_pixels > 0x7f000000 {
                continue
            } else if testing::short() {
                continue
            }
        }
        {
            let (_, err) = decode(bytes::new_reader(tc.src))
            if err == nil {
                t.common.errorf("i=%d: Decode: got nil error, want non-nil", i)
            }
        }
    }
    if testing::short() {
        t.common.skip("skipping tests which allocate large pixel buffers")
    }
}

export function test_decode_paletted_with_transparency(mutable t: &testing::T) {
    let src: [byte] = [
        0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44,
        0x52, 0x00, 0x00, 0x00, 0x20, 0x00, 0x00, 0x00, 0x20, 0x04, 0x03, 0x00, 0x00, 0x00, 0x81,
        0x54, 0x67, 0xc7, 0x00, 0x00, 0x00, 0x30, 0x50, 0x4c, 0x54, 0x45, 0x00, 0x00, 0x00, 0x00,
        0xff, 0xff, 0x0e, 0x00, 0x23, 0x27, 0x7b, 0xb1, 0x2d, 0x0a, 0x49, 0x3f, 0x19, 0x78, 0x5f,
        0xcd, 0xe4, 0x69, 0x69, 0xe4, 0x71, 0x59, 0x53, 0x80, 0x11, 0x14, 0x8b, 0x00, 0xa9, 0x8d,
        0x95, 0xcb, 0x99, 0x2f, 0x6b, 0xd7, 0x29, 0x91, 0xd7, 0x7b, 0xba, 0xff, 0xe3, 0xd7, 0x13,
        0xc6, 0xd3, 0x58, 0x00, 0x00, 0x00, 0x01, 0x74, 0x52, 0x4e, 0x53, 0x00, 0x40, 0xe6, 0xd8,
        0x66, 0x00, 0x00, 0x00, 0xfd, 0x49, 0x44, 0x41, 0x54, 0x28, 0xcf, 0x63, 0x60, 0x00, 0x83,
        0x55, 0x0c, 0x68, 0x60, 0x9d, 0x02, 0x9a, 0x80, 0xde, 0x23, 0x74, 0x15, 0xef, 0x50, 0x94,
        0x70, 0x2d, 0xd2, 0x7b, 0x87, 0xa2, 0x84, 0xeb, 0xee, 0xbb, 0x77, 0x6f, 0x51, 0x94, 0xe8,
        0xbd, 0x7d, 0xf7, 0xee, 0x12, 0xb2, 0x80, 0xd2, 0x3d, 0x54, 0x01, 0x26, 0x10, 0x1f, 0x59,
        0x40, 0x0f, 0xc8, 0xd7, 0x7e, 0x84, 0x70, 0x1c, 0xd7, 0xba, 0xb7, 0x4a, 0xda, 0xda, 0x77,
        0x11, 0xf6, 0xac, 0x5a, 0xa5, 0xf4, 0xf9, 0xbf, 0xfd, 0x3d, 0x24, 0x6b, 0x98, 0x94, 0xf4,
        0xff, 0x7f, 0x52, 0x42, 0x16, 0x30, 0x0e, 0xd9, 0xed, 0x6a, 0x8c, 0xec, 0x10, 0x65, 0x53,
        0x97, 0x60, 0x23, 0x64, 0x1d, 0x8a, 0x2e, 0xc6, 0x2e, 0x42, 0x08, 0x3d, 0x4c, 0xca, 0x81,
        0xc1, 0x82, 0xa6, 0xa2, 0x46, 0x08, 0x3d, 0x4a, 0xa1, 0x82, 0xc6, 0x82, 0xa1, 0x4a, 0x08,
        0x3d, 0xfa, 0xa6, 0x81, 0xa1, 0xa2, 0xc1, 0x9f, 0x10, 0x66, 0xd4, 0x2b, 0x87, 0x0a, 0x86,
        0x1a, 0x7d, 0x57, 0x80, 0x9b, 0x99, 0xaf, 0x62, 0x1a, 0x1a, 0xec, 0xf0, 0x0d, 0x66, 0x2a,
        0x7b, 0x5a, 0xba, 0xd2, 0x64, 0x63, 0x4b, 0xa6, 0xb2, 0xb4, 0x02, 0xa8, 0x12, 0xb5, 0x24,
        0xa5, 0x99, 0x2e, 0x33, 0x95, 0xd4, 0x92, 0x10, 0xee, 0xd0, 0x59, 0xb9, 0x6a, 0xd6, 0x21,
        0x24, 0xb7, 0x33, 0x9d, 0x01, 0x01, 0x64, 0xbf, 0xac, 0x59, 0xb2, 0xca, 0xeb, 0x14, 0x92,
        0x80, 0xd6, 0x9a, 0x53, 0x4a, 0x6b, 0x4e, 0x2d, 0x42, 0x52, 0xa1, 0x73, 0x28, 0x54, 0xe7,
        0x90, 0x6a, 0x00, 0x92, 0x92, 0x45, 0xa1, 0x40, 0x84, 0x2c, 0xe0, 0xc4, 0xa0, 0xb2, 0x28,
        0x14, 0xc1, 0x67, 0xe9, 0x50, 0x60, 0x60, 0xea, 0x70, 0x40, 0x12, 0x00, 0x79, 0x54, 0x09,
        0x22, 0x00, 0x00, 0x30, 0xf3, 0x52, 0x87, 0xc6, 0xe4, 0xbd, 0x70, 0x00, 0x00, 0x00, 0x00,
        0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82
    ]
    let (cfg, mutable err) = decode_config(bytes::new_reader(src))
    if err != nil {
        t.common.fatalf("DecodeConfig: %v", err)
    } else {
        {
            let (_, _, _, alpha) = assert_as<color::Palette>(cfg.color_model)[0].rgba()
            if alpha != 0 {
                t.common.errorf("DecodeConfig: got %d, want 0", alpha)
            }
        }
    }
    let mutable img: image::Image = nil
    (img, err) = decode(bytes::new_reader(src))
    if err != nil {
        t.common.fatalf("Decode: %v", err)
    } else {
        {
            let (_, _, _, alpha) = assert_as<color::Palette>(img.color_model())[0].rgba()
            if alpha != 0 {
                t.common.errorf("Decode: got %d, want 0", alpha)
            }
        }
    }
}

function benchmark_decode(mutable b: &testing::B, filename: string, bytes_per_pixel: integer) {
    let (data, mutable err) = os::read_file(filename)
    if err != nil {
        b.common.fatal(err)
    }
    let mutable cfg = image::Config {}
    (cfg, err) = decode_config(bytes::new_reader(data))
    if err != nil {
        b.common.fatal(err)
    }
    b.set_bytes((cfg.width * cfg.height * bytes_per_pixel) as int64)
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

export function benchmark_decode_gray(b: &testing::B) {
    benchmark_decode(b, "testdata/benchGray.png", 1)
}

export function benchmark_decode_nrgba_gradient(b: &testing::B) {
    benchmark_decode(b, "testdata/benchNRGBA-gradient.png", 4)
}

export function benchmark_decode_nrgba_opaque(b: &testing::B) {
    benchmark_decode(b, "testdata/benchNRGBA-opaque.png", 4)
}

export function benchmark_decode_paletted(b: &testing::B) {
    benchmark_decode(b, "testdata/benchPaletted.png", 1)
}

export function benchmark_decode_rgb(b: &testing::B) {
    benchmark_decode(b, "testdata/benchRGB.png", 4)
}

export function benchmark_decode_interlacing(b: &testing::B) {
    benchmark_decode(b, "testdata/benchRGB-interlace.png", 4)
}
