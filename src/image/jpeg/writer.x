// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/jpeg/writer.go
module jpeg

import bufio
import errors
import image
import image.color
import io

// div returns a/b rounded to the nearest integer, instead of rounded to zero.
function div(a: int32, b: int32) -> int32 {
    if a >= 0 {
        return (a + (b >> 1)) / b
    }
    return -((-a + (b >> 1)) / b)
}

// bit_count counts the number of bits needed to hold an integer.
let bit_count = ([byte; 256]) { 0, 1, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8 }

type QuantIndex = integer

const QUANT_INDEX_LUMINANCE: QuantIndex = 0

const QUANT_INDEX_CHROMINANCE: QuantIndex = 1

const N_QUANT_INDEX: QuantIndex = 2

// unscaled_quant are the unscaled quantization tables in zig-zag order. Each
// encoder copies and scales the tables according to its quality parameter.
// The values are derived from section K.1 of the spec, after converting from
// natural to zig-zag order.
let unscaled_quant = ([[byte; BLOCK_SIZE]; N_QUANT_INDEX]) { ([byte; 64]) { 16, 11, 12, 14, 12, 10, 16, 14, 13, 14, 18, 17, 16, 19, 24, 40, 26, 24, 22, 22, 24, 49, 35, 37, 29, 40, 58, 51, 61, 60, 57, 51, 56, 55, 64, 72, 92, 78, 64, 68, 87, 69, 55, 56, 80, 109, 81, 87, 95, 98, 103, 104, 103, 62, 77, 113, 121, 112, 100, 120, 92, 101, 103, 99 }, ([byte; 64]) { 17, 18, 18, 24, 21, 24, 47, 26, 26, 47, 99, 66, 56, 66, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99 } }

type HuffIndex = integer

const HUFF_INDEX_LUMINANCE_DC: HuffIndex = 0

const HUFF_INDEX_LUMINANCE_AC: HuffIndex = 1

const HUFF_INDEX_CHROMINANCE_DC: HuffIndex = 2

const HUFF_INDEX_CHROMINANCE_AC: HuffIndex = 3

const N_HUFF_INDEX: HuffIndex = 4

// HuffmanSpec specifies a Huffman encoding.
struct HuffmanSpec {
    count: [byte; 16],
    value: [byte],
}

// the_huffman_spec is the Huffman encoding specifications.
// This encoder uses the same Huffman encoding for all images. It is also the
// same Huffman encoding used by section K.3 of the spec.
// The DC tables have 12 decoded values, called categories.
// The AC tables have 162 decoded values: bytes that pack a 4-bit Run and a
// 4-bit Size. There are 16 valid Runs and 10 valid Sizes, plus two special R|S
// cases: 0|0 (meaning EOB) and F|0 (meaning ZRL).
let the_huffman_spec = ([HuffmanSpec; N_HUFF_INDEX]) { HuffmanSpec { count: ([byte; 16]) { 0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0 }, value: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] }, HuffmanSpec { count: ([byte; 16]) { 0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 125 }, value: [
    0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, 0x21, 0x31, 0x41, 0x06, 0x13, 0x51, 0x61,
    0x07, 0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xa1, 0x08, 0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52,
    0xd1, 0xf0, 0x24, 0x33, 0x62, 0x72, 0x82, 0x09, 0x0a, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x25,
    0x26, 0x27, 0x28, 0x29, 0x2a, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44, 0x45,
    0x46, 0x47, 0x48, 0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x63, 0x64,
    0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x83,
    0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99,
    0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6,
    0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3,
    0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe1, 0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8,
    0xe9, 0xea, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa
] }, HuffmanSpec { count: ([byte; 16]) { 0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0 }, value: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] }, HuffmanSpec { count: ([byte; 16]) { 0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 119 }, value: [
    0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, 0x31, 0x06, 0x12, 0x41, 0x51, 0x07, 0x61,
    0x71, 0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91, 0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33,
    0x52, 0xf0, 0x15, 0x62, 0x72, 0xd1, 0x0a, 0x16, 0x24, 0x34, 0xe1, 0x25, 0xf1, 0x17, 0x18,
    0x19, 0x1a, 0x26, 0x27, 0x28, 0x29, 0x2a, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44,
    0x45, 0x46, 0x47, 0x48, 0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x63,
    0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a,
    0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97,
    0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4,
    0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca,
    0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7,
    0xe8, 0xe9, 0xea, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa
] } }

