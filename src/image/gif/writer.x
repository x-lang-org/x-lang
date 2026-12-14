// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/gif/writer.go
module gif

import bufio
import bytes
import compress.lzw
import errors
import image
import image.color
import image.color.palette
import image.draw
import internal.byteorder
import io
import math.bits

const GC_LABEL = 0xF9

const GC_BLOCK_SIZE = 0x04

function log2(x: integer) -> integer {
    if x < 2 {
        return 0
    }
    return bits::len((x - 1) as uint) - 1
}

// Writer is a buffered writer.
interface Writer extends io::Writer, io::ByteWriter {
    function flush() -> Error
}

// Encoder encodes an image to the GIF format.
struct Encoder {
    w: Writer,
    err: Error,
    g: GIF,
    global_ct: integer,
    buf: [byte; 256],
    global_color_table: [byte; 3 * 256],
    local_color_table: [byte; 3 * 256],
}

// BlockWriter writes the block structure of GIF image data, which
// comprises (n, (n bytes)) blocks, with 1 <= n <= 255. It is the
// writer given to the LZW encoder, which is thus immune to the
// blocking.
struct BlockWriter {
    e: &Encoder,
}

function (mutable b: BlockWriter).setup() {
    b.e.buf[0] = 0
}

export function (b: BlockWriter).flush() -> Error {
    return b.e.err
}

export function (mutable b: BlockWriter).write_byte(c: byte) -> Error {
    if b.e.err != nil {
        return b.e.err
    }
    b.e.buf[0] += 1
    b.e.buf[b.e.buf[0]] = c
    if b.e.buf[0] < 255 {
        return nil
    }
    b.e.write(b.e.buf[..<256])
    b.e.buf[0] = 0
    return b.e.err
}

// blockWriter must be an io.Writer for lzw.NewWriter, but this is never
// actually called.
export function (b: BlockWriter).write(data: [byte]) -> (integer, Error) {
    for (i, c) in data {
        {
            let err = b.write_byte(c)
            if err != nil {
                return (i, err)
            }
        }
    }
    return (data.length(), nil)
}

function (mutable b: BlockWriter).close() {
    if b.e.buf[0] == 0 {
        b.e.write_byte(0)
    } else {
        let n = b.e.buf[0] as uint
        b.e.buf[n + 1] = 0
        b.e.write(b.e.buf[..<n + 2])
    }
    b.e.flush()
}

function (mutable e: &Encoder).flush() {
    if e.err != nil {
        return
    }
    e.err = e.w.flush()
}

function (mutable e: &Encoder).write(p: [byte]) {
    if e.err != nil {
        return
    }
    (_, e.err) = e.w.write(p)
}

function (mutable e: &Encoder).write_byte(b: byte) {
    if e.err != nil {
        return
    }
    e.err = e.w.write_byte(b)
}

function (mutable e: &Encoder).write_header() {
    if e.err != nil {
        return
    }
    (_, e.err) = io::write_string(e.w, "GIF89a")
    if e.err != nil {
        return
    }
    byteorder::le_put_uint16(e.buf[0..<2], e.g.config.width as uint16)
    byteorder::le_put_uint16(e.buf[2..<4], e.g.config.height as uint16)
    e.write(e.buf[..<4])
    {
        let (p, ok) = try_as<color::Palette>(e.g.config.color_model)
        if ok and p.length() > 0 {
            let padded_size = log2(p.length())
            e.buf[0] = F_COLOR_TABLE | (padded_size as uint8)
            e.buf[1] = e.g.background_index
            e.buf[2] = 0x00
            e.write(e.buf[..<3])
            let mutable err: Error = nil
            (e.global_ct, err) = encode_color_table(e.global_color_table[..], p, padded_size)
            if err != nil and e.err == nil {
                e.err = err
                return
            }
            e.write(e.global_color_table[..<e.global_ct])
        } else {
            e.buf[0] = 0x00
            e.buf[1] = 0x00
            e.buf[2] = 0x00
            e.write(e.buf[..<3])
        }
    }
    if e.g.image.length() > 1 and e.g.loop_count >= 0 {
        e.buf[0] = 0x21
        e.buf[1] = 0xff
        e.buf[2] = 0x0b
        e.write(e.buf[..<3])
        let (_, err) = io::write_string(e.w, "NETSCAPE2.0")
        if err != nil and e.err == nil {
            e.err = err
            return
        }
        e.buf[0] = 0x03
        e.buf[1] = 0x01
        byteorder::le_put_uint16(e.buf[2..<4], e.g.loop_count as uint16)
        e.buf[4] = 0x00
        e.write(e.buf[..<5])
    }
}

