// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package png implements a PNG image decoder and encoder.
//
// The PNG specification is at https://www.w3.org/TR/PNG/.

// Translated from go1.27.5 src/image/png/reader.go
module png

import compress.zlib
import encoding.binary
import fmt
import hash
import hash.crc32
import image
import image.color
import io

const CT_GRAYSCALE = 0

const CT_TRUE_COLOR = 2

const CT_PALETTED = 3

const CT_GRAYSCALE_ALPHA = 4

const CT_TRUE_COLOR_ALPHA = 6

const CB_INVALID = 0

const CB_G1 = 1

const CB_G2 = 2

const CB_G4 = 3

const CB_G8 = 4

const CB_GA8 = 5

const CB_TC8 = 6

const CB_P1 = 7

const CB_P2 = 8

const CB_P4 = 9

const CB_P8 = 10

const CB_TCA8 = 11

const CB_G16 = 12

const CB_GA16 = 13

const CB_TC16 = 14

const CB_TCA16 = 15

function cb_paletted(cb: integer) -> boolean {
    return CB_P1 <= cb and cb <= CB_P8
}

function cb_true_color(cb: integer) -> boolean {
    return cb == CB_TC8 or cb == CB_TC16
}

const FT_NONE = 0

const FT_SUB = 1

const FT_UP = 2

const FT_AVERAGE = 3

const FT_PAETH = 4

const N_FILTER = 5

const IT_NONE = 0

const IT_ADAM7 = 1

// InterlaceScan defines the placement and size of a pass for Adam7 interlacing.
struct InterlaceScan {
    x_factor: integer,
    y_factor: integer,
    x_offset: integer,
    y_offset: integer,
}

// interlacing defines Adam7 interlacing, with 7 passes of reduced images.
// See https://www.w3.org/TR/PNG/#8Interlace
let interlacing: [InterlaceScan] = [
    InterlaceScan { x_factor: 8, y_factor: 8, x_offset: 0, y_offset: 0 },
    InterlaceScan { x_factor: 8, y_factor: 8, x_offset: 4, y_offset: 0 },
    InterlaceScan { x_factor: 4, y_factor: 8, x_offset: 0, y_offset: 4 },
    InterlaceScan { x_factor: 4, y_factor: 4, x_offset: 2, y_offset: 0 },
    InterlaceScan { x_factor: 2, y_factor: 4, x_offset: 0, y_offset: 2 },
    InterlaceScan { x_factor: 2, y_factor: 2, x_offset: 1, y_offset: 0 },
    InterlaceScan { x_factor: 1, y_factor: 2, x_offset: 0, y_offset: 1 }
]

const DS_START = 0

const DS_SEEN_IHDR = 1

const DS_SEEN_PLTE = 2

const DS_SEENT_RNS = 3

const DS_SEEN_IDAT = 4

const DS_SEEN_IEND = 5

const PNG_HEADER = "\x89PNG\r\n\x1a\n"

struct Decoder {
    r: io::Reader,
    img: image::Image,
    crc: hash::Hash32,
    width: integer,
    height: integer,
    depth: integer,
    palette: color::Palette,
    cb: integer,
    stage: integer,
    idat_length: uint32,
    tmp: [byte; 3 * 256],
    interlace: integer,
    use_transparent: boolean,
    transparent: [byte; 6],
}

// A FormatError reports that the input is not a valid PNG.
export type FormatError = string

export function (e: FormatError).error() -> string {
    return "png: invalid format: " + (e as string)
}

let chunk_order_error = "chunk out of order" as FormatError

// An UnsupportedError reports that the input uses a valid but unimplemented PNG feature.
export type UnsupportedError = string

export function (e: UnsupportedError).error() -> string {
    return "png: unsupported feature: " + (e as string)
}

