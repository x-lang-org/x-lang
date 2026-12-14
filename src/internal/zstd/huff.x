// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/huff.go
module zstd

import io
import math.bits

// MAX_HUFFMAN_BITS is the largest possible Huffman table bits.
const MAX_HUFFMAN_BITS = 11

// Reader.read_huff reads Huffman table from data starting at off into table.
// Each entry in a Huffman table is a pair of bytes.
// The high byte is the encoded value. The low byte is the number
// of bits used to encode that value. We index into the table
// with a value of size tableBits. A value that requires fewer bits
// appear in the table multiple times.
// This returns the number of bits in the Huffman table and the new offset.
// RFC 4.2.1.
function (mutable r: &Reader).read_huff(data: Block, mutable off: integer, mutable table: [uint16]) -> (integer, integer, Error) {
    let mutable table_bits: integer = 0
    if off >= data.length() {
        return (0, 0, r.make_eof_error(off))
    }
    let hdr = data[off]
    off += 1
    let mutable weights: [uint8; 256] = ([byte; 256])::zero()
    let mutable count: integer = 0
    if hdr < 128 {
        if r.fse_scratch.length() < 1 << 6 {
            r.fse_scratch = ([FseEntry])::with_length(1 << 6)
        }
        let (fse_bits, noff, mutable err) = r.read_fse(data, off, 255, 6, r.fse_scratch)
        if err != nil {
            return (0, 0, err)
        }
        let mutable fse_table = r.fse_scratch
        if off + (hdr as integer) > data.length() {
            return (0, 0, r.make_eof_error(off))
        }
        let mutable rbr = ReverseBitReader {}
        (rbr, err) = r.make_reverse_bit_reader(data, off + (hdr as integer) - 1, noff)
        if err != nil {
            return (0, 0, err)
        }
        let mutable state1: uint32 = 0
        (state1, err) = rbr.val(fse_bits as uint8)
        if err != nil {
            return (0, 0, err)
        }
        let mutable state2: uint32 = 0
        (state2, err) = rbr.val(fse_bits as uint8)
        if err != nil {
            return (0, 0, err)
        }
        loop {
            let mutable pt = &fse_table[state1]
            if not rbr.fetch(pt.bits) {
                if count >= 254 {
                    return (0, 0, rbr.make_error("Huffman count overflow"))
                }
                weights[count] = pt.sym
                weights[count + 1] = fse_table[state2].sym
                count += 2
                break
            }
            let (mutable v, mutable err) = rbr.val(pt.bits)
            if err != nil {
                return (0, 0, err)
            }
            state1 = (pt.base as uint32) + v
            if count >= 255 {
                return (0, 0, rbr.make_error("Huffman count overflow"))
            }
            weights[count] = pt.sym
            count += 1
            pt = &fse_table[state2]
            if not rbr.fetch(pt.bits) {
                if count >= 254 {
                    return (0, 0, rbr.make_error("Huffman count overflow"))
                }
                weights[count] = pt.sym
                weights[count + 1] = fse_table[state1].sym
                count += 2
                break
            }
            (v, err) = rbr.val(pt.bits)
            if err != nil {
                return (0, 0, err)
            }
            state2 = (pt.base as uint32) + v
            if count >= 255 {
                return (0, 0, rbr.make_error("Huffman count overflow"))
            }
            weights[count] = pt.sym
            count += 1
        }
        off += hdr as integer
    } else {
        count = (hdr as integer) - 127
        if off + (count + 1) / 2 >= data.length() {
            return (0, 0, io::err_unexpected_eof)
        }
        {
            let mutable i = 0
            while i < count {
                let b = data[off]
                off += 1
                weights[i] = b >> 4
                weights[i + 1] = b & 0xf
                i += 2
            }
        }
    }
    let mutable weight_mark: [uint32; 13] = ([uint32; 13])::zero()
    let mutable weight_mask = 0 as uint32
    for w in weights[..<count] {
        if w > 12 {
            return (0, 0, r.make_error(off, "Huffman weight overflow"))
        }
        weight_mark[w] += 1
        if w > 0 {
            weight_mask += 1 << (w - 1)
        }
    }
    if weight_mask == 0 {
        return (0, 0, r.make_error(off, "bad Huffman weights"))
    }
    table_bits = 32 - bits::leading_zeros32(weight_mask)
    if table_bits > MAX_HUFFMAN_BITS {
        return (0, 0, r.make_error(off, "bad Huffman weights"))
    }
    if table.length() < 1 << table_bits {
        return (0, 0, r.make_error(off, "Huffman table too small"))
    }
    let left = ((1 as uint32) << table_bits) - weight_mask
    if left == 0 {
        return (0, 0, r.make_error(off, "bad Huffman weights"))
    }
    let high_bit = 31 - bits::leading_zeros32(left)
    if (1 as uint32) << high_bit != left {
        return (0, 0, r.make_error(off, "bad Huffman weights"))
    }
    if count >= 256 {
        return (0, 0, r.make_error(off, "Huffman weight overflow"))
    }
    weights[count] = (high_bit + 1) as uint8
    count += 1
    weight_mark[high_bit + 1] += 1
    if weight_mark[1] < 2 or weight_mark[1] & 1 != 0 {
        return (0, 0, r.make_error(off, "bad Huffman weights"))
    }
    let mutable next = 0 as uint32
    {
        let mutable i = 0
        while i < table_bits {
            let cur = next
            next += weight_mark[i + 1] << i
            weight_mark[i + 1] = cur
            i += 1
        }
    }
    for (i, w) in weights[..<count] {
        if w == 0 {
            continue
        }
        let length = (1 as uint32) << (w - 1)
        let tval = ((i as uint16) << 8) | ((table_bits as uint16) + 1 - (w as uint16))
        let start = weight_mark[w]
        {
            let mutable j = 0 as uint32
            while j < length {
                table[start + j] = tval
                j += 1
            }
        }
        weight_mark[w] += length
    }
    return (table_bits, off, nil)
}