// HuffmanLUT is a compiled look-up table representation of a huffmanSpec.
// Each value maps to a uint32 of which the 8 most significant bits hold the
// codeword size in bits and the 24 least significant bits hold the codeword.
// The maximum codeword size is 16 bits.
type HuffmanLUT = [uint32]

function (mutable h: &HuffmanLUT).init(s: HuffmanSpec) {
    let mutable max_value = 0
    for v in s.value {
        if v as integer > max_value {
            max_value = v as integer
        }
    }
    *h = ([uint32])::with_length(max_value + 1)
    let mutable code = 0 as uint32
    let mutable k = 0
    {
        let mutable i = 0
        while i < s.count.length() {
            let n_bits = ((i + 1) as uint32) << 24
            {
                let mutable j = 0 as uint8
                while j < s.count[i] {
                    (*h)[s.value[k]] = n_bits | code
                    code += 1
                    k += 1
                    j += 1
                }
            }
            code <<= 1
            i += 1
        }
    }
}

// the_huffman_lut are compiled representations of theHuffmanSpec.
let mutable the_huffman_lut: [HuffmanLUT; 4]

function init() {
    for (i, s) in the_huffman_spec {
        the_huffman_lut[i].init(s)
    }
}

// Writer is a buffered writer.
interface Writer extends io::Writer, io::ByteWriter {
    function flush() -> Error
}