function encode_color_table(mutable dst: [byte], p: color::Palette, size: integer) -> (integer, Error) {
    if size as uint >= 8 {
        return (0, errors::new("gif: cannot encode color table with more than 256 entries"))
    }
    for (i, c) in p {
        if c == nil {
            return (0, errors::new("gif: cannot encode color table with nil entries"))
        }
        let mutable r: uint8 = 0
        let mutable g: uint8 = 0
        let mutable b: uint8 = 0
        {
            let (rgba, ok) = try_as<color::RGBA>(c)
            if ok {
                (r, g, b) = (rgba.r, rgba.g, rgba.b)
            } else {
                let (rr, gg, bb, _) = c.rgba()
                (r, g, b) = ((rr >> 8) as uint8, (gg >> 8) as uint8, (bb >> 8) as uint8)
            }
        }
        dst[3 * i + 0] = r
        dst[3 * i + 1] = g
        dst[3 * i + 2] = b
    }
    let n = 1 << (size + 1)
    if n > p.length() {
        dst[3 * p.length()..<3 * n].clear()
    }
    return (3 * n, nil)
}

function (e: &Encoder).color_tables_match(local_len: integer, transparent_index: integer) -> boolean {
    let local_size = 3 * local_len
    if transparent_index >= 0 {
        let tr_off = 3 * transparent_index
        return bytes::equal(e.global_color_table[..<tr_off], e.local_color_table[..<tr_off]) and bytes::equal(e.global_color_table[tr_off + 3..<local_size], e.local_color_table[tr_off + 3..<local_size])
    }
    return bytes::equal(e.global_color_table[..<local_size], e.local_color_table[..<local_size])
}

function (mutable e: &Encoder).write_image_block(mutable pm: &image::Paletted, delay: integer, disposal: byte) {
    if e.err != nil {
        return
    }
    if pm.palette.length() == 0 {
        e.err = errors::new("gif: cannot encode image block with empty palette")
        return
    }
    let b = pm.bounds()
    if b.min.x < 0 or b.max.x >= 1 << 16 or b.min.y < 0 or b.max.y >= 1 << 16 {
        e.err = errors::new("gif: image block is too large to encode")
        return
    }
    if not b.in(image::Rectangle { max: image::Point { x: e.g.config.width, y: e.g.config.height } }) {
        e.err = errors::new("gif: image block is out of bounds")
        return
    }
    let mutable transparent_index = -1
    for (i, c) in pm.palette {
        if c == nil {
            e.err = errors::new("gif: cannot encode color table with nil entries")
            return
        }
        {
            let (_, _, _, a) = c.rgba()
            if a == 0 {
                transparent_index = i
                break
            }
        }
    }
    if delay > 0 or disposal != 0 or transparent_index != -1 {
        e.buf[0] = S_EXTENSION
        e.buf[1] = GC_LABEL
        e.buf[2] = GC_BLOCK_SIZE
        if transparent_index != -1 {
            e.buf[3] = 0x01 | (disposal << 2)
        } else {
            e.buf[3] = 0x00 | (disposal << 2)
        }
        byteorder::le_put_uint16(e.buf[4..<6], delay as uint16)
        if transparent_index != -1 {
            e.buf[6] = transparent_index as uint8
        } else {
            e.buf[6] = 0x00
        }
        e.buf[7] = 0x00
        e.write(e.buf[..<8])
    }
    e.buf[0] = S_IMAGE_DESCRIPTOR
    byteorder::le_put_uint16(e.buf[1..<3], b.min.x as uint16)
    byteorder::le_put_uint16(e.buf[3..<5], b.min.y as uint16)
    byteorder::le_put_uint16(e.buf[5..<7], b.dx() as uint16)
    byteorder::le_put_uint16(e.buf[7..<9], b.dy() as uint16)
    e.write(e.buf[..<9])
    let padded_size = log2(pm.palette.length())
    {
        let (mutable gp, ok) = try_as<color::Palette>(e.g.config.color_model)
        if ok and pm.palette.length() <= gp.length() and &gp[0] == &pm.palette[0] {
            e.write_byte(0)
        } else {
            let (ct, err) = encode_color_table(e.local_color_table[..], pm.palette, padded_size)
            if err != nil {
                if e.err == nil {
                    e.err = err
                }
                return
            }
            if ct <= e.global_ct and e.color_tables_match(pm.palette.length(), transparent_index) {
                e.write_byte(0)
            } else {
                e.write_byte(F_COLOR_TABLE | (padded_size as uint8))
                e.write(e.local_color_table[..<ct])
            }
        }
    }
    let mutable lit_width = padded_size + 1
    if lit_width < 2 {
        lit_width = 2
    }
    e.write_byte(lit_width as uint8)
    let bw = BlockWriter { e: e }
    bw.setup()
    let lzww = lzw::new_writer(bw, lzw::LSB, lit_width)
    {
        let dx = b.dx()
        if dx == pm.stride {
            (_, e.err) = lzww.write(pm.pix[..<dx * b.dy()])
            if e.err != nil {
                lzww.close()
                return
            }
        } else {
            {
                let mutable i = 0
                let mutable y = b.min.y
                while y < b.max.y {
                    (_, e.err) = lzww.write(pm.pix[i..<i + dx])
                    if e.err != nil {
                        lzww.close()
                        return
                    }
                    (i, y) = (i + pm.stride, y + 1)
                }
            }
        }
    }
    lzww.close()
    bw.close()
}

