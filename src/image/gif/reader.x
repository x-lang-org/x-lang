// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gif implements a GIF image decoder and encoder.
//
// The GIF specification is at https://www.w3.org/Graphics/GIF/spec-gif89a.txt.
//
// When decoding untrusted input, read dimensions with [DecodeConfig] before
// calling [Decode] or [DecodeAll]; see those functions and the "Security
// Considerations" section in the [image] package documentation.

// Translated from go1.27.5 src/image/gif/reader.go
module gif

import bufio
import compress.lzw
import errors
import fmt
import image
import image.color
import io

let err_not_enough = errors::new("gif: not enough image data")

let err_too_much = errors::new("gif: too much image data")

let err_bad_pixel = errors::new("gif: invalid pixel value")

// If the io.Reader does not also have ReadByte, then decode will introduce its own buffering.
interface Reader extends io::Reader, io::ByteReader {}

// Fields.
const F_COLOR_TABLE = 1 << 7

const F_INTERLACE = 1 << 6

const F_COLOR_TABLE_BITS_MASK = 7

// Graphic control flags.
const GC_TRANSPARENT_COLOR_SET = 1 << 0

const GC_DISPOSAL_METHOD_MASK = 7 << 2

export const DISPOSAL_NONE = 0x01

export const DISPOSAL_BACKGROUND = 0x02

export const DISPOSAL_PREVIOUS = 0x03

const S_EXTENSION = 0x21

const S_IMAGE_DESCRIPTOR = 0x2C

const S_TRAILER = 0x3B

const E_TEXT = 0x01

const E_GRAPHIC_CONTROL = 0xF9

const E_COMMENT = 0xFE

const E_APPLICATION = 0xFF

function read_full(r: io::Reader, b: [byte]) -> Error {
    let (_, mutable err) = io::read_full(r, b)
    if err == io::eof {
        err = io::err_unexpected_eof
    }
    return err
}

function read_byte(r: io::ByteReader) -> (byte, Error) {
    let (b, mutable err) = r.read_byte()
    if err == io::eof {
        err = io::err_unexpected_eof
    }
    return (b, err)
}

// Decoder is the type used to decode a GIF file.
struct Decoder {
    r: Reader,
    vers: string,
    width: integer,
    height: integer,
    loop_count: integer,
    delay_time: integer,
    background_index: byte,
    disposal_method: byte,
    image_fields: byte,
    transparent_index: byte,
    has_transparent_index: boolean,
    global_color_table: color::Palette,
    delay: [integer],
    disposal: [byte],
    image: [&image::Paletted],
    tmp: [byte; 1024],
}

// BlockReader parses the block structure of GIF image data, which comprises
// (n, (n bytes)) blocks, with 1 <= n <= 255. It is the reader given to the
// LZW decoder, which is thus immune to the blocking. After the LZW decoder
// completes, there will be a 0-byte block remaining (0, ()), which is
// consumed when checking that the blockReader is exhausted.
// To avoid the allocation of a bufio.Reader for the lzw Reader, blockReader
// implements io.ByteReader and buffers blocks into the decoder's "tmp" buffer.
struct BlockReader {
    d: &Decoder,
    i: uint8,
    j: uint8,
    err: Error,
}

function (mutable b: &BlockReader).fill() {
    if b.err != nil {
        return
    }
    (b.j, b.err) = read_byte(b.d.r)
    if b.j == 0 and b.err == nil {
        b.err = io::eof
    }
    if b.err != nil {
        return
    }
    b.i = 0
    b.err = read_full(b.d.r, b.d.tmp[..<b.j])
    if b.err != nil {
        b.j = 0
    }
}

export function (mutable b: &BlockReader).read_byte() -> (byte, Error) {
    if b.i == b.j {
        b.fill()
        if b.err != nil {
            return (0, b.err)
        }
    }
    let c = b.d.tmp[b.i]
    b.i += 1
    return (c, nil)
}

// blockReader must implement io.Reader, but its Read shouldn't ever actually
// be called in practice. The compress/lzw package will only call `BlockReader.read_byte`.
export function (mutable b: &BlockReader).read(p: [byte]) -> (integer, Error) {
    if p.length() == 0 or b.err != nil {
        return (0, b.err)
    }
    if b.i == b.j {
        b.fill()
        if b.err != nil {
            return (0, b.err)
        }
    }
    let n = p.copy_from(b.d.tmp[b.i..<b.j])
    b.i += n as uint8
    return (n, nil)
}

