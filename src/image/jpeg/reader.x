// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package jpeg implements a JPEG image decoder and encoder.
//
// JPEG is defined in ITU-T T.81: https://www.w3.org/Graphics/JPEG/itu-t81.pdf.

// Translated from go1.27.5 src/image/jpeg/reader.go
module jpeg

import image
import image.color
import image.internal.imageutil
import io

// A FormatError reports that the input is not a valid JPEG.
export type FormatError = string

export function (e: FormatError).error() -> string {
    return "invalid JPEG format: " + (e as string)
}

// An UnsupportedError reports that the input uses a valid but unimplemented JPEG feature.
export type UnsupportedError = string

export function (e: UnsupportedError).error() -> string {
    return "unsupported JPEG feature: " + (e as string)
}

let err_unsupported_subsampling_ratio = "luma/chroma subsampling ratio" as UnsupportedError

// Component specification, specified in section B.2.2.
struct Component {
    h: integer,
    v: integer,
    c: uint8,
    tq: uint8,
    expand_h: integer,
    expand_v: integer,
}

const DC_TABLE = 0

const AC_TABLE = 1

const MAX_TC = 1

const MAX_TH = 3

const MAX_TQ = 3

const MAX_COMPONENTS = 4

const SOF0_MARKER = 0xc0

const SOF1_MARKER = 0xc1

const SOF2_MARKER = 0xc2

const DHT_MARKER = 0xc4

const RST0_MARKER = 0xd0

const RST7_MARKER = 0xd7

const SOI_MARKER = 0xd8

const EOI_MARKER = 0xd9

const SOS_MARKER = 0xda

const DQT_MARKER = 0xdb

const DRI_MARKER = 0xdd

const COM_MARKER = 0xfe

// "APPlication specific" markers aren't part of the JPEG spec per se,
// but in practice, their use is described at
// https://www.sno.phy.queensu.ca/~phil/exiftool/TagNames/JPEG.html
const APP0_MARKER = 0xe0

const APP14_MARKER = 0xee

const APP15_MARKER = 0xef

const ADOBE_TRANSFORM_UNKNOWN = 0

const ADOBE_TRANSFORM_Y_CB_CR = 1

const ADOBE_TRANSFORM_Y_CB_CR_K = 2

// unzig maps from the zig-zag ordering to the natural ordering. For example,
// unzig[3] is the column and row of the fourth element in zig-zag order. The
// value is 16, which means first column (16%8 == 0) and third row (16/8 == 2).
let unzig = ([integer; BLOCK_SIZE]) { 0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63 }

// Deprecated: Reader is not used by the [image/jpeg] package and should
// not be used by others. It is kept for compatibility.
export interface Reader extends io::ByteReader, io::Reader {}

// Bits holds the unprocessed bits that have been taken from the byte-stream.
// The n least significant bits of a form the unread bits, to be read in MSB to
// LSB order.
struct Bits {
    a: uint32,
    m: uint32,
    n: int32,
}

struct Decoder {
    r: io::Reader,
    bits: Bits,
    bytes: struct { buf: [byte; 4096], i: integer, j: integer, n_unreadable: integer },
    width: integer,
    height: integer,
    img1: &image::Gray,
    img3: &image::YCbCr,
    black_pix: [byte],
    black_stride: integer,
    flex: boolean,
    max_h: integer,
    max_v: integer,
    ri: integer,
    n_comp: integer,
    baseline: boolean,
    progressive: boolean,
    jfif: boolean,
    adobe_transform_valid: boolean,
    adobe_transform: uint8,
    eob_run: uint16,
    comp: [Component; MAX_COMPONENTS],
    prog_coeffs: [[Block]; MAX_COMPONENTS],
    huff: [[Huffman; MAX_TH + 1]; MAX_TC + 1],
    quant: [Block; MAX_TQ + 1],
    tmp: [byte; 2 * BLOCK_SIZE],
}