// Options are the encoding parameters.
export struct Options {
    export num_colors: integer,
    export quantizer: draw::Quantizer,
    export drawer: draw::Drawer,
}

// encode_all writes the images in g to w in GIF format with the
// given loop count and delay between frames.
export function encode_all(w: io::Writer, mutable g: &GIF) -> Error {
    if g.image.length() == 0 {
        return errors::new("gif: must provide at least one image")
    }
    if g.image.length() != g.delay.length() {
        return errors::new("gif: mismatched image and delay lengths")
    }
    let mutable e = Encoder { g: *g }
    if e.g.disposal != nil and e.g.image.length() != e.g.disposal.length() {
        return errors::new("gif: mismatched image and disposal lengths")
    }
    if e.g.config == image::Config {} {
        let p = g.image[0].bounds().max
        e.g.config.width = p.x
        e.g.config.height = p.y
    } else if e.g.config.color_model != nil {
        {
            let (_, ok) = try_as<color::Palette>(e.g.config.color_model)
            if not ok {
                return errors::new("gif: GIF color model must be a color.Palette")
            }
        }
    }
    {
        let (ww, ok) = try_as<Writer>(w)
        if ok {
            e.w = ww
        } else {
            e.w = bufio::new_writer(w)
        }
    }
    e.write_header()
    for (i, pm) in g.image {
        let mutable disposal = 0 as uint8
        if g.disposal != nil {
            disposal = g.disposal[i]
        }
        e.write_image_block(pm, g.delay[i], disposal)
    }
    e.write_byte(S_TRAILER)
    e.flush()
    return e.err
}

// encode writes the Image m to w in GIF format.
export function encode(w: io::Writer, m: image::Image, o: &Options) -> Error {
    let b = m.bounds()
    if b.dx() >= 1 << 16 or b.dy() >= 1 << 16 {
        return errors::new("gif: image is too large to encode")
    }
    let mutable opts = Options {}
    if o != nil {
        opts = *o
    }
    if opts.num_colors < 1 or 256 < opts.num_colors {
        opts.num_colors = 256
    }
    if opts.drawer == nil {
        opts.drawer = draw::floyd_steinberg
    }
    let (mutable pm, _) = try_as<&image::Paletted>(m)
    if pm == nil {
        {
            let (cp, ok) = try_as<color::Palette>(m.color_model())
            if ok {
                pm = image::new_paletted(b, cp)
                {
                    let mutable y = b.min.y
                    while y < b.max.y {
                        {
                            let mutable x = b.min.x
                            while x < b.max.x {
                                pm.set(x, y, cp.convert(m.at(x, y)))
                                x += 1
                            }
                        }
                        y += 1
                    }
                }
            }
        }
    }
    if pm == nil or pm.palette.length() > opts.num_colors {
        pm = image::new_paletted(b, palette::plan9[..<opts.num_colors])
        if opts.quantizer != nil {
            pm.palette = opts.quantizer.quantize(color::Palette::with_capacity(opts.num_colors), m)
        }
        opts.drawer.draw(pm, b, m, b.min)
    }
    if pm.rect.min != image::Point {} {
        let mutable dup = *pm
        dup.rect = dup.rect.sub(dup.rect.min)
        pm = &dup
    }
    return encode_all(w, &GIF { image: [pm], delay: [0], config: image::Config { color_model: pm.palette, width: b.dx(), height: b.dy() } })
}