// BlockReader.close primarily detects whether or not a block terminator was encountered
// after reading a sequence of data sub-blocks. It allows at most one trailing
// sub-block worth of data. I.e., if some number of bytes exist in one sub-block
// following the end of LZW data, the very next sub-block must be the block
// terminator. If the very end of LZW data happened to fill one sub-block, at
// most one more sub-block of length 1 may exist before the block-terminator.
// These accommodations allow us to support GIFs created by less strict encoders.
// See https://golang.org/issue/16146.
function (mutable b: &BlockReader).close() -> Error {
    if b.err == io::eof {
        return nil
    } else if b.err != nil {
        return b.err
    }
    if b.i == b.j {
        b.fill()
        if b.err == io::eof {
            return nil
        } else if b.err != nil {
            return b.err
        } else if b.j > 1 {
            return err_too_much
        }
    }
    b.fill()
    if b.err == io::eof {
        return nil
    } else if b.err != nil {
        return b.err
    }
    return err_too_much
}

// Decoder.decode reads a GIF image from r and stores the result in d.
function (mutable d: &Decoder).decode(r: io::Reader, config_only: boolean, keep_all_frames: boolean) -> Error {
    {
        let (rr, ok) = try_as<Reader>(r)
        if ok {
            d.r = rr
        } else {
            d.r = bufio::new_reader(r)
        }
    }
    d.loop_count = -1
    let err = d.read_header_and_screen_descriptor()
    if err != nil {
        return err
    }
    if config_only {
        return nil
    }
    loop {
        let (c, mutable err) = read_byte(d.r)
        if err != nil {
            return fmt::errorf("gif: reading frames: %v", err)
        }
        when c is {
            S_EXTENSION => {
                {
                    err = d.read_extension()
                    if err != nil {
                        return err
                    }
                }
            }
            S_IMAGE_DESCRIPTOR => {
                {
                    err = d.read_image_descriptor(keep_all_frames)
                    if err != nil {
                        return err
                    }
                }
                if not keep_all_frames and d.image.length() == 1 {
                    return nil
                }
            }
            S_TRAILER => {
                if d.image.length() == 0 {
                    return fmt::errorf("gif: missing image data")
                }
                return nil
            }
            _ => {
                return fmt::errorf("gif: unknown block type: 0x%.2x", c)
            }
        }
    }
}

