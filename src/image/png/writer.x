// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/png/writer.go
module png

import bufio
import compress.zlib
import encoding.binary
import hash.crc32
import image
import image.color
import io
import strconv

// Encoder configures encoding PNG images.
export struct Encoder {
    export compression_level: CompressionLevel,
    export buffer_pool: EncoderBufferPool,
}

// EncoderBufferPool is an interface for getting and returning temporary
// instances of the `EncoderBuffer` struct. This can be used to reuse buffers
// when encoding multiple images.
export interface EncoderBufferPool {
    function get() -> &EncoderBuffer
    function put(_: &EncoderBuffer)
}

// EncoderBuffer holds the buffers used for encoding PNG images.
export type EncoderBuffer = Encoder_inner

struct Encoder_inner {
    enc: &Encoder,
    w: io::Writer,
    m: image::Image,
    cb: integer,
    err: Error,
    header: [byte; 8],
    footer: [byte; 4],
    tmp: [byte; 4 * 256],
    cr: [[uint8]; N_FILTER],
    pr: [uint8],
    zw: &zlib::Writer,
    zw_level: integer,
    bw: &bufio::Writer,
}

// CompressionLevel indicates the compression level.
export type CompressionLevel = integer

export const DEFAULT_COMPRESSION: CompressionLevel = 0

export const NO_COMPRESSION: CompressionLevel = -1

export const BEST_SPEED: CompressionLevel = -2

export const BEST_COMPRESSION: CompressionLevel = -3

interface Opaquer {
    function opaque() -> boolean
}

// Returns whether or not the image is fully opaque.
function opaque(m: image::Image) -> boolean {
    {
        let (o, ok) = try_as<Opaquer>(m)
        if ok {
            return o.opaque()
        }
    }
    let b = m.bounds()
    {
        let mutable y = b.min.y
        while y < b.max.y {
            {
                let mutable x = b.min.x
                while x < b.max.x {
                    let (_, _, _, a) = m.at(x, y).rgba()
                    if a != 0xffff {
                        return false
                    }
                    x += 1
                }
            }
            y += 1
        }
    }
    return true
}

// The absolute value of a byte interpreted as a signed int8.
function abs8(d: uint8) -> integer {
    if d < 128 {
        return d as integer
    }
    return 256 - (d as integer)
}

function (mutable e: &Encoder_inner).write_chunk(b: [byte], name: string) {
    if e.err != nil {
        return
    }
    let n = b.length() as uint32
    if n as integer != b.length() {
        e.err = (name + " chunk is too large: " + strconv::itoa(b.length())) as UnsupportedError
        return
    }
    binary::big_endian.put_uint32(e.header[..<4], n)
    e.header[4] = name[0]
    e.header[5] = name[1]
    e.header[6] = name[2]
    e.header[7] = name[3]
    let crc = crc32::new_ieee()
    crc.write(e.header[4..<8])
    crc.write(b)
    binary::big_endian.put_uint32(e.footer[..<4], crc.sum32())
    (_, e.err) = e.w.write(e.header[..<8])
    if e.err != nil {
        return
    }
    (_, e.err) = e.w.write(b)
    if e.err != nil {
        return
    }
    (_, e.err) = e.w.write(e.footer[..<4])
}

function (mutable e: &Encoder_inner).write_ihdr() {
    let b = e.m.bounds()
    binary::big_endian.put_uint32(e.tmp[0..<4], b.dx() as uint32)
    binary::big_endian.put_uint32(e.tmp[4..<8], b.dy() as uint32)
    when e.cb is {
        CB_G8 => {
            e.tmp[8] = 8
            e.tmp[9] = CT_GRAYSCALE
        }
        CB_TC8 => {
            e.tmp[8] = 8
            e.tmp[9] = CT_TRUE_COLOR
        }
        CB_P8 => {
            e.tmp[8] = 8
            e.tmp[9] = CT_PALETTED
        }
        CB_P4 => {
            e.tmp[8] = 4
            e.tmp[9] = CT_PALETTED
        }
        CB_P2 => {
            e.tmp[8] = 2
            e.tmp[9] = CT_PALETTED
        }
        CB_P1 => {
            e.tmp[8] = 1
            e.tmp[9] = CT_PALETTED
        }
        CB_TCA8 => {
            e.tmp[8] = 8
            e.tmp[9] = CT_TRUE_COLOR_ALPHA
        }
        CB_G16 => {
            e.tmp[8] = 16
            e.tmp[9] = CT_GRAYSCALE
        }
        CB_TC16 => {
            e.tmp[8] = 16
            e.tmp[9] = CT_TRUE_COLOR
        }
        CB_TCA16 => {
            e.tmp[8] = 16
            e.tmp[9] = CT_TRUE_COLOR_ALPHA
        }
    }
    e.tmp[10] = 0
    e.tmp[11] = 0
    e.tmp[12] = 0
    e.write_chunk(e.tmp[..<13], "IHDR")
}

