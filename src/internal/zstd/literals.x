// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/literals.go
module zstd

import encoding.binary

// Reader.read_literals reads and decompresses the literals from data at off.
// The literals are appended to outbuf, which is returned.
// Also returns the new input offset. RFC 3.1.1.3.1.
function (mutable r: &Reader).read_literals(data: Block, mutable off: integer, outbuf: [byte]) -> (integer, [byte], Error) {
    if off >= data.length() {
        return (0, nil, r.make_eof_error(off))
    }
    let hdr = data[off]
    off += 1
    if hdr & 3 == 0 or hdr & 3 == 1 {
        return r.read_raw_rle_literals(data, off, hdr, outbuf)
    } else {
        return r.read_huff_literals(data, off, hdr, outbuf)
    }
}

// Reader.read_raw_rle_literals reads and decompresses a Raw_Literals_Block or
// a RLE_Literals_Block. RFC 3.1.1.3.1.1.
function (mutable r: &Reader).read_raw_rle_literals(data: Block, mutable off: integer, hdr: byte, mutable outbuf: [byte]) -> (integer, [byte], Error) {
    let raw = hdr & 3 == 0
    let mutable regenerated_size: integer = 0
    when (hdr >> 2) & 3 is {
        0 | 2 => {
            regenerated_size = (hdr >> 3) as integer
        }
        1 => {
            if off >= data.length() {
                return (0, nil, r.make_eof_error(off))
            }
            regenerated_size = ((hdr >> 4) as integer) + ((data[off] as integer) << 4)
            off += 1
        }
        3 => {
            if off + 1 >= data.length() {
                return (0, nil, r.make_eof_error(off))
            }
            regenerated_size = ((hdr >> 4) as integer) + ((data[off] as integer) << 4) + ((data[off + 1] as integer) << 12)
            off += 2
        }
    }
    if regenerated_size > 128 << 10 {
        return (0, nil, r.make_error(off, "literal size too large"))
    }
    if raw {
        if off + regenerated_size > data.length() {
            return (0, nil, r.make_error(off, "raw literal size too large"))
        }
        outbuf = outbuf.extend(data[off..<off + regenerated_size])
        off += regenerated_size
    } else {
        if off >= data.length() {
            return (0, nil, r.make_error(off, "RLE literal missing"))
        }
        let rle = data[off]
        off += 1
        {
            let mutable i = 0
            while i < regenerated_size {
                outbuf = outbuf.appending(rle)
                i += 1
            }
        }
    }
    return (off, outbuf, nil)
}

// Reader.read_huff_literals reads and decompresses a Compressed_Literals_Block or
// a Treeless_Literals_Block. RFC 3.1.1.3.1.4.
function (mutable r: &Reader).read_huff_literals(data: Block, mutable off: integer, hdr: byte, mutable outbuf: [byte]) -> (integer, [byte], Error) {
    let mutable regenerated_size: integer = 0
    let mutable compressed_size: integer = 0
    let mutable streams: integer = 0
    when (hdr >> 2) & 3 is {
        0 | 1 => {
            if off + 1 >= data.length() {
                return (0, nil, r.make_eof_error(off))
            }
            regenerated_size = ((hdr as integer) >> 4) | (((data[off] as integer) & 0x3f) << 4)
            compressed_size = ((data[off] as integer) >> 6) | ((data[off + 1] as integer) << 2)
            off += 2
            if (hdr >> 2) & 3 == 0 {
                streams = 1
            } else {
                streams = 4
            }
        }
        2 => {
            if off + 2 >= data.length() {
                return (0, nil, r.make_eof_error(off))
            }
            regenerated_size = ((hdr as integer) >> 4) | ((data[off] as integer) << 4) | (((data[off + 1] as integer) & 3) << 12)
            compressed_size = ((data[off + 1] as integer) >> 2) | ((data[off + 2] as integer) << 6)
            off += 3
            streams = 4
        }
        3 => {
            if off + 3 >= data.length() {
                return (0, nil, r.make_eof_error(off))
            }
            regenerated_size = ((hdr as integer) >> 4) | ((data[off] as integer) << 4) | (((data[off + 1] as integer) & 0x3f) << 12)
            compressed_size = ((data[off + 1] as integer) >> 6) | ((data[off + 2] as integer) << 2) | ((data[off + 3] as integer) << 10)
            off += 4
            streams = 4
        }
    }
    if regenerated_size > 128 << 10 {
        return (0, nil, r.make_error(off, "literal size too large"))
    }
    let roff = off + compressed_size
    if roff > data.length() or roff < 0 {
        return (0, nil, r.make_eof_error(off))
    }
    let mutable total_streams_size = compressed_size
    if hdr & 3 == 2 {
        if r.huffman_table.length() < 1 << MAX_HUFFMAN_BITS {
            r.huffman_table = ([uint16])::with_length(1 << MAX_HUFFMAN_BITS)
        }
        let (huffman_table_bits, hoff, err) = r.read_huff(data, off, r.huffman_table)
        if err != nil {
            return (0, nil, err)
        }
        r.huffman_table_bits = huffman_table_bits
        if total_streams_size < hoff - off {
            return (0, nil, r.make_error(off, "Huffman table too big"))
        }
        total_streams_size -= hoff - off
        off = hoff
    } else {
        if r.huffman_table_bits == 0 {
            return (0, nil, r.make_error(off, "missing literals Huffman tree"))
        }
    }
    let mutable err: Error = nil
    if streams == 1 {
        (outbuf, err) = r.read_literals_one_stream(data, off, total_streams_size, regenerated_size, outbuf)
    } else {
        (outbuf, err) = r.read_literals_four_streams(data, off, total_streams_size, regenerated_size, outbuf)
    }
    if err != nil {
        return (0, nil, err)
    }
    return (roff, outbuf, nil)
}