// Encoder encodes an image to the JPEG format.
struct Encoder {
    w: Writer,
    err: Error,
    buf: [byte; 16],
    bits: uint32,
    n_bits: uint32,
    quant: [[byte; BLOCK_SIZE]; N_QUANT_INDEX],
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

// Encoder.emit emits the least significant nBits bits of bits to the bit-stream.
// The precondition is bits < 1<<nBits && nBits <= 16.
function (mutable e: &Encoder).emit(mutable bits: uint32, mutable n_bits: uint32) {
    n_bits += e.n_bits
    bits <<= 32 - n_bits
    bits |= e.bits
    while n_bits >= 8 {
        let b = (bits >> 24) as uint8
        e.write_byte(b)
        if b == 0xff {
            e.write_byte(0x00)
        }
        bits <<= 8
        n_bits -= 8
    }
    (e.bits, e.n_bits) = (bits, n_bits)
}

// Encoder.emit_huff emits the given value with the given Huffman encoder.
function (mutable e: &Encoder).emit_huff(h: HuffIndex, value: int32) {
    let x = the_huffman_lut[h][value]
    e.emit(x & ((1 << 24) - 1), x >> 24)
}

// Encoder.emit_huff_rle emits a run of runLength copies of value encoded with the given
// Huffman encoder.
function (mutable e: &Encoder).emit_huff_rle(h: HuffIndex, run_length: int32, value: int32) {
    let mutable a = value
    let mutable b = value
    if a < 0 {
        (a, b) = (-value, value - 1)
    }
    let mutable n_bits: uint32 = 0
    if a < 0x100 {
        n_bits = bit_count[a] as uint32
    } else {
        n_bits = 8 + (bit_count[a >> 8] as uint32)
    }
    e.emit_huff(h, (run_length << 4) | (n_bits as int32))
    if n_bits > 0 {
        e.emit((b as uint32) & ((1 << n_bits) - 1), n_bits)
    }
}

// Encoder.write_marker_header writes the header for a marker with the given length.
function (mutable e: &Encoder).write_marker_header(marker: uint8, markerlen: integer) {
    e.buf[0] = 0xff
    e.buf[1] = marker
    e.buf[2] = (markerlen >> 8) as uint8
    e.buf[3] = (markerlen & 0xff) as uint8
    e.write(e.buf[..<4])
}

// Encoder.write_dqt writes the Define Quantization Table marker.
function (mutable e: &Encoder).write_dqt() {
    const MARKERLEN = 2 + (N_QUANT_INDEX as integer) * (1 + BLOCK_SIZE)
    e.write_marker_header(DQT_MARKER, MARKERLEN)
    for i in 0..<e.quant.length() {
        e.write_byte(i as uint8)
        e.write(e.quant[i][..])
    }
}

// Encoder.write_sof0 writes the Start Of Frame (Baseline Sequential) marker.
function (mutable e: &Encoder).write_sof0(size: image::Point, n_component: integer) {
    let markerlen = 8 + 3 * n_component
    e.write_marker_header(SOF0_MARKER, markerlen)
    e.buf[0] = 8
    e.buf[1] = (size.y >> 8) as uint8
    e.buf[2] = (size.y & 0xff) as uint8
    e.buf[3] = (size.x >> 8) as uint8
    e.buf[4] = (size.x & 0xff) as uint8
    e.buf[5] = n_component as uint8
    if n_component == 1 {
        e.buf[6] = 1
        e.buf[7] = 0x11
        e.buf[8] = 0x00
    } else {
        {
            let mutable i = 0
            while i < n_component {
                e.buf[3 * i + 6] = (i + 1) as uint8
                e.buf[3 * i + 7] = "\x22\x11\x11"[i]
                e.buf[3 * i + 8] = "\x00\x01\x01"[i]
                i += 1
            }
        }
    }
    e.write(e.buf[..<3 * (n_component - 1) + 9])
}

// Encoder.write_dht writes the Define Huffman Table marker.
function (mutable e: &Encoder).write_dht(n_component: integer) {
    let mutable markerlen = 2
    let mutable specs = the_huffman_spec[..]
    if n_component == 1 {
        specs = specs[..<2]
    }
    for s in specs {
        markerlen += 1 + 16 + s.value.length()
    }
    e.write_marker_header(DHT_MARKER, markerlen)
    for (i, s) in specs {
        e.write_byte("\x00\x10\x01\x11"[i])
        e.write(s.count[..])
        e.write(s.value)
    }
}

// Encoder.write_block writes a block of pixel data using the given quantization table,
// returning the post-quantized DC value of the DCT-transformed block. b is in
// natural (not zig-zag) order.
function (mutable e: &Encoder).write_block(b: &Block, q: QuantIndex, prev_dc: int32) -> int32 {
    fdct(b)
    let dc = div(b[0], 8 * (e.quant[q][0] as int32))
    e.emit_huff_rle((2 * q + 0) as HuffIndex, 0, dc - prev_dc)
    let h = (2 * q + 1) as HuffIndex
    let mutable run_length = 0 as int32
    {
        let mutable zig = 1
        while zig < BLOCK_SIZE {
            let ac = div(b[unzig[zig]], 8 * (e.quant[q][zig] as int32))
            if ac == 0 {
                run_length += 1
            } else {
                while run_length > 15 {
                    e.emit_huff(h, 0xf0)
                    run_length -= 16
                }
                e.emit_huff_rle(h, run_length, ac)
                run_length = 0
            }
            zig += 1
        }
    }
    if run_length > 0 {
        e.emit_huff(h, 0x00)
    }
    return dc
}

// to_y_cb_cr converts the 8x8 region of m whose top-left corner is p to its
// YCbCr values.
function to_y_cb_cr(m: image::Image, p: image::Point, mutable y_block: &Block, mutable cb_block: &Block, mutable cr_block: &Block) {
    let b = m.bounds()
    let xmax = b.max.x - 1
    let ymax = b.max.y - 1
    {
        let mutable j = 0
        while j < 8 {
            {
                let mutable i = 0
                while i < 8 {
                    let (r, g, b, _) = m.at(min(p.x + i, xmax), min(p.y + j, ymax)).rgba()
                    let (yy, cb, cr) = color::rgb_to_y_cb_cr((r >> 8) as uint8, (g >> 8) as uint8, (b >> 8) as uint8)
                    y_block[8 * j + i] = yy as int32
                    cb_block[8 * j + i] = cb as int32
                    cr_block[8 * j + i] = cr as int32
                    i += 1
                }
            }
            j += 1
        }
    }
}

// gray_to_y stores the 8x8 region of m whose top-left corner is p in yBlock.
function gray_to_y(mutable m: &image::Gray, p: image::Point, mutable y_block: &Block) {
    let b = m.bounds()
    let xmax = b.max.x - 1
    let ymax = b.max.y - 1
    let pix = m.pix
    {
        let mutable j = 0
        while j < 8 {
            {
                let mutable i = 0
                while i < 8 {
                    let idx = m.pix_offset(min(p.x + i, xmax), min(p.y + j, ymax))
                    y_block[8 * j + i] = pix[idx] as int32
                    i += 1
                }
            }
            j += 1
        }
    }
}

// rgba_to_y_cb_cr is a specialized version of toYCbCr for image.RGBA images.
function rgba_to_y_cb_cr(mutable m: &image::RGBA, p: image::Point, mutable y_block: &Block, mutable cb_block: &Block, mutable cr_block: &Block) {
    let b = m.bounds()
    let xmax = b.max.x - 1
    let ymax = b.max.y - 1
    {
        let mutable j = 0
        while j < 8 {
            let mutable sj = p.y + j
            if sj > ymax {
                sj = ymax
            }
            let offset = (sj - b.min.y) * m.stride - b.min.x * 4
            {
                let mutable i = 0
                while i < 8 {
                    let mutable sx = p.x + i
                    if sx > xmax {
                        sx = xmax
                    }
                    let pix = m.pix[offset + sx * 4..]
                    let (yy, cb, cr) = color::rgb_to_y_cb_cr(pix[0], pix[1], pix[2])
                    y_block[8 * j + i] = yy as int32
                    cb_block[8 * j + i] = cb as int32
                    cr_block[8 * j + i] = cr as int32
                    i += 1
                }
            }
            j += 1
        }
    }
}

// y_cb_cr_to_y_cb_cr is a specialized version of toYCbCr for image.YCbCr images.
function y_cb_cr_to_y_cb_cr(mutable m: &image::YCbCr, p: image::Point, mutable y_block: &Block, mutable cb_block: &Block, mutable cr_block: &Block) {
    let b = m.bounds()
    let xmax = b.max.x - 1
    let ymax = b.max.y - 1
    {
        let mutable j = 0
        while j < 8 {
            let mutable sy = p.y + j
            if sy > ymax {
                sy = ymax
            }
            {
                let mutable i = 0
                while i < 8 {
                    let mutable sx = p.x + i
                    if sx > xmax {
                        sx = xmax
                    }
                    let yi = m.y_offset(sx, sy)
                    let ci = m.c_offset(sx, sy)
                    y_block[8 * j + i] = m.y[yi] as int32
                    cb_block[8 * j + i] = m.cb[ci] as int32
                    cr_block[8 * j + i] = m.cr[ci] as int32
                    i += 1
                }
            }
            j += 1
        }
    }
}

// scale scales the 16x16 region represented by the 4 src blocks to the 8x8
// dst block.
function scale(mutable dst: &Block, src: &[Block; 4]) {
    {
        let mutable i = 0
        while i < 4 {
            let dst_off = ((i & 2) << 4) | ((i & 1) << 2)
            {
                let mutable y = 0
                while y < 4 {
                    {
                        let mutable x = 0
                        while x < 4 {
                            let j = 16 * y + 2 * x
                            let sum = src[i][j] + src[i][j + 1] + src[i][j + 8] + src[i][j + 9]
                            dst[8 * y + x + dst_off] = (sum + 2) >> 2
                            x += 1
                        }
                    }
                    y += 1
                }
            }
            i += 1
        }
    }
}

// sos_header_y is the SOS marker "\xff\xda" followed by 8 bytes:
// - the marker length "\x00\x08",
// - the number of components "\x01",
// - component 1 uses DC table 0 and AC table 0 "\x01\x00",
// - the bytes "\x00\x3f\x00". Section B.2.3 of the spec says that for
// sequential DCTs, those bytes (8-bit Ss, 8-bit Se, 4-bit Ah, 4-bit Al)
// should be 0x00, 0x3f, 0x00<<4 | 0x00.
let sos_header_y: [byte] = [0xff, 0xda, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3f, 0x00]

// sos_header_y_cb_cr is the SOS marker "\xff\xda" followed by 12 bytes:
// - the marker length "\x00\x0c",
// - the number of components "\x03",
// - component 1 uses DC table 0 and AC table 0 "\x01\x00",
// - component 2 uses DC table 1 and AC table 1 "\x02\x11",
// - component 3 uses DC table 1 and AC table 1 "\x03\x11",
// - the bytes "\x00\x3f\x00". Section B.2.3 of the spec says that for
// sequential DCTs, those bytes (8-bit Ss, 8-bit Se, 4-bit Ah, 4-bit Al)
// should be 0x00, 0x3f, 0x00<<4 | 0x00.
let sos_header_y_cb_cr: [byte] = [0xff, 0xda, 0x00, 0x0c, 0x03, 0x01, 0x00, 0x02, 0x11, 0x03, 0x11, 0x00, 0x3f, 0x00]

// Encoder.write_sos writes the StartOfScan marker.
function (mutable e: &Encoder).write_sos(m: image::Image) {
    when m is {
        &image::Gray => {
            e.write(sos_header_y)
        }
        _ => {
            e.write(sos_header_y_cb_cr)
        }
    }
    let mutable b: Block = Block::zero()
    let mutable cb: [Block; 4] = ([Block; 4])::zero()
    let mutable cr: [Block; 4] = ([Block; 4])::zero()
    let mutable prev_dcy: int32 = 0
    let mutable prev_dc_cb: int32 = 0
    let mutable prev_dc_cr: int32 = 0
    let bounds = m.bounds()
    {
        let m = m
        when m is {
            &image::Gray as m => {
                {
                    let mutable y = bounds.min.y
                    while y < bounds.max.y {
                        {
                            let mutable x = bounds.min.x
                            while x < bounds.max.x {
                                let p = image::pt(x, y)
                                gray_to_y(m, p, &b)
                                prev_dcy = e.write_block(&b, 0, prev_dcy)
                                x += 8
                            }
                        }
                        y += 8
                    }
                }
            }
            _ => {
                let (rgba, _) = try_as<&image::RGBA>(m)
                let (ycbcr, _) = try_as<&image::YCbCr>(m)
                {
                    let mutable y = bounds.min.y
                    while y < bounds.max.y {
                        {
                            let mutable x = bounds.min.x
                            while x < bounds.max.x {
                                {
                                    let mutable i = 0
                                    while i < 4 {
                                        let x_off = (i & 1) * 8
                                        let y_off = (i & 2) * 4
                                        let p = image::pt(x + x_off, y + y_off)
                                        if rgba != nil {
                                            rgba_to_y_cb_cr(rgba, p, &b, &cb[i], &cr[i])
                                        } else if ycbcr != nil {
                                            y_cb_cr_to_y_cb_cr(ycbcr, p, &b, &cb[i], &cr[i])
                                        } else {
                                            to_y_cb_cr(m, p, &b, &cb[i], &cr[i])
                                        }
                                        prev_dcy = e.write_block(&b, 0, prev_dcy)
                                        i += 1
                                    }
                                }
                                scale(&b, &cb)
                                prev_dc_cb = e.write_block(&b, 1, prev_dc_cb)
                                scale(&b, &cr)
                                prev_dc_cr = e.write_block(&b, 1, prev_dc_cr)
                                x += 16
                            }
                        }
                        y += 16
                    }
                }
            }
        }
    }
    e.emit(0x7f, 7)
}

// DEFAULT_QUALITY is the default quality encoding parameter.
export const DEFAULT_QUALITY = 75

// Options are the encoding parameters.
// Quality ranges from 1 to 100 inclusive, higher is better.
export struct Options {
    export quality: integer,
}

// encode writes the Image m to w in JPEG 4:2:0 baseline format with the given
// options. Default parameters are used if a nil *`Options` is passed.
export function encode(w: io::Writer, m: image::Image, o: &Options) -> Error {
    let b = m.bounds()
    if b.dx() >= 1 << 16 or b.dy() >= 1 << 16 {
        return errors::new("jpeg: image is too large to encode")
    }
    let mutable e = Encoder {}
    {
        let (ww, ok) = try_as<Writer>(w)
        if ok {
            e.w = ww
        } else {
            e.w = bufio::new_writer(w)
        }
    }
    let mutable quality = DEFAULT_QUALITY
    if o != nil {
        quality = o.quality
        if quality < 1 {
            quality = 1
        } else if quality > 100 {
            quality = 100
        }
    }
    let mutable scale: integer = 0
    if quality < 50 {
        scale = 5000 / quality
    } else {
        scale = 200 - quality * 2
    }
    for i in 0..<e.quant.length() {
        for j in 0..<e.quant[i].length() {
            let mutable x = unscaled_quant[i][j] as integer
            x = (x * scale + 50) / 100
            if x < 1 {
                x = 1
            } else if x > 255 {
                x = 255
            }
            e.quant[i][j] = x as uint8
        }
    }
    let mutable n_component = 3
    when m is {
        &image::Gray => {
            n_component = 1
        }
    }
    e.buf[0] = 0xff
    e.buf[1] = 0xd8
    e.write(e.buf[..<2])
    e.write_dqt()
    e.write_sof0(b.size(), n_component)
    e.write_dht(n_component)
    e.write_sos(m)
    e.buf[0] = 0xff
    e.buf[1] = 0xd9
    e.write(e.buf[..<2])
    e.flush()
    return e.err
}