function (mutable d: &Decoder).parse_ihdr(length: uint32) -> Error {
    if length != 13 {
        return "bad IHDR length" as FormatError
    }
    {
        let (_, err) = io::read_full(d.r, d.tmp[..<13])
        if err != nil {
            return err
        }
    }
    d.crc.write(d.tmp[..<13])
    if d.tmp[10] != 0 {
        return "compression method" as UnsupportedError
    }
    if d.tmp[11] != 0 {
        return "filter method" as UnsupportedError
    }
    if d.tmp[12] != IT_NONE and d.tmp[12] != IT_ADAM7 {
        return "invalid interlace method" as FormatError
    }
    d.interlace = d.tmp[12] as integer
    let w = binary::big_endian.uint32(d.tmp[0..<4]) as int32
    let h = binary::big_endian.uint32(d.tmp[4..<8]) as int32
    if w <= 0 or h <= 0 {
        return "non-positive dimension" as FormatError
    }
    let n_pixels64 = (w as int64) * (h as int64)
    let n_pixels = n_pixels64 as integer
    if n_pixels64 != n_pixels as int64 {
        return "dimension overflow" as UnsupportedError
    }
    if n_pixels != n_pixels * 8 / 8 {
        return "dimension overflow" as UnsupportedError
    }
    d.cb = CB_INVALID
    d.depth = d.tmp[8] as integer
    when d.depth is {
        1 => {
            when d.tmp[9] is {
                CT_GRAYSCALE => {
                    d.cb = CB_G1
                }
                CT_PALETTED => {
                    d.cb = CB_P1
                }
            }
        }
        2 => {
            when d.tmp[9] is {
                CT_GRAYSCALE => {
                    d.cb = CB_G2
                }
                CT_PALETTED => {
                    d.cb = CB_P2
                }
            }
        }
        4 => {
            when d.tmp[9] is {
                CT_GRAYSCALE => {
                    d.cb = CB_G4
                }
                CT_PALETTED => {
                    d.cb = CB_P4
                }
            }
        }
        8 => {
            when d.tmp[9] is {
                CT_GRAYSCALE => {
                    d.cb = CB_G8
                }
                CT_TRUE_COLOR => {
                    d.cb = CB_TC8
                }
                CT_PALETTED => {
                    d.cb = CB_P8
                }
                CT_GRAYSCALE_ALPHA => {
                    d.cb = CB_GA8
                }
                CT_TRUE_COLOR_ALPHA => {
                    d.cb = CB_TCA8
                }
            }
        }
        16 => {
            when d.tmp[9] is {
                CT_GRAYSCALE => {
                    d.cb = CB_G16
                }
                CT_TRUE_COLOR => {
                    d.cb = CB_TC16
                }
                CT_GRAYSCALE_ALPHA => {
                    d.cb = CB_GA16
                }
                CT_TRUE_COLOR_ALPHA => {
                    d.cb = CB_TCA16
                }
            }
        }
    }
    if d.cb == CB_INVALID {
        return fmt::sprintf("bit depth %d, color type %d", d.tmp[8], d.tmp[9]) as UnsupportedError
    }
    (d.width, d.height) = (w as integer, h as integer)
    return d.verify_checksum()
}

function (mutable d: &Decoder).parse_plte(length: uint32) -> Error {
    let np = (length / 3) as integer
    if length % 3 != 0 or np <= 0 or np > 256 or np > 1 << (d.depth as uint) {
        return "bad PLTE length" as FormatError
    }
    let (n, err) = io::read_full(d.r, d.tmp[..<3 * np])
    if err != nil {
        return err
    }
    d.crc.write(d.tmp[..<n])
    when d.cb is {
        CB_P1 | CB_P2 | CB_P4 | CB_P8 => {
            d.palette = color::Palette::with_length(256)
            {
                let mutable i = 0
                while i < np {
                    d.palette[i] = color::RGBA { r: d.tmp[3 * i + 0], g: d.tmp[3 * i + 1], b: d.tmp[3 * i + 2], a: 0xff }
                    i += 1
                }
            }
            {
                let mutable i = np
                while i < 256 {
                    d.palette[i] = color::RGBA { r: 0x00, g: 0x00, b: 0x00, a: 0xff }
                    i += 1
                }
            }
            d.palette = d.palette[..<np]
        }
        CB_TC8 | CB_TCA8 | CB_TC16 | CB_TCA16 => {
        }
        _ => {
            return "PLTE, color type mismatch" as FormatError
        }
    }
    return d.verify_checksum()
}

function (mutable d: &Decoder).parset_rns(length: uint32) -> Error {
    when d.cb is {
        CB_G1 | CB_G2 | CB_G4 | CB_G8 | CB_G16 => {
            if length != 2 {
                return "bad tRNS length" as FormatError
            }
            let (n, err) = io::read_full(d.r, d.tmp[..<length])
            if err != nil {
                return err
            }
            d.crc.write(d.tmp[..<n])
            d.transparent[..].copy_from(d.tmp[..<length])
            when d.cb is {
                CB_G1 => {
                    d.transparent[1] *= 0xff
                }
                CB_G2 => {
                    d.transparent[1] *= 0x55
                }
                CB_G4 => {
                    d.transparent[1] *= 0x11
                }
            }
            d.use_transparent = true
        }
        CB_TC8 | CB_TC16 => {
            if length != 6 {
                return "bad tRNS length" as FormatError
            }
            let (n, err) = io::read_full(d.r, d.tmp[..<length])
            if err != nil {
                return err
            }
            d.crc.write(d.tmp[..<n])
            d.transparent[..].copy_from(d.tmp[..<length])
            d.use_transparent = true
        }
        CB_P1 | CB_P2 | CB_P4 | CB_P8 => {
            if length > 256 {
                return "bad tRNS length" as FormatError
            }
            let (n, err) = io::read_full(d.r, d.tmp[..<length])
            if err != nil {
                return err
            }
            d.crc.write(d.tmp[..<n])
            if d.palette.length() < n {
                d.palette = d.palette[..<n]
            }
            {
                let mutable i = 0
                while i < n {
                    let rgba = assert_as<color::RGBA>(d.palette[i])
                    d.palette[i] = color::NRGBA { r: rgba.r, g: rgba.g, b: rgba.b, a: d.tmp[i] }
                    i += 1
                }
            }
        }
        _ => {
            return "tRNS, color type mismatch" as FormatError
        }
    }
    return d.verify_checksum()
}