function (mutable d: &Decoder).read_header_and_screen_descriptor() -> Error {
    let mutable err = read_full(d.r, d.tmp[..<13])
    if err != nil {
        return fmt::errorf("gif: reading header: %v", err)
    }
    d.vers = d.tmp[..<6] as string
    if d.vers != "GIF87a" and d.vers != "GIF89a" {
        return fmt::errorf("gif: can't recognize format %q", d.vers)
    }
    d.width = (d.tmp[6] as integer) + ((d.tmp[7] as integer) << 8)
    d.height = (d.tmp[8] as integer) + ((d.tmp[9] as integer) << 8)
    {
        let fields = d.tmp[10]
        if fields & F_COLOR_TABLE != 0 {
            d.background_index = d.tmp[11]
            {
                (d.global_color_table, err) = d.read_color_table(fields)
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

function (d: &Decoder).read_color_table(fields: byte) -> (color::Palette, Error) {
    let n = 1 << (1 + ((fields & F_COLOR_TABLE_BITS_MASK) as uint))
    let err = read_full(d.r, d.tmp[..<3 * n])
    if err != nil {
        return (nil, fmt::errorf("gif: reading color table: %s", err))
    }
    let mutable j = 0
    let mutable p = color::Palette::with_length(n)
    for i in 0..<p.length() {
        p[i] = color::RGBA { r: d.tmp[j + 0], g: d.tmp[j + 1], b: d.tmp[j + 2], a: 0xFF }
        j += 3
    }
    return (p, nil)
}

function (mutable d: &Decoder).read_extension() -> Error {
    let (extension, err) = read_byte(d.r)
    if err != nil {
        return fmt::errorf("gif: reading extension: %v", err)
    }
    let mutable size = 0
    when extension is {
        E_TEXT => {
            size = 13
        }
        E_GRAPHIC_CONTROL => {
            return d.read_graphic_control()
        }
        E_COMMENT => {
        }
        E_APPLICATION => {
            let (b, err) = read_byte(d.r)
            if err != nil {
                return fmt::errorf("gif: reading extension: %v", err)
            }
            size = b as integer
        }
        _ => {
            return fmt::errorf("gif: unknown extension 0x%.2x", extension)
        }
    }
    if size > 0 {
        {
            let err = read_full(d.r, d.tmp[..<size])
            if err != nil {
                return fmt::errorf("gif: reading extension: %v", err)
            }
        }
    }
    if extension == E_APPLICATION and d.tmp[..<size] as string == "NETSCAPE2.0" {
        let (n, err) = d.read_block()
        if err != nil {
            return fmt::errorf("gif: reading extension: %v", err)
        }
        if n == 0 {
            return nil
        }
        if n == 3 and d.tmp[0] == 1 {
            d.loop_count = (d.tmp[1] as integer) | ((d.tmp[2] as integer) << 8)
        }
    }
    loop {
        let (n, err) = d.read_block()
        if err != nil {
            return fmt::errorf("gif: reading extension: %v", err)
        }
        if n == 0 {
            return nil
        }
    }
}

function (mutable d: &Decoder).read_graphic_control() -> Error {
    {
        let err = read_full(d.r, d.tmp[..<6])
        if err != nil {
            return fmt::errorf("gif: can't read graphic control: %s", err)
        }
    }
    if d.tmp[0] != 4 {
        return fmt::errorf("gif: invalid graphic control extension block size: %d", d.tmp[0])
    }
    let flags = d.tmp[1]
    d.disposal_method = (flags & GC_DISPOSAL_METHOD_MASK) >> 2
    d.delay_time = (d.tmp[2] as integer) | ((d.tmp[3] as integer) << 8)
    if flags & GC_TRANSPARENT_COLOR_SET != 0 {
        d.transparent_index = d.tmp[4]
        d.has_transparent_index = true
    }
    if d.tmp[5] != 0 {
        return fmt::errorf("gif: invalid graphic control extension block terminator: %d", d.tmp[5])
    }
    return nil
}

function (mutable d: &Decoder).read_image_descriptor(keep_all_frames: boolean) -> Error {
    let (mutable m, mutable err) = d.new_image_from_descriptor()
    if err != nil {
        return err
    }
    let use_local_color_table = d.image_fields & F_COLOR_TABLE != 0
    if use_local_color_table {
        (m.palette, err) = d.read_color_table(d.image_fields)
        if err != nil {
            return err
        }
    } else {
        if d.global_color_table == nil {
            return errors::new("gif: no color table")
        }
        m.palette = d.global_color_table
    }
    if d.has_transparent_index {
        if not use_local_color_table {
            m.palette = (nil as color::Palette).extend(d.global_color_table)
        }
        {
            let ti = d.transparent_index as integer
            if ti < m.palette.length() {
                m.palette[ti] = color::RGBA {}
            } else {
                let mutable p = color::Palette::with_length(ti + 1)
                p.copy_from(m.palette)
                {
                    let mutable i = m.palette.length()
                    while i < p.length() {
                        p[i] = color::RGBA {}
                        i += 1
                    }
                }
                m.palette = p
            }
        }
    }
    let mutable lit_width: byte = 0
    (lit_width, err) = read_byte(d.r)
    if err != nil {
        return fmt::errorf("gif: reading image data: %v", err)
    }
    if lit_width < 2 or lit_width > 8 {
        return fmt::errorf("gif: pixel size in decode out of range: %d", lit_width)
    }
    let mutable br = &BlockReader { d: d }
    let lzwr = lzw::new_reader(br, lzw::LSB, lit_width as integer)
    defer lzwr.close()
    {
        err = read_full(lzwr, m.pix)
        if err != nil {
            if err != io::err_unexpected_eof {
                return fmt::errorf("gif: reading image data: %v", err)
            }
            return err_not_enough
        }
    }
    {
        let (n, err) = lzwr.read(d.tmp[256..<257])
        if n != 0 or (err != io::eof and err != io::err_unexpected_eof) {
            if err != nil {
                return fmt::errorf("gif: reading image data: %v", err)
            }
            return err_too_much
        }
    }
    {
        let err = br.close()
        if err == err_too_much {
            return err_too_much
        } else if err != nil {
            return fmt::errorf("gif: reading image data: %v", err)
        }
    }
    if m.palette.length() < 256 {
        for pixel in m.pix {
            if pixel as integer >= m.palette.length() {
                return err_bad_pixel
            }
        }
    }
    if d.image_fields & F_INTERLACE != 0 {
        uninterlace(m)
    }
    if keep_all_frames or d.image.length() == 0 {
        d.image = d.image.appending(m)
        d.delay = d.delay.appending(d.delay_time)
        d.disposal = d.disposal.appending(d.disposal_method)
    }
    d.delay_time = 0
    d.has_transparent_index = false
    return nil
}

function (mutable d: &Decoder).new_image_from_descriptor() -> (&image::Paletted, Error) {
    {
        let err = read_full(d.r, d.tmp[..<9])
        if err != nil {
            return (nil, fmt::errorf("gif: can't read image descriptor: %s", err))
        }
    }
    let left = (d.tmp[0] as integer) + ((d.tmp[1] as integer) << 8)
    let top = (d.tmp[2] as integer) + ((d.tmp[3] as integer) << 8)
    let width = (d.tmp[4] as integer) + ((d.tmp[5] as integer) << 8)
    let height = (d.tmp[6] as integer) + ((d.tmp[7] as integer) << 8)
    d.image_fields = d.tmp[8]
    if left + width > d.width or top + height > d.height {
        return (nil, errors::new("gif: frame bounds larger than image bounds"))
    }
    return (image::new_paletted(image::Rectangle { min: image::Point { x: left, y: top }, max: image::Point { x: left + width, y: top + height } }, nil), nil)
}

function (d: &Decoder).read_block() -> (integer, Error) {
    let (n, err) = read_byte(d.r)
    if n == 0 or err != nil {
        return (0, err)
    }
    {
        let err = read_full(d.r, d.tmp[..<n])
        if err != nil {
            return (0, err)
        }
    }
    return (n as integer, nil)
}

// InterlaceScan defines the ordering for a pass of the interlace algorithm.
struct InterlaceScan {
    skip: integer,
    start: integer,
}

// interlacing represents the set of scans in an interlaced GIF image.
let interlacing: [InterlaceScan] = [InterlaceScan { skip: 8, start: 0 }, InterlaceScan { skip: 8, start: 4 }, InterlaceScan { skip: 4, start: 2 }, InterlaceScan { skip: 2, start: 1 }]

// uninterlace rearranges the pixels in m to account for interlaced input.
function uninterlace(mutable m: &image::Paletted) {
    let mutable n_pix: [uint8] = nil
    let dx = m.bounds().dx()
    let dy = m.bounds().dy()
    n_pix = ([uint8])::with_length(dx * dy)
    let mutable offset = 0
    for pass in interlacing {
        let mutable n_offset = pass.start * dx
        {
            let mutable y = pass.start
            while y < dy {
                n_pix[n_offset..<n_offset + dx].copy_from(m.pix[offset..<offset + dx])
                offset += dx
                n_offset += dx * pass.skip
                y += pass.skip
            }
        }
    }
    m.pix = n_pix
}

// decode reads a GIF image from r and returns the first embedded
// image as an `image::Image`.
// When decoding images from untrusted sources, it is safest to
// first call DecodeConfig and check the image size so
// that unexpectedly large memory allocations may be safely
// avoided.
export function decode(r: io::Reader) -> (image::Image, Error) {
    let mutable d = Decoder {}
    {
        let err = d.decode(r, false, false)
        if err != nil {
            return (nil, err)
        }
    }
    return (d.image[0], nil)
}

// GIF represents the possibly multiple images stored in a GIF file.
export struct GIF {
    export image: [&image::Paletted],
    export delay: [integer],
    export loop_count: integer,
    export disposal: [byte],
    export config: image::Config,
    export background_index: byte,
}

// decode_all reads a GIF image from r and returns the sequential frames
// and timing information.
// Like `decode`, this allocates a paletted buffer per frame from width and
// height in the image descriptors. `decode_all` retains every decoded frame in
// memory. For untrusted input, call `decode_config` first to verify the
// logical screen size and reject inputs that would require excessive memory.
export function decode_all(r: io::Reader) -> (&GIF, Error) {
    let mutable d = Decoder {}
    {
        let err = d.decode(r, false, true)
        if err != nil {
            return (nil, err)
        }
    }
    let gif = &GIF {
        image: d.image,
        loop_count: d.loop_count,
        delay: d.delay,
        disposal: d.disposal,
        config: image::Config { color_model: d.global_color_table, width: d.width, height: d.height },
        background_index: d.background_index,
    }
    return (gif, nil)
}

// decode_config returns the global color model and dimensions of a GIF image
// without decoding the entire image.
// It reads the logical screen descriptor and global color table only; it does
// not allocate pixel buffers for frames. Use it to check width and height
// before calling `decode` or `decode_all`.
export function decode_config(r: io::Reader) -> (image::Config, Error) {
    let mutable d = Decoder {}
    {
        let err = d.decode(r, true, false)
        if err != nil {
            return (image::Config {}, err)
        }
    }
    return (image::Config { color_model: d.global_color_table, width: d.width, height: d.height }, nil)
}

function init() {
    image::register_format("gif", "GIF8?a", decode, decode_config)
}