// Decoder.fill fills up the d.bytes.buf buffer from the underlying io.Reader. It
// should only be called when there are no unread bytes in d.bytes.
function (mutable d: &Decoder).fill() -> Error {
    if d.bytes.i != d.bytes.j {
        panic("jpeg: fill called when unread bytes exist")
    }
    if d.bytes.j > 2 {
        d.bytes.buf[0] = d.bytes.buf[d.bytes.j - 2]
        d.bytes.buf[1] = d.bytes.buf[d.bytes.j - 1]
        (d.bytes.i, d.bytes.j) = (2, 2)
    }
    let (n, mutable err) = d.r.read(d.bytes.buf[d.bytes.j..])
    d.bytes.j += n
    if n > 0 {
        return nil
    }
    if err == io::eof {
        err = io::err_unexpected_eof
    }
    return err
}

// Decoder.unread_byte_stuffed_byte undoes the most recent readByteStuffedByte call,
// giving a byte of data back from d.bits to d.bytes. The Huffman look-up table
// requires at least 8 bits for look-up, which means that Huffman decoding can
// sometimes overshoot and read one or two too many bytes. Two-byte overshoot
// can happen when expecting to read a 0xff 0x00 byte-stuffed byte.
function (mutable d: &Decoder).unread_byte_stuffed_byte() {
    d.bytes.i -= d.bytes.n_unreadable
    d.bytes.n_unreadable = 0
    if d.bits.n >= 8 {
        d.bits.a >>= 8
        d.bits.n -= 8
        d.bits.m >>= 8
    }
}

// Decoder.read_byte returns the next byte, whether buffered or not buffered. It does
// not care about byte stuffing.
function (mutable d: &Decoder).read_byte() -> (byte, Error) {
    let mutable x: byte = 0
    let mutable err: Error = nil
    while d.bytes.i == d.bytes.j {
        {
            err = d.fill()
            if err != nil {
                return (0, err)
            }
        }
    }
    x = d.bytes.buf[d.bytes.i]
    d.bytes.i += 1
    d.bytes.n_unreadable = 0
    return (x, nil)
}

// err_missing_ff00 means that readByteStuffedByte encountered an 0xff byte (a
// marker byte) that wasn't the expected byte-stuffed sequence 0xff, 0x00.
let err_missing_ff00 = "missing 0xff00 sequence" as FormatError

// Decoder.read_byte_stuffed_byte is like readByte but is for byte-stuffed Huffman data.
function (mutable d: &Decoder).read_byte_stuffed_byte() -> (byte, Error) {
    let mutable x: byte = 0
    let mutable err: Error = nil
    if d.bytes.i + 2 <= d.bytes.j {
        x = d.bytes.buf[d.bytes.i]
        d.bytes.i += 1
        d.bytes.n_unreadable = 1
        if x != 0xff {
            return (x, err)
        }
        if d.bytes.buf[d.bytes.i] != 0x00 {
            return (0, err_missing_ff00)
        }
        d.bytes.i += 1
        d.bytes.n_unreadable = 2
        return (0xff, nil)
    }
    d.bytes.n_unreadable = 0
    (x, err) = d.read_byte()
    if err != nil {
        return (0, err)
    }
    d.bytes.n_unreadable = 1
    if x != 0xff {
        return (x, nil)
    }
    (x, err) = d.read_byte()
    if err != nil {
        return (0, err)
    }
    d.bytes.n_unreadable = 2
    if x != 0x00 {
        return (0, err_missing_ff00)
    }
    return (0xff, nil)
}