function (mutable e: &Encoder_inner).write_plte_and_trns(p: color::Palette) {
    if p.length() < 1 or p.length() > 256 {
        e.err = ("bad palette length: " + strconv::itoa(p.length())) as FormatError
        return
    }
    let mutable last = -1
    for (i, c) in p {
        let c1 = assert_as<color::NRGBA>(color::nrgba_model.convert(c))
        e.tmp[3 * i + 0] = c1.r
        e.tmp[3 * i + 1] = c1.g
        e.tmp[3 * i + 2] = c1.b
        if c1.a != 0xff {
            last = i
        }
        e.tmp[3 * 256 + i] = c1.a
    }
    e.write_chunk(e.tmp[..<3 * p.length()], "PLTE")
    if last != -1 {
        e.write_chunk(e.tmp[3 * 256..<3 * 256 + 1 + last], "tRNS")
    }
}

// An encoder is an io.Writer that satisfies writes by writing PNG IDAT chunks,
// including an 8-byte header and 4-byte CRC checksum per Write call. Such calls
// should be relatively infrequent, since writeIDATs uses a `bufio::Writer`.
// This method should only be called from writeIDATs (via writeImage).
// No other code should treat an encoder as an io.Writer.
export function (mutable e: &Encoder_inner).write(b: [byte]) -> (integer, Error) {
    e.write_chunk(b, "IDAT")
    if e.err != nil {
        return (0, e.err)
    }
    return (b.length(), nil)
}

// Chooses the filter to use for encoding the current row, and applies it.
// The return value is the index of the filter and also of the row in cr that has had it applied.
function filter(cr: &[[byte]; N_FILTER], pr: [byte], bpp: integer) -> integer {
    let cdat0 = cr[0][1..]
    let mutable cdat1 = cr[1][1..]
    let mutable cdat2 = cr[2][1..]
    let mutable cdat3 = cr[3][1..]
    let mutable cdat4 = cr[4][1..]
    let pdat = pr[1..]
    let n = cdat0.length()
    let mutable sum = 0
    {
        let mutable i = 0
        while i < n {
            cdat2[i] = cdat0[i] - pdat[i]
            sum += abs8(cdat2[i])
            i += 1
        }
    }
    let mutable best = sum
    let mutable filter = FT_UP
    sum = 0
    {
        let mutable i = 0
        while i < bpp {
            cdat4[i] = cdat0[i] - pdat[i]
            sum += abs8(cdat4[i])
            i += 1
        }
    }
    {
        let mutable i = bpp
        while i < n {
            cdat4[i] = cdat0[i] - paeth(cdat0[i - bpp], pdat[i], pdat[i - bpp])
            sum += abs8(cdat4[i])
            if sum >= best {
                break
            }
            i += 1
        }
    }
    if sum < best {
        best = sum
        filter = FT_PAETH
    }
    sum = 0
    {
        let mutable i = 0
        while i < n {
            sum += abs8(cdat0[i])
            if sum >= best {
                break
            }
            i += 1
        }
    }
    if sum < best {
        best = sum
        filter = FT_NONE
    }
    sum = 0
    {
        let mutable i = 0
        while i < bpp {
            cdat1[i] = cdat0[i]
            sum += abs8(cdat1[i])
            i += 1
        }
    }
    {
        let mutable i = bpp
        while i < n {
            cdat1[i] = cdat0[i] - cdat0[i - bpp]
            sum += abs8(cdat1[i])
            if sum >= best {
                break
            }
            i += 1
        }
    }
    if sum < best {
        best = sum
        filter = FT_SUB
    }
    sum = 0
    {
        let mutable i = 0
        while i < bpp {
            cdat3[i] = cdat0[i] - pdat[i] / 2
            sum += abs8(cdat3[i])
            i += 1
        }
    }
    {
        let mutable i = bpp
        while i < n {
            cdat3[i] = cdat0[i] - ((((cdat0[i - bpp] as integer) + (pdat[i] as integer)) / 2) as uint8)
            sum += abs8(cdat3[i])
            if sum >= best {
                break
            }
            i += 1
        }
    }
    if sum < best {
        filter = FT_AVERAGE
    }
    return filter
}