// Decoder.read presents one or more IDAT chunks as one continuous stream (minus the
// intermediate chunk headers and footers). If the PNG data looked like:
// ... len0 IDAT xxx crc0 len1 IDAT yy crc1 len2 IEND crc2
// then this reader presents xxxyy. For well-formed PNG data, the decoder state
// immediately before the first Read call is that d.r is positioned between the
// first IDAT and xxx, and the decoder state immediately after the last Read
// call is that d.r is positioned between yy and crc1.
export function (mutable d: &Decoder).read(p: [byte]) -> (integer, Error) {
    if p.length() == 0 {
        return (0, nil)
    }
    while d.idat_length == 0 {
        {
            let err = d.verify_checksum()
            if err != nil {
                return (0, err)
            }
        }
        {
            let (_, err) = io::read_full(d.r, d.tmp[..<8])
            if err != nil {
                return (0, err)
            }
        }
        d.idat_length = binary::big_endian.uint32(d.tmp[..<4])
        if d.tmp[4..<8] as string != "IDAT" {
            return (0, "not enough pixel data" as FormatError)
        }
        d.crc.reset()
        d.crc.write(d.tmp[4..<8])
    }
    if d.idat_length as integer < 0 {
        return (0, "IDAT chunk length overflow" as UnsupportedError)
    }
    let (n, err) = d.r.read(p[..<min(p.length(), d.idat_length as integer)])
    d.crc.write(p[..<n])
    d.idat_length -= n as uint32
    return (n, err)
}

// Decoder.decode decodes the IDAT data into an image.
function (mutable d: &Decoder).decode() -> (image::Image, Error) {
    let (r, mutable err) = zlib::new_reader(d)
    if err != nil {
        return (nil, err)
    }
    defer r.close()
    let mutable img: image::Image = nil
    if d.interlace == IT_NONE {
        (img, err) = d.read_image_pass(r, 0, false)
        if err != nil {
            return (nil, err)
        }
    } else if d.interlace == IT_ADAM7 {
        (img, err) = d.read_image_pass(nil, 0, true)
        if err != nil {
            return (nil, err)
        }
        {
            let mutable pass = 0
            while pass < 7 {
                let (image_pass, err) = d.read_image_pass(r, pass, false)
                if err != nil {
                    return (nil, err)
                }
                if image_pass != nil {
                    d.merge_pass_into(img, image_pass, pass)
                }
                pass += 1
            }
        }
    }
    let mutable n = 0
    {
        let mutable i = 0
        while n == 0 and err == nil {
            if i == 100 {
                return (nil, io::err_no_progress)
            }
            (n, err) = r.read(d.tmp[..<1])
            i += 1
        }
    }
    if err != nil and err != io::eof {
        return (nil, err.error() as FormatError)
    }
    if n != 0 or d.idat_length != 0 {
        return (nil, "too much pixel data" as FormatError)
    }
    return (img, nil)
}