// Reader.read_literals_one_stream reads a single stream of compressed literals.
function (mutable r: &Reader).read_literals_one_stream(data: Block, off: integer, compressed_size: integer, regenerated_size: integer, mutable outbuf: [byte]) -> ([byte], Error) {
    let (mutable rbr, err) = r.make_reverse_bit_reader(data, off + compressed_size - 1, off - 2)
    if err != nil {
        return (nil, err)
    }
    let huff_table = r.huffman_table
    let huff_bits = r.huffman_table_bits as uint32
    let huff_mask = ((1 as uint32) << huff_bits) - 1
    {
        let mutable i = 0
        while i < regenerated_size {
            if not rbr.fetch(huff_bits as uint8) {
                return (nil, rbr.make_error("literals Huffman stream out of bits"))
            }
            let mutable t: uint16 = 0
            let idx = (rbr.bits >> (rbr.cnt - huff_bits)) & huff_mask
            t = huff_table[idx]
            outbuf = outbuf.appending((t >> 8) as byte)
            rbr.cnt -= (t & 0xff) as uint32
            i += 1
        }
    }
    return (outbuf, nil)
}

// Reader.read_literals_four_streams reads four interleaved streams of
// compressed literals.
function (mutable r: &Reader).read_literals_four_streams(data: Block, mutable off: integer, total_streams_size: integer, regenerated_size: integer, mutable outbuf: [byte]) -> ([byte], Error) {
    if off + 5 >= data.length() {
        return (nil, r.make_eof_error(off))
    }
    if total_streams_size < 6 {
        return (nil, r.make_error(off, "total streams size too small for jump table"))
    }
    let regenerated_stream_size = (regenerated_size + 3) / 4
    if regenerated_size < regenerated_stream_size * 3 {
        return (nil, r.make_error(off, "regenerated size too small to decode streams"))
    }
    let stream_size1 = binary::little_endian.uint16(data[off..])
    let stream_size2 = binary::little_endian.uint16(data[off + 2..])
    let stream_size3 = binary::little_endian.uint16(data[off + 4..])
    off += 6
    let tot = (stream_size1 as uint64) + (stream_size2 as uint64) + (stream_size3 as uint64)
    if tot > (total_streams_size as uint64) - 6 {
        return (nil, r.make_eof_error(off))
    }
    let stream_size4 = (total_streams_size as uint32) - 6 - (tot as uint32)
    off -= 1
    let off1 = off + (stream_size1 as integer)
    let start1 = off + 1
    let off2 = off1 + (stream_size2 as integer)
    let start2 = off1 + 1
    let off3 = off2 + (stream_size3 as integer)
    let start3 = off2 + 1
    let off4 = off3 + (stream_size4 as integer)
    let start4 = off3 + 1
    let (mutable rbr1, mutable err) = r.make_reverse_bit_reader(data, off1, start1 - 2)
    if err != nil {
        return (nil, err)
    }
    let mutable rbr2 = ReverseBitReader {}
    (rbr2, err) = r.make_reverse_bit_reader(data, off2, start2 - 2)
    if err != nil {
        return (nil, err)
    }
    let mutable rbr3 = ReverseBitReader {}
    (rbr3, err) = r.make_reverse_bit_reader(data, off3, start3 - 2)
    if err != nil {
        return (nil, err)
    }
    let mutable rbr4 = ReverseBitReader {}
    (rbr4, err) = r.make_reverse_bit_reader(data, off4, start4 - 2)
    if err != nil {
        return (nil, err)
    }
    let mutable out1 = outbuf.length()
    let mutable out2 = out1 + regenerated_stream_size
    let mutable out3 = out2 + regenerated_stream_size
    let mutable out4 = out3 + regenerated_stream_size
    let regenerated_stream_size4 = regenerated_size - regenerated_stream_size * 3
    outbuf = outbuf.extend(([byte])::with_length(regenerated_size))
    let huff_table = r.huffman_table
    let huff_bits = r.huffman_table_bits as uint32
    let huff_mask = ((1 as uint32) << huff_bits) - 1
    {
        let mutable i = 0
        while i < regenerated_stream_size {
            let use4 = i < regenerated_stream_size4
            let fetch_huff = function(mutable rbr: &ReverseBitReader) -> (uint16, Error) {
                if not rbr.fetch(huff_bits as uint8) {
                    return (0, rbr.make_error("literals Huffman stream out of bits"))
                }
                let idx = (rbr.bits >> (rbr.cnt - huff_bits)) & huff_mask
                return (huff_table[idx], nil)
            }
            let (t1, mutable err) = fetch_huff(&rbr1)
            if err != nil {
                return (nil, err)
            }
            let mutable t2: uint16 = 0
            (t2, err) = fetch_huff(&rbr2)
            if err != nil {
                return (nil, err)
            }
            let mutable t3: uint16 = 0
            (t3, err) = fetch_huff(&rbr3)
            if err != nil {
                return (nil, err)
            }
            if use4 {
                let (t4, err) = fetch_huff(&rbr4)
                if err != nil {
                    return (nil, err)
                }
                outbuf[out4] = (t4 >> 8) as byte
                out4 += 1
                rbr4.cnt -= (t4 & 0xff) as uint32
            }
            outbuf[out1] = (t1 >> 8) as byte
            out1 += 1
            rbr1.cnt -= (t1 & 0xff) as uint32
            outbuf[out2] = (t2 >> 8) as byte
            out2 += 1
            rbr2.cnt -= (t2 & 0xff) as uint32
            outbuf[out3] = (t3 >> 8) as byte
            out3 += 1
            rbr3.cnt -= (t3 & 0xff) as uint32
            i += 1
        }
    }
    return (outbuf, nil)
}