function (mutable e: &Encoder_inner).write_image(w: io::Writer, m: image::Image, cb: integer, level: integer) -> Error {
    if e.zw == nil or e.zw_level != level {
        let (zw, err) = zlib::new_writer_level(w, level)
        if err != nil {
            return err
        }
        e.zw = zw
        e.zw_level = level
    } else {
        e.zw.reset(w)
    }
    defer e.zw.close()
    let mutable bits_per_pixel = 0
    when cb is {
        CB_G8 => {
            bits_per_pixel = 8
        }
        CB_TC8 => {
            bits_per_pixel = 24
        }
        CB_P8 => {
            bits_per_pixel = 8
        }
        CB_P4 => {
            bits_per_pixel = 4
        }
        CB_P2 => {
            bits_per_pixel = 2
        }
        CB_P1 => {
            bits_per_pixel = 1
        }
        CB_TCA8 => {
            bits_per_pixel = 32
        }
        CB_TC16 => {
            bits_per_pixel = 48
        }
        CB_TCA16 => {
            bits_per_pixel = 64
        }
        CB_G16 => {
            bits_per_pixel = 16
        }
    }
    let b = m.bounds()
    let sz = 1 + (bits_per_pixel * b.dx() + 7) / 8
    for i in 0..<e.cr.length() {
        if e.cr[i].capacity() < sz {
            e.cr[i] = ([uint8])::with_length(sz)
        } else {
            e.cr[i] = e.cr[i][..<sz]
        }
        e.cr[i][0] = i as uint8
    }
    let mutable cr = e.cr
    if e.pr.capacity() < sz {
        e.pr = ([uint8])::with_length(sz)
    } else {
        e.pr = e.pr[..<sz]
        e.pr.clear()
    }
    let mutable pr = e.pr
    let (gray, _) = try_as<&image::Gray>(m)
    let (mutable rgba, _) = try_as<&image::RGBA>(m)
    let (paletted, _) = try_as<&image::Paletted>(m)
    let (nrgba, _) = try_as<&image::NRGBA>(m)
    {
        let mutable y = b.min.y
        while y < b.max.y {
            let mutable i = 1
            when cb is {
                CB_G8 => {
                    if gray != nil {
                        let offset = (y - b.min.y) * gray.stride
                        cr[0][1..].copy_from(gray.pix[offset..<offset + b.dx()])
                    } else {
                        {
                            let mutable x = b.min.x
                            while x < b.max.x {
                                let c = assert_as<color::Gray>(color::gray_model.convert(m.at(x, y)))
                                cr[0][i] = c.y
                                i += 1
                                x += 1
                            }
                        }
                    }
                }
                CB_TC8 => {
                    let mutable cr0 = cr[0]
                    let mutable stride = 0
                    let mutable pix = nil as [byte]
                    if rgba != nil {
                        (stride, pix) = (rgba.stride, rgba.pix)
                    } else if nrgba != nil {
                        (stride, pix) = (nrgba.stride, nrgba.pix)
                    }
                    if stride != 0 {
                        let j0 = (y - b.min.y) * stride
                        let j1 = j0 + b.dx() * 4
                        {
                            let mutable j = j0
                            while j < j1 {
                                cr0[i + 0] = pix[j + 0]
                                cr0[i + 1] = pix[j + 1]
                                cr0[i + 2] = pix[j + 2]
                                i += 3
                                j += 4
                            }
                        }
                    } else {
                        {
                            let mutable x = b.min.x
                            while x < b.max.x {
                                let (r, g, b, _) = m.at(x, y).rgba()
                                cr0[i + 0] = (r >> 8) as uint8
                                cr0[i + 1] = (g >> 8) as uint8
                                cr0[i + 2] = (b >> 8) as uint8
                                i += 3
                                x += 1
                            }
                        }
                    }
                }
                CB_P8 => {
                    if paletted != nil {
                        let offset = (y - b.min.y) * paletted.stride
                        cr[0][1..].copy_from(paletted.pix[offset..<offset + b.dx()])
                    } else {
                        let pi = assert_as<image::PalettedImage>(m)
                        {
                            let mutable x = b.min.x
                            while x < b.max.x {
                                cr[0][i] = pi.color_index_at(x, y)
                                i += 1
                                x += 1
                            }
                        }
                    }
                }
                CB_P4 | CB_P2 | CB_P1 => {
                    let pi = assert_as<image::PalettedImage>(m)
                    let mutable a: uint8 = 0
                    let mutable c: integer = 0
                    let pixels_per_byte = 8 / bits_per_pixel
                    {
                        let mutable x = b.min.x
                        while x < b.max.x {
                            a = (a << (bits_per_pixel as uint)) | pi.color_index_at(x, y)
                            c += 1
                            if c == pixels_per_byte {
                                cr[0][i] = a
                                i += 1
                                a = 0
                                c = 0
                            }
                            x += 1
                        }
                    }
                    if c != 0 {
                        while c != pixels_per_byte {
                            a = a << (bits_per_pixel as uint)
                            c += 1
                        }
                        cr[0][i] = a
                    }
                }
                CB_TCA8 => {
                    if nrgba != nil {
                        let offset = (y - b.min.y) * nrgba.stride
                        cr[0][1..].copy_from(nrgba.pix[offset..<offset + b.dx() * 4])
                    } else if rgba != nil {
                        let mutable dst = cr[0][1..]
                        let mutable src = rgba.pix[rgba.pix_offset(b.min.x, y)..<rgba.pix_offset(b.max.x, y)]
                        while src.length() >= 4 {
                            let mutable d = dst as &[byte; 4]
                            let s = src as &[byte; 4]
                            if s[3] == 0x00 {
                                d[0] = 0
                                d[1] = 0
                                d[2] = 0
                                d[3] = 0
                            } else if s[3] == 0xff {
                                d[..].copy_from(s[..])
                            } else {
                                // This code does the same as color.NRGBAModel.Convert(
                                // rgba.At(x, y)).(color.NRGBA) but with no extra memory
                                // allocations or interface/function call overhead.
                                // The multiplier m combines 0x101 (which converts
                                // 8-bit color to 16-bit color) and 0xffff (which, when
                                // combined with the division-by-a, converts from
                                // alpha-premultiplied to non-alpha-premultiplied).
                                const M = 0x101 * 0xffff
                                let a = (s[3] as uint32) * 0x101
                                d[0] = (((s[0] as uint32) * M / a) >> 8) as uint8
                                d[1] = (((s[1] as uint32) * M / a) >> 8) as uint8
                                d[2] = (((s[2] as uint32) * M / a) >> 8) as uint8
                                d[3] = s[3]
                            }
                            (dst, src) = (dst[4..], src[4..])
                        }
                    } else {
                        {
                            let mutable x = b.min.x
                            while x < b.max.x {
                                let c = assert_as<color::NRGBA>(color::nrgba_model.convert(m.at(x, y)))
                                cr[0][i + 0] = c.r
                                cr[0][i + 1] = c.g
                                cr[0][i + 2] = c.b
                                cr[0][i + 3] = c.a
                                i += 4
                                x += 1
                            }
                        }
                    }
                }
                CB_G16 => {
                    {
                        let mutable x = b.min.x
                        while x < b.max.x {
                            let c = assert_as<color::Gray16>(color::gray16_model.convert(m.at(x, y)))
                            cr[0][i + 0] = (c.y >> 8) as uint8
                            cr[0][i + 1] = c.y as uint8
                            i += 2
                            x += 1
                        }
                    }
                }
                CB_TC16 => {
                    {
                        let mutable x = b.min.x
                        while x < b.max.x {
                            let (r, g, b, _) = m.at(x, y).rgba()
                            cr[0][i + 0] = (r >> 8) as uint8
                            cr[0][i + 1] = r as uint8
                            cr[0][i + 2] = (g >> 8) as uint8
                            cr[0][i + 3] = g as uint8
                            cr[0][i + 4] = (b >> 8) as uint8
                            cr[0][i + 5] = b as uint8
                            i += 6
                            x += 1
                        }
                    }
                }
                CB_TCA16 => {
                    {
                        let mutable x = b.min.x
                        while x < b.max.x {
                            let c = assert_as<color::NRGBA64>(color::nrgba64_model.convert(m.at(x, y)))
                            cr[0][i + 0] = (c.r >> 8) as uint8
                            cr[0][i + 1] = c.r as uint8
                            cr[0][i + 2] = (c.g >> 8) as uint8
                            cr[0][i + 3] = c.g as uint8
                            cr[0][i + 4] = (c.b >> 8) as uint8
                            cr[0][i + 5] = c.b as uint8
                            cr[0][i + 6] = (c.a >> 8) as uint8
                            cr[0][i + 7] = c.a as uint8
                            i += 8
                            x += 1
                        }
                    }
                }
            }
            let mutable f = FT_NONE
            if level != zlib::NO_COMPRESSION and cb != CB_P8 and cb != CB_P4 and cb != CB_P2 and cb != CB_P1 {
                let bpp = bits_per_pixel / 8
                f = filter(&cr, pr, bpp)
            }
            {
                let (_, err) = e.zw.write(cr[f])
                if err != nil {
                    return err
                }
            }
            (pr, cr[0]) = (cr[0], pr)
            y += 1
        }
    }
    return nil
}