// Decoder.read_image_pass reads a single image pass, sized according to the pass number.
function (d: &Decoder).read_image_pass(r: io::Reader, pass: integer, allocate_only: boolean) -> (image::Image, Error) {
    let mutable bits_per_pixel = 0
    let mutable pix_offset = 0
    let mutable gray: &image::Gray = nil
    let mutable rgba: &image::RGBA = nil
    let mutable paletted: &image::Paletted = nil
    let mutable nrgba: &image::NRGBA = nil
    let mutable gray16: &image::Gray16 = nil
    let mutable rgba64: &image::RGBA64 = nil
    let mutable nrgba64: &image::NRGBA64 = nil
    let mutable img: image::Image = nil
    let mutable width = d.width
    let mutable height = d.height
    if d.interlace == IT_ADAM7 and not allocate_only {
        let p = interlacing[pass]
        width = (width - p.x_offset + p.x_factor - 1) / p.x_factor
        height = (height - p.y_offset + p.y_factor - 1) / p.y_factor
        if width == 0 or height == 0 {
            return (nil, nil)
        }
    }
    when d.cb is {
        CB_G1 | CB_G2 | CB_G4 | CB_G8 => {
            bits_per_pixel = d.depth
            if d.use_transparent {
                nrgba = image::new_nrgba(image::rect(0, 0, width, height))
                img = nrgba
            } else {
                gray = image::new_gray(image::rect(0, 0, width, height))
                img = gray
            }
        }
        CB_GA8 => {
            bits_per_pixel = 16
            nrgba = image::new_nrgba(image::rect(0, 0, width, height))
            img = nrgba
        }
        CB_TC8 => {
            bits_per_pixel = 24
            if d.use_transparent {
                nrgba = image::new_nrgba(image::rect(0, 0, width, height))
                img = nrgba
            } else {
                rgba = image::new_rgba(image::rect(0, 0, width, height))
                img = rgba
            }
        }
        CB_P1 | CB_P2 | CB_P4 | CB_P8 => {
            bits_per_pixel = d.depth
            paletted = image::new_paletted(image::rect(0, 0, width, height), d.palette)
            img = paletted
        }
        CB_TCA8 => {
            bits_per_pixel = 32
            nrgba = image::new_nrgba(image::rect(0, 0, width, height))
            img = nrgba
        }
        CB_G16 => {
            bits_per_pixel = 16
            if d.use_transparent {
                nrgba64 = image::new_nrgba64(image::rect(0, 0, width, height))
                img = nrgba64
            } else {
                gray16 = image::new_gray16(image::rect(0, 0, width, height))
                img = gray16
            }
        }
        CB_GA16 => {
            bits_per_pixel = 32
            nrgba64 = image::new_nrgba64(image::rect(0, 0, width, height))
            img = nrgba64
        }
        CB_TC16 => {
            bits_per_pixel = 48
            if d.use_transparent {
                nrgba64 = image::new_nrgba64(image::rect(0, 0, width, height))
                img = nrgba64
            } else {
                rgba64 = image::new_rgba64(image::rect(0, 0, width, height))
                img = rgba64
            }
        }
        CB_TCA16 => {
            bits_per_pixel = 64
            nrgba64 = image::new_nrgba64(image::rect(0, 0, width, height))
            img = nrgba64
        }
    }
    if allocate_only {
        return (img, nil)
    }
    let bytes_per_pixel = (bits_per_pixel + 7) / 8
    let row_size = 1 + ((bits_per_pixel as int64) * (width as int64) + 7) / 8
    if row_size != row_size as integer as int64 {
        return (nil, "dimension overflow" as UnsupportedError)
    }
    let mutable cr = ([uint8])::with_length(row_size)
    let mutable pr = ([uint8])::with_length(row_size)
    {
        let mutable y = 0
        while y < height {
            let (_, err) = io::read_full(r, cr)
            if err != nil {
                if err == io::eof or err == io::err_unexpected_eof {
                    return (nil, "not enough pixel data" as FormatError)
                }
                return (nil, err)
            }
            let mutable cdat = cr[1..]
            let pdat = pr[1..]
            when cr[0] is {
                FT_NONE => {
                }
                FT_SUB => {
                    {
                        let mutable i = bytes_per_pixel
                        while i < cdat.length() {
                            cdat[i] += cdat[i - bytes_per_pixel]
                            i += 1
                        }
                    }
                }
                FT_UP => {
                    for (i, p) in pdat {
                        cdat[i] += p
                    }
                }
                FT_AVERAGE => {
                    {
                        let mutable i = 0
                        while i < bytes_per_pixel {
                            cdat[i] += pdat[i] / 2
                            i += 1
                        }
                    }
                    {
                        let mutable i = bytes_per_pixel
                        while i < cdat.length() {
                            cdat[i] += (((cdat[i - bytes_per_pixel] as integer) + (pdat[i] as integer)) / 2) as uint8
                            i += 1
                        }
                    }
                }
                FT_PAETH => {
                    filter_paeth(cdat, pdat, bytes_per_pixel)
                }
                _ => {
                    return (nil, "bad filter type" as FormatError)
                }
            }
            when d.cb is {
                CB_G1 => {
                    if d.use_transparent {
                        let ty = d.transparent[1]
                        {
                            let mutable x = 0
                            while x < width {
                                let mutable b = cdat[x / 8]
                                {
                                    let mutable x2 = 0
                                    while x2 < 8 and x + x2 < width {
                                        let ycol = (b >> 7) * 0xff
                                        let mutable acol = 0xff as uint8
                                        if ycol == ty {
                                            acol = 0x00
                                        }
                                        nrgba.set_nrgba(x + x2, y, color::NRGBA { r: ycol, g: ycol, b: ycol, a: acol })
                                        b <<= 1
                                        x2 += 1
                                    }
                                }
                                x += 8
                            }
                        }
                    } else {
                        {
                            let mutable x = 0
                            while x < width {
                                let mutable b = cdat[x / 8]
                                {
                                    let mutable x2 = 0
                                    while x2 < 8 and x + x2 < width {
                                        gray.set_gray(x + x2, y, color::Gray { y: (b >> 7) * 0xff })
                                        b <<= 1
                                        x2 += 1
                                    }
                                }
                                x += 8
                            }
                        }
                    }
                }
                CB_G2 => {
                    if d.use_transparent {
                        let ty = d.transparent[1]
                        {
                            let mutable x = 0
                            while x < width {
                                let mutable b = cdat[x / 4]
                                {
                                    let mutable x2 = 0
                                    while x2 < 4 and x + x2 < width {
                                        let ycol = (b >> 6) * 0x55
                                        let mutable acol = 0xff as uint8
                                        if ycol == ty {
                                            acol = 0x00
                                        }
                                        nrgba.set_nrgba(x + x2, y, color::NRGBA { r: ycol, g: ycol, b: ycol, a: acol })
                                        b <<= 2
                                        x2 += 1
                                    }
                                }
                                x += 4
                            }
                        }
                    } else {
                        {
                            let mutable x = 0
                            while x < width {
                                let mutable b = cdat[x / 4]
                                {
                                    let mutable x2 = 0
                                    while x2 < 4 and x + x2 < width {
                                        gray.set_gray(x + x2, y, color::Gray { y: (b >> 6) * 0x55 })
                                        b <<= 2
                                        x2 += 1
                                    }
                                }
                                x += 4
                            }
                        }
                    }
                }
                CB_G4 => {
                    if d.use_transparent {
                        let ty = d.transparent[1]
                        {
                            let mutable x = 0
                            while x < width {
                                let mutable b = cdat[x / 2]
                                {
                                    let mutable x2 = 0
                                    while x2 < 2 and x + x2 < width {
                                        let ycol = (b >> 4) * 0x11
                                        let mutable acol = 0xff as uint8
                                        if ycol == ty {
                                            acol = 0x00
                                        }
                                        nrgba.set_nrgba(x + x2, y, color::NRGBA { r: ycol, g: ycol, b: ycol, a: acol })
                                        b <<= 4
                                        x2 += 1
                                    }
                                }
                                x += 2
                            }
                        }
                    } else {
                        {
                            let mutable x = 0
                            while x < width {
                                let mutable b = cdat[x / 2]
                                {
                                    let mutable x2 = 0
                                    while x2 < 2 and x + x2 < width {
                                        gray.set_gray(x + x2, y, color::Gray { y: (b >> 4) * 0x11 })
                                        b <<= 4
                                        x2 += 1
                                    }
                                }
                                x += 2
                            }
                        }
                    }
                }
                CB_G8 => {
                    if d.use_transparent {
                        let ty = d.transparent[1]
                        {
                            let mutable x = 0
                            while x < width {
                                let ycol = cdat[x]
                                let mutable acol = 0xff as uint8
                                if ycol == ty {
                                    acol = 0x00
                                }
                                nrgba.set_nrgba(x, y, color::NRGBA { r: ycol, g: ycol, b: ycol, a: acol })
                                x += 1
                            }
                        }
                    } else {
                        gray.pix[pix_offset..].copy_from(cdat)
                        pix_offset += gray.stride
                    }
                }
                CB_GA8 => {
                    {
                        let mutable x = 0
                        while x < width {
                            let ycol = cdat[2 * x + 0]
                            nrgba.set_nrgba(x, y, color::NRGBA { r: ycol, g: ycol, b: ycol, a: cdat[2 * x + 1] })
                            x += 1
                        }
                    }
                }
                CB_TC8 => {
                    if d.use_transparent {
                        let mutable pix = nrgba.pix
                        let mutable i = pix_offset
                        let mutable j = 0
                        let tr = d.transparent[1]
                        let tg = d.transparent[3]
                        let tb = d.transparent[5]
                        {
                            let mutable x = 0
                            while x < width {
                                let r = cdat[j + 0]
                                let g = cdat[j + 1]
                                let b = cdat[j + 2]
                                let mutable a = 0xff as uint8
                                if r == tr and g == tg and b == tb {
                                    a = 0x00
                                }
                                pix[i + 0] = r
                                pix[i + 1] = g
                                pix[i + 2] = b
                                pix[i + 3] = a
                                i += 4
                                j += 3
                                x += 1
                            }
                        }
                        pix_offset += nrgba.stride
                    } else {
                        let mutable pix = rgba.pix
                        let mutable i = pix_offset
                        let mutable j = 0
                        {
                            let mutable x = 0
                            while x < width {
                                pix[i + 0] = cdat[j + 0]
                                pix[i + 1] = cdat[j + 1]
                                pix[i + 2] = cdat[j + 2]
                                pix[i + 3] = 0xff
                                i += 4
                                j += 3
                                x += 1
                            }
                        }
                        pix_offset += rgba.stride
                    }
                }
                CB_P1 => {
                    {
                        let mutable x = 0
                        while x < width {
                            let mutable b = cdat[x / 8]
                            {
                                let mutable x2 = 0
                                while x2 < 8 and x + x2 < width {
                                    let idx = b >> 7
                                    if paletted.palette.length() <= idx as integer {
                                        paletted.palette = paletted.palette[..<(idx as integer) + 1]
                                    }
                                    paletted.set_color_index(x + x2, y, idx)
                                    b <<= 1
                                    x2 += 1
                                }
                            }
                            x += 8
                        }
                    }
                }
                CB_P2 => {
                    {
                        let mutable x = 0
                        while x < width {
                            let mutable b = cdat[x / 4]
                            {
                                let mutable x2 = 0
                                while x2 < 4 and x + x2 < width {
                                    let idx = b >> 6
                                    if paletted.palette.length() <= idx as integer {
                                        paletted.palette = paletted.palette[..<(idx as integer) + 1]
                                    }
                                    paletted.set_color_index(x + x2, y, idx)
                                    b <<= 2
                                    x2 += 1
                                }
                            }
                            x += 4
                        }
                    }
                }
                CB_P4 => {
                    {
                        let mutable x = 0
                        while x < width {
                            let mutable b = cdat[x / 2]
                            {
                                let mutable x2 = 0
                                while x2 < 2 and x + x2 < width {
                                    let idx = b >> 4
                                    if paletted.palette.length() <= idx as integer {
                                        paletted.palette = paletted.palette[..<(idx as integer) + 1]
                                    }
                                    paletted.set_color_index(x + x2, y, idx)
                                    b <<= 4
                                    x2 += 1
                                }
                            }
                            x += 2
                        }
                    }
                }
                CB_P8 => {
                    if paletted.palette.length() != 256 {
                        {
                            let mutable x = 0
                            while x < width {
                                if paletted.palette.length() <= cdat[x] as integer {
                                    paletted.palette = paletted.palette[..<(cdat[x] as integer) + 1]
                                }
                                x += 1
                            }
                        }
                    }
                    paletted.pix[pix_offset..].copy_from(cdat)
                    pix_offset += paletted.stride
                }
                CB_TCA8 => {
                    nrgba.pix[pix_offset..].copy_from(cdat)
                    pix_offset += nrgba.stride
                }
                CB_G16 => {
                    if d.use_transparent {
                        let ty = ((d.transparent[0] as uint16) << 8) | (d.transparent[1] as uint16)
                        {
                            let mutable x = 0
                            while x < width {
                                let ycol = ((cdat[2 * x + 0] as uint16) << 8) | (cdat[2 * x + 1] as uint16)
                                let mutable acol = 0xffff as uint16
                                if ycol == ty {
                                    acol = 0x0000
                                }
                                nrgba64.set_nrgba64(x, y, color::NRGBA64 { r: ycol, g: ycol, b: ycol, a: acol })
                                x += 1
                            }
                        }
                    } else {
                        {
                            let mutable x = 0
                            while x < width {
                                let ycol = ((cdat[2 * x + 0] as uint16) << 8) | (cdat[2 * x + 1] as uint16)
                                gray16.set_gray16(x, y, color::Gray16 { y: ycol })
                                x += 1
                            }
                        }
                    }
                }
                CB_GA16 => {
                    {
                        let mutable x = 0
                        while x < width {
                            let ycol = ((cdat[4 * x + 0] as uint16) << 8) | (cdat[4 * x + 1] as uint16)
                            let acol = ((cdat[4 * x + 2] as uint16) << 8) | (cdat[4 * x + 3] as uint16)
                            nrgba64.set_nrgba64(x, y, color::NRGBA64 { r: ycol, g: ycol, b: ycol, a: acol })
                            x += 1
                        }
                    }
                }
                CB_TC16 => {
                    if d.use_transparent {
                        let tr = ((d.transparent[0] as uint16) << 8) | (d.transparent[1] as uint16)
                        let tg = ((d.transparent[2] as uint16) << 8) | (d.transparent[3] as uint16)
                        let tb = ((d.transparent[4] as uint16) << 8) | (d.transparent[5] as uint16)
                        {
                            let mutable x = 0
                            while x < width {
                                let rcol = ((cdat[6 * x + 0] as uint16) << 8) | (cdat[6 * x + 1] as uint16)
                                let gcol = ((cdat[6 * x + 2] as uint16) << 8) | (cdat[6 * x + 3] as uint16)
                                let bcol = ((cdat[6 * x + 4] as uint16) << 8) | (cdat[6 * x + 5] as uint16)
                                let mutable acol = 0xffff as uint16
                                if rcol == tr and gcol == tg and bcol == tb {
                                    acol = 0x0000
                                }
                                nrgba64.set_nrgba64(x, y, color::NRGBA64 { r: rcol, g: gcol, b: bcol, a: acol })
                                x += 1
                            }
                        }
                    } else {
                        {
                            let mutable x = 0
                            while x < width {
                                let rcol = ((cdat[6 * x + 0] as uint16) << 8) | (cdat[6 * x + 1] as uint16)
                                let gcol = ((cdat[6 * x + 2] as uint16) << 8) | (cdat[6 * x + 3] as uint16)
                                let bcol = ((cdat[6 * x + 4] as uint16) << 8) | (cdat[6 * x + 5] as uint16)
                                rgba64.set_rgba64(x, y, color::RGBA64 { r: rcol, g: gcol, b: bcol, a: 0xffff })
                                x += 1
                            }
                        }
                    }
                }
                CB_TCA16 => {
                    {
                        let mutable x = 0
                        while x < width {
                            let rcol = ((cdat[8 * x + 0] as uint16) << 8) | (cdat[8 * x + 1] as uint16)
                            let gcol = ((cdat[8 * x + 2] as uint16) << 8) | (cdat[8 * x + 3] as uint16)
                            let bcol = ((cdat[8 * x + 4] as uint16) << 8) | (cdat[8 * x + 5] as uint16)
                            let acol = ((cdat[8 * x + 6] as uint16) << 8) | (cdat[8 * x + 7] as uint16)
                            nrgba64.set_nrgba64(x, y, color::NRGBA64 { r: rcol, g: gcol, b: bcol, a: acol })
                            x += 1
                        }
                    }
                }
            }
            (pr, cr) = (cr, pr)
            y += 1
        }
    }
    return (img, nil)
}