// Decoder.read_full reads exactly p.length() bytes into p. It does not care about byte
// stuffing.
function (mutable d: &Decoder).read_full(mutable p: [byte]) -> Error {
    if d.bytes.n_unreadable != 0 {
        if d.bits.n >= 8 {
            d.unread_byte_stuffed_byte()
        }
        d.bytes.n_unreadable = 0
    }
    loop {
        let n = p.copy_from(d.bytes.buf[d.bytes.i..<d.bytes.j])
        p = p[n..]
        d.bytes.i += n
        if p.length() == 0 {
            break
        }
        {
            let err = d.fill()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// Decoder.ignore ignores the next n bytes.
function (mutable d: &Decoder).ignore(mutable n: integer) -> Error {
    if d.bytes.n_unreadable != 0 {
        if d.bits.n >= 8 {
            d.unread_byte_stuffed_byte()
        }
        d.bytes.n_unreadable = 0
    }
    loop {
        let mutable m = d.bytes.j - d.bytes.i
        if m > n {
            m = n
        }
        d.bytes.i += m
        n -= m
        if n == 0 {
            break
        }
        {
            let err = d.fill()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// Specified in section B.2.2.
function (mutable d: &Decoder).process_sof(n: integer) -> Error {
    if d.n_comp != 0 {
        return "multiple SOF markers" as FormatError
    }
    when n is {
        6 + 3 * 1 => {
            d.n_comp = 1
        }
        6 + 3 * 3 => {
            d.n_comp = 3
        }
        6 + 3 * 4 => {
            d.n_comp = 4
        }
        _ => {
            return "number of components" as UnsupportedError
        }
    }
    {
        let err = d.read_full(d.tmp[..<n])
        if err != nil {
            return err
        }
    }
    if d.tmp[0] != 8 {
        return "precision" as UnsupportedError
    }
    d.height = ((d.tmp[1] as integer) << 8) + (d.tmp[2] as integer)
    d.width = ((d.tmp[3] as integer) << 8) + (d.tmp[4] as integer)
    if d.tmp[5] as integer != d.n_comp {
        return "SOF has wrong length" as FormatError
    }
    {
        let mutable i = 0
        while i < d.n_comp {
            d.comp[i].c = d.tmp[6 + 3 * i]
            {
                let mutable j = 0
                while j < i {
                    if d.comp[i].c == d.comp[j].c {
                        return "repeated component identifier" as FormatError
                    }
                    j += 1
                }
            }
            d.comp[i].tq = d.tmp[8 + 3 * i]
            if d.comp[i].tq > MAX_TQ {
                return "bad Tq value" as FormatError
            }
            let hv = d.tmp[7 + 3 * i]
            let mutable h = (hv >> 4) as integer
            let mutable v = (hv & 0x0f) as integer
            if h < 1 or 4 < h or v < 1 or 4 < v {
                return "luma/chroma subsampling ratio" as FormatError
            }
            if h == 3 or v == 3 {
                return err_unsupported_subsampling_ratio
            }
            when d.n_comp is {
                1 => {
                    (h, v) = (1, 1)
                }
                3 => {
                }
                4 => {
                    when i is {
                        0 => {
                            if hv != 0x11 and hv != 0x22 {
                                return err_unsupported_subsampling_ratio
                            }
                        }
                        1 | 2 => {
                            if hv != 0x11 {
                                return err_unsupported_subsampling_ratio
                            }
                        }
                        3 => {
                            if d.comp[0].h != h or d.comp[0].v != v {
                                return err_unsupported_subsampling_ratio
                            }
                        }
                    }
                }
            }
            (d.max_h, d.max_v) = (max(d.max_h, h), max(d.max_v, v))
            d.comp[i].h = h
            d.comp[i].v = v
            i += 1
        }
    }
    if d.n_comp == 3 {
        {
            let mutable i = 0
            while i < 3 {
                if d.max_h % d.comp[i].h != 0 or d.max_v % d.comp[i].v != 0 {
                    return err_unsupported_subsampling_ratio
                }
                i += 1
            }
        }
    }
    {
        let mutable i = 0
        while i < d.n_comp {
            d.comp[i].expand_h = d.max_h / d.comp[i].h
            d.comp[i].expand_v = d.max_v / d.comp[i].v
            i += 1
        }
    }
    return nil
}

// Specified in section B.2.4.1.
function (mutable d: &Decoder).process_dqt(mutable n: integer) -> Error {
    label 'loop:
    while n > 0 {
        n -= 1
        let (x, err) = d.read_byte()
        if err != nil {
            return err
        }
        let tq = x & 0x0f
        if tq > MAX_TQ {
            return "bad Tq value" as FormatError
        }
        when x >> 4 is {
            0 => {
                if n < BLOCK_SIZE {
                    break 'loop
                }
                n -= BLOCK_SIZE
                {
                    let err = d.read_full(d.tmp[..<BLOCK_SIZE])
                    if err != nil {
                        return err
                    }
                }
                for i in 0..<d.quant[tq].length() {
                    d.quant[tq][i] = d.tmp[i] as int32
                }
            }
            1 => {
                if n < 2 * BLOCK_SIZE {
                    break 'loop
                }
                n -= 2 * BLOCK_SIZE
                {
                    let err = d.read_full(d.tmp[..<2 * BLOCK_SIZE])
                    if err != nil {
                        return err
                    }
                }
                for i in 0..<d.quant[tq].length() {
                    d.quant[tq][i] = ((d.tmp[2 * i] as int32) << 8) | (d.tmp[2 * i + 1] as int32)
                }
            }
            _ => {
                return "bad Pq value" as FormatError
            }
        }
    }
    if n != 0 {
        return "DQT has wrong length" as FormatError
    }
    return nil
}

// Specified in section B.2.4.4.
function (mutable d: &Decoder).process_dri(n: integer) -> Error {
    if n != 2 {
        return "DRI has wrong length" as FormatError
    }
    {
        let err = d.read_full(d.tmp[..<2])
        if err != nil {
            return err
        }
    }
    d.ri = ((d.tmp[0] as integer) << 8) + (d.tmp[1] as integer)
    return nil
}

function (mutable d: &Decoder).process_app0_marker(mutable n: integer) -> Error {
    if n < 5 {
        return d.ignore(n)
    }
    {
        let err = d.read_full(d.tmp[..<5])
        if err != nil {
            return err
        }
    }
    n -= 5
    d.jfif = d.tmp[0] == 'J' and d.tmp[1] == 'F' and d.tmp[2] == 'I' and d.tmp[3] == 'F' and d.tmp[4] == '\x00'
    if n > 0 {
        return d.ignore(n)
    }
    return nil
}

function (mutable d: &Decoder).process_app14_marker(mutable n: integer) -> Error {
    if n < 12 {
        return d.ignore(n)
    }
    {
        let err = d.read_full(d.tmp[..<12])
        if err != nil {
            return err
        }
    }
    n -= 12
    if d.tmp[0] == 'A' and d.tmp[1] == 'd' and d.tmp[2] == 'o' and d.tmp[3] == 'b' and d.tmp[4] == 'e' {
        d.adobe_transform_valid = true
        d.adobe_transform = d.tmp[11]
    }
    if n > 0 {
        return d.ignore(n)
    }
    return nil
}

// Decoder.decode reads a JPEG image from r and returns it as an image.Image.
function (mutable d: &Decoder).decode(r: io::Reader, config_only: boolean) -> (image::Image, Error) {
    d.r = r
    {
        let err = d.read_full(d.tmp[..<2])
        if err != nil {
            return (nil, err)
        }
    }
    if d.tmp[0] != 0xff or d.tmp[1] != SOI_MARKER {
        return (nil, "missing SOI marker" as FormatError)
    }
    loop {
        let mutable err = d.read_full(d.tmp[..<2])
        if err != nil {
            return (nil, err)
        }
        while d.tmp[0] != 0xff {
            d.tmp[0] = d.tmp[1]
            (d.tmp[1], err) = d.read_byte()
            if err != nil {
                return (nil, err)
            }
        }
        let mutable marker = d.tmp[1]
        if marker == 0 {
            continue
        }
        while marker == 0xff {
            (marker, err) = d.read_byte()
            if err != nil {
                return (nil, err)
            }
        }
        if marker == EOI_MARKER {
            break
        }
        if RST0_MARKER <= marker and marker <= RST7_MARKER {
            continue
        }
        {
            err = d.read_full(d.tmp[..<2])
            if err != nil {
                return (nil, err)
            }
        }
        let n = ((d.tmp[0] as integer) << 8) + (d.tmp[1] as integer) - 2
        if n < 0 {
            return (nil, "short segment length" as FormatError)
        }
        when marker is {
            SOF0_MARKER | SOF1_MARKER | SOF2_MARKER => {
                d.baseline = marker == SOF0_MARKER
                d.progressive = marker == SOF2_MARKER
                err = d.process_sof(n)
                if config_only and d.jfif {
                    return (nil, err)
                }
            }
            DHT_MARKER => {
                if config_only {
                    err = d.ignore(n)
                } else {
                    err = d.process_dht(n)
                }
            }
            DQT_MARKER => {
                if config_only {
                    err = d.ignore(n)
                } else {
                    err = d.process_dqt(n)
                }
            }
            SOS_MARKER => {
                if config_only {
                    return (nil, nil)
                }
                err = d.process_sos(n)
            }
            DRI_MARKER => {
                if config_only {
                    err = d.ignore(n)
                } else {
                    err = d.process_dri(n)
                }
            }
            APP0_MARKER => {
                err = d.process_app0_marker(n)
            }
            APP14_MARKER => {
                err = d.process_app14_marker(n)
            }
            _ => {
                if (APP0_MARKER <= marker and marker <= APP15_MARKER) or marker == COM_MARKER {
                    err = d.ignore(n)
                } else if marker < 0xc0 {
                    err = "unknown marker" as FormatError
                } else {
                    err = "unknown marker" as UnsupportedError
                }
            }
        }
        if err != nil {
            return (nil, err)
        }
    }
    if d.progressive {
        {
            let err = d.reconstruct_progressive_image()
            if err != nil {
                return (nil, err)
            }
        }
    }
    if d.img1 != nil {
        return (d.img1, nil)
    }
    if d.img3 != nil {
        if d.black_pix != nil {
            return d.apply_black()
        } else if d.is_rgb() {
            return d.convert_to_rgb()
        }
        return (d.img3, nil)
    }
    return (nil, "missing SOS marker" as FormatError)
}

// Decoder.apply_black combines d.img3 and d.blackPix into a CMYK image. The formula
// used depends on whether the JPEG image is stored as CMYK or YCbCrK,
// indicated by the APP14 (Adobe) metadata.
// Adobe CMYK JPEG images are inverted, where 255 means no ink instead of full
// ink, so we apply "v = 255 - v" at various points. Note that a double
// inversion is a no-op, so inversions might be implicit in the code below.
function (mutable d: &Decoder).apply_black() -> (image::Image, Error) {
    if not d.adobe_transform_valid {
        return (nil, "unknown color model: 4-component JPEG doesn't have Adobe APP14 metadata" as UnsupportedError)
    }
    if d.adobe_transform != ADOBE_TRANSFORM_UNKNOWN {
        let bounds = d.img3.bounds()
        let mutable img = image::new_rgba(bounds)
        imageutil::draw_y_cb_cr(img, bounds, d.img3, bounds.min)
        {
            let mutable i_base = 0
            let mutable y = bounds.min.y
            while y < bounds.max.y {
                {
                    let mutable i = i_base + 3
                    let mutable x = bounds.min.x
                    while x < bounds.max.x {
                        img.pix[i] = 255 - d.black_pix[(y - bounds.min.y) * d.black_stride + x - bounds.min.x]
                        (i, x) = (i + 4, x + 1)
                    }
                }
                (i_base, y) = (i_base + img.stride, y + 1)
            }
        }
        return (&image::CMYK { pix: img.pix, stride: img.stride, rect: img.rect }, nil)
    }
    let bounds = d.img3.bounds()
    let mutable img = image::new_cmyk(bounds)
    let translations = ([struct { src: [byte], stride: integer }; 4]) { struct { src: [byte], stride: integer } { src: d.img3.y, stride: d.img3.y_stride }, struct { src: [byte], stride: integer } { src: d.img3.cb, stride: d.img3.c_stride }, struct { src: [byte], stride: integer } { src: d.img3.cr, stride: d.img3.c_stride }, struct { src: [byte], stride: integer } { src: d.black_pix, stride: d.black_stride } }
    for (t, translation) in translations {
        let subsample = d.comp[t].h != d.comp[0].h or d.comp[t].v != d.comp[0].v
        {
            let mutable i_base = 0
            let mutable y = bounds.min.y
            while y < bounds.max.y {
                let mutable sy = y - bounds.min.y
                if subsample {
                    sy /= 2
                }
                {
                    let mutable i = i_base + t
                    let mutable x = bounds.min.x
                    while x < bounds.max.x {
                        let mutable sx = x - bounds.min.x
                        if subsample {
                            sx /= 2
                        }
                        img.pix[i] = 255 - translation.src[sy * translation.stride + sx]
                        (i, x) = (i + 4, x + 1)
                    }
                }
                (i_base, y) = (i_base + img.stride, y + 1)
            }
        }
    }
    return (img, nil)
}

function (d: &Decoder).is_rgb() -> boolean {
    if d.jfif {
        return false
    }
    if d.adobe_transform_valid and d.adobe_transform == ADOBE_TRANSFORM_UNKNOWN {
        return true
    }
    return d.comp[0].c == 'R' and d.comp[1].c == 'G' and d.comp[2].c == 'B'
}

function (mutable d: &Decoder).convert_to_rgb() -> (image::Image, Error) {
    let h0 = d.comp[0].h
    let h1 = d.comp[1].h
    let h2 = d.comp[2].h
    let v0 = d.comp[0].v
    let v1 = d.comp[1].v
    let v2 = d.comp[2].v
    if h1 != h2 or h0 % h1 != 0 or v1 != v2 or v0 % v1 != 0 {
        return (nil, err_unsupported_subsampling_ratio)
    }
    let c_scale = h0 / h1
    let bounds = d.img3.bounds()
    let mutable img = image::new_rgba(bounds)
    {
        let mutable y = bounds.min.y
        while y < bounds.max.y {
            let po = img.pix_offset(bounds.min.x, y)
            let yo = d.img3.y_offset(bounds.min.x, y)
            let co = d.img3.c_offset(bounds.min.x, y)
            {
                let mutable i = 0
                let i_max = bounds.max.x - bounds.min.x
                while i < i_max {
                    img.pix[po + 4 * i + 0] = d.img3.y[yo + i]
                    img.pix[po + 4 * i + 1] = d.img3.cb[co + i / c_scale]
                    img.pix[po + 4 * i + 2] = d.img3.cr[co + i / c_scale]
                    img.pix[po + 4 * i + 3] = 255
                    i += 1
                }
            }
            y += 1
        }
    }
    return (img, nil)
}

// decode reads a JPEG image from r and returns it as an `image::Image`.
export function decode(r: io::Reader) -> (image::Image, Error) {
    let mutable d = Decoder {}
    return d.decode(r, false)
}

// decode_config returns the color model and dimensions of a JPEG image without
// decoding the entire image.
export function decode_config(r: io::Reader) -> (image::Config, Error) {
    let mutable d = Decoder {}
    {
        let (_, err) = d.decode(r, true)
        if err != nil {
            return (image::Config {}, err)
        }
    }
    when d.n_comp is {
        1 => {
            return (image::Config { color_model: color::gray_model, width: d.width, height: d.height }, nil)
        }
        3 => {
            let mutable cm = color::y_cb_cr_model
            if d.is_rgb() {
                cm = color::rgba_model
            }
            return (image::Config { color_model: cm, width: d.width, height: d.height }, nil)
        }
        4 => {
            return (image::Config { color_model: color::cmyk_model, width: d.width, height: d.height }, nil)
        }
    }
    return (image::Config {}, "missing SOF marker" as FormatError)
}

function init() {
    image::register_format("jpeg", "\xff\xd8", decode, decode_config)
}