// Write the actual image data to one or more IDAT chunks.
function (mutable e: &Encoder_inner).write_ida_ts() {
    if e.err != nil {
        return
    }
    if e.bw == nil {
        e.bw = bufio::new_writer_size(e, 1 << 15)
    } else {
        e.bw.reset(e)
    }
    e.err = e.write_image(e.bw, e.m, e.cb, level_to_zlib(e.enc.compression_level))
    if e.err != nil {
        return
    }
    e.err = e.bw.flush()
}

// This function is required because we want the zero value of
// Encoder.CompressionLevel to map to zlib.DefaultCompression.
function level_to_zlib(l: CompressionLevel) -> integer {
    when l is {
        DEFAULT_COMPRESSION => {
            return zlib::DEFAULT_COMPRESSION
        }
        NO_COMPRESSION => {
            return zlib::NO_COMPRESSION
        }
        BEST_SPEED => {
            return zlib::BEST_SPEED
        }
        BEST_COMPRESSION => {
            return zlib::BEST_COMPRESSION
        }
        _ => {
            return zlib::DEFAULT_COMPRESSION
        }
    }
}

function (mutable e: &Encoder_inner).write_iend() {
    e.write_chunk(nil, "IEND")
}

// encode writes the Image m to w in PNG format. Any Image may be
// encoded, but images that are not `image::NRGBA` might be encoded lossily.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function encode(w: io::Writer, m: image::Image) -> Error {
    let mutable e = Encoder {}
    return e.encode(w, m)
}