// Decoder.merge_pass_into merges a single pass into a full sized image.
function (d: &Decoder).merge_pass_into(dst: image::Image, src: image::Image, pass: integer) {
    let p = interlacing[pass]
    let mutable src_pix: [uint8] = nil
    let mutable dst_pix: [uint8] = nil
    let mutable stride: integer = 0
    let mutable rect = image::Rectangle {}
    let mutable bytes_per_pixel: integer = 0
    when dst is {
        &image::Alpha as target => {
            src_pix = (assert_as<&image::Alpha>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 1
        }
        &image::Alpha16 as target => {
            src_pix = (assert_as<&image::Alpha16>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 2
        }
        &image::Gray as target => {
            src_pix = (assert_as<&image::Gray>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 1
        }
        &image::Gray16 as target => {
            src_pix = (assert_as<&image::Gray16>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 2
        }
        &image::NRGBA as target => {
            src_pix = (assert_as<&image::NRGBA>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 4
        }
        &image::NRGBA64 as target => {
            src_pix = (assert_as<&image::NRGBA64>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 8
        }
        &image::Paletted as target => {
            let source = assert_as<&image::Paletted>(src)
            src_pix = source.pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 1
            if target.palette.length() < source.palette.length() {
                target.palette = source.palette
            }
        }
        &image::RGBA as target => {
            src_pix = (assert_as<&image::RGBA>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 4
        }
        &image::RGBA64 as target => {
            src_pix = (assert_as<&image::RGBA64>(src)).pix
            (dst_pix, stride, rect) = (target.pix, target.stride, target.rect)
            bytes_per_pixel = 8
        }
    }
    let mutable s = 0
    let bounds = src.bounds()
    {
        let mutable y = bounds.min.y
        while y < bounds.max.y {
            let d_base = (y * p.y_factor + p.y_offset - rect.min.y) * stride + (p.x_offset - rect.min.x) * bytes_per_pixel
            {
                let mutable x = bounds.min.x
                while x < bounds.max.x {
                    let d = d_base + x * p.x_factor * bytes_per_pixel
                    dst_pix[d..].copy_from(src_pix[s..<s + bytes_per_pixel])
                    s += bytes_per_pixel
                    x += 1
                }
            }
            y += 1
        }
    }
}

function (mutable d: &Decoder).parse_idat(length: uint32) -> Error {
    let mutable err: Error = nil
    d.idat_length = length
    (d.img, err) = d.decode()
    if err != nil {
        return err
    }
    return d.verify_checksum()
}

function (mutable d: &Decoder).parse_iend(length: uint32) -> Error {
    if length != 0 {
        return "bad IEND length" as FormatError
    }
    return d.verify_checksum()
}

function (mutable d: &Decoder).parse_chunk(config_only: boolean) -> Error {
    {
        let (_, err) = io::read_full(d.r, d.tmp[..<8])
        if err != nil {
            return err
        }
    }
    let mutable length = binary::big_endian.uint32(d.tmp[..<4])
    d.crc.reset()
    d.crc.write(d.tmp[4..<8])
    when d.tmp[4..<8] as string is {
        "IHDR" => {
            if d.stage != DS_START {
                return chunk_order_error
            }
            d.stage = DS_SEEN_IHDR
            return d.parse_ihdr(length)
        }
        "PLTE" => {
            if d.stage != DS_SEEN_IHDR {
                return chunk_order_error
            }
            d.stage = DS_SEEN_PLTE
            return d.parse_plte(length)
        }
        "tRNS" => {
            if cb_paletted(d.cb) {
                if d.stage != DS_SEEN_PLTE {
                    return chunk_order_error
                }
            } else if cb_true_color(d.cb) {
                if d.stage != DS_SEEN_IHDR and d.stage != DS_SEEN_PLTE {
                    return chunk_order_error
                }
            } else if d.stage != DS_SEEN_IHDR {
                return chunk_order_error
            }
            d.stage = DS_SEENT_RNS
            return d.parset_rns(length)
        }
        "IDAT" => {
            if d.stage < DS_SEEN_IHDR or d.stage > DS_SEEN_IDAT or (d.stage == DS_SEEN_IHDR and cb_paletted(d.cb)) {
                return chunk_order_error
            } else if d.stage == DS_SEEN_IDAT {
                break
            }
            d.stage = DS_SEEN_IDAT
            if config_only {
                return nil
            }
            return d.parse_idat(length)
        }
        "IEND" => {
            if d.stage != DS_SEEN_IDAT {
                return chunk_order_error
            }
            d.stage = DS_SEEN_IEND
            return d.parse_iend(length)
        }
    }
    if length > 0x7fffffff {
        return fmt::sprintf("Bad chunk length: %d", length) as FormatError
    }
    let ignored: [byte; 4096] = ([byte; 4096])::zero()
    while length > 0 {
        let (n, err) = io::read_full(d.r, ignored[..<min(ignored.length(), length as integer)])
        if err != nil {
            return err
        }
        d.crc.write(ignored[..<n])
        length -= n as uint32
    }
    return d.verify_checksum()
}

function (d: &Decoder).verify_checksum() -> Error {
    {
        let (_, err) = io::read_full(d.r, d.tmp[..<4])
        if err != nil {
            return err
        }
    }
    if binary::big_endian.uint32(d.tmp[..<4]) != d.crc.sum32() {
        return "invalid checksum" as FormatError
    }
    return nil
}

function (d: &Decoder).check_header() -> Error {
    let (_, err) = io::read_full(d.r, d.tmp[..<PNG_HEADER.length()])
    if err != nil {
        return err
    }
    if d.tmp[..<PNG_HEADER.length()] as string != PNG_HEADER {
        return "not a PNG file" as FormatError
    }
    return nil
}

// decode reads a PNG image from r and returns it as an `image::Image`.
// The type of Image returned depends on the PNG contents.
export function decode(r: io::Reader) -> (image::Image, Error) {
    let mutable d = &Decoder { r: r, crc: crc32::new_ieee() }
    {
        let mutable err = d.check_header()
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            return (nil, err)
        }
    }
    while d.stage != DS_SEEN_IEND {
        {
            let mutable err = d.parse_chunk(false)
            if err != nil {
                if err == io::eof {
                    err = io::err_unexpected_eof
                }
                return (nil, err)
            }
        }
    }
    return (d.img, nil)
}

// decode_config returns the color model and dimensions of a PNG image without
// decoding the entire image.
export function decode_config(r: io::Reader) -> (image::Config, Error) {
    let mutable d = &Decoder { r: r, crc: crc32::new_ieee() }
    {
        let mutable err = d.check_header()
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            return (image::Config {}, err)
        }
    }
    loop {
        {
            let mutable err = d.parse_chunk(true)
            if err != nil {
                if err == io::eof {
                    err = io::err_unexpected_eof
                }
                return (image::Config {}, err)
            }
        }
        if cb_paletted(d.cb) {
            if d.stage >= DS_SEENT_RNS {
                break
            }
        } else {
            if d.stage >= DS_SEEN_IHDR {
                break
            }
        }
    }
    let mutable cm: color::Model = nil
    when d.cb is {
        CB_G1 | CB_G2 | CB_G4 | CB_G8 => {
            cm = color::gray_model
        }
        CB_GA8 => {
            cm = color::nrgba_model
        }
        CB_TC8 => {
            cm = color::rgba_model
        }
        CB_P1 | CB_P2 | CB_P4 | CB_P8 => {
            cm = d.palette
        }
        CB_TCA8 => {
            cm = color::nrgba_model
        }
        CB_G16 => {
            cm = color::gray16_model
        }
        CB_GA16 => {
            cm = color::nrgba64_model
        }
        CB_TC16 => {
            cm = color::rgba64_model
        }
        CB_TCA16 => {
            cm = color::nrgba64_model
        }
    }
    return (image::Config { color_model: cm, width: d.width, height: d.height }, nil)
}

function init() {
    image::register_format("png", PNG_HEADER, decode, decode_config)
}