// Encoder.encode writes the Image m to w in PNG format.
// Note that the exact bytes written to w are not covered by the Go 1
// compatibility promise. Callers, including tests, should not depend on the
// exact written bytes.
export function (enc: &Encoder).encode(w: io::Writer, m: image::Image) -> Error {
    let mw = m.bounds().dx() as int64
    let mh = m.bounds().dy() as int64
    if mw <= 0 or mh <= 0 or mw >= 1 << 32 or mh >= 1 << 32 {
        return ("invalid image size: " + strconv::format_int(mw, 10) + "x" + strconv::format_int(mh, 10)) as FormatError
    }
    let mutable e: &Encoder_inner = nil
    if enc.buffer_pool != nil {
        let buffer = enc.buffer_pool.get()
        e = buffer as &Encoder_inner
    }
    if e == nil {
        e = &Encoder_inner {}
    }
    if enc.buffer_pool != nil {
        defer enc.buffer_pool.put(e as &EncoderBuffer)
    }
    e.enc = enc
    e.w = w
    e.m = m
    let mutable pal: color::Palette = nil
    {
        let (_, ok) = try_as<image::PalettedImage>(m)
        if ok {
            (pal, _) = try_as<color::Palette>(m.color_model())
        }
    }
    if pal != nil {
        if pal.length() <= 2 {
            e.cb = CB_P1
        } else if pal.length() <= 4 {
            e.cb = CB_P2
        } else if pal.length() <= 16 {
            e.cb = CB_P4
        } else {
            e.cb = CB_P8
        }
    } else {
        when m.color_model() is {
            color::gray_model => {
                e.cb = CB_G8
            }
            color::gray16_model => {
                e.cb = CB_G16
            }
            color::rgba_model | color::nrgba_model | color::alpha_model => {
                if opaque(m) {
                    e.cb = CB_TC8
                } else {
                    e.cb = CB_TCA8
                }
            }
            _ => {
                if opaque(m) {
                    e.cb = CB_TC16
                } else {
                    e.cb = CB_TCA16
                }
            }
        }
    }
    (_, e.err) = io::write_string(w, PNG_HEADER)
    e.write_ihdr()
    if pal != nil {
        e.write_plte_and_trns(pal)
    }
    e.write_ida_ts()
    e.write_iend()
    return e.err
}
