// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bzip2 implements bzip2 decompression.

// Translated from go1.27.5 src/compress/bzip2/bzip2.go
module bzip2

import io

// A StructuralError is returned when the bzip2 data is found to be
// syntactically invalid.
export type StructuralError = string

export function (s: StructuralError).error() -> string {
    return "bzip2 data invalid: " + (s as string)
}

// A reader decompresses bzip2 compressed data.
struct Reader {
    br: BitReader,
    file_crc: uint32,
    block_crc: uint32,
    want_block_crc: uint32,
    setup_done: boolean,
    eof: boolean,
    block_size: integer,
    c: [uint; 256],
    tt: [uint32],
    t_pos: uint32,
    pre_rle: [uint32],
    pre_rle_used: integer,
    last_byte: integer,
    byte_repeats: uint,
    repeats: uint,
}

// new_reader returns an `io::Reader` which decompresses bzip2 data from r.
// If r does not also implement `io::ByteReader`,
// the decompressor may read more data than necessary from r.
export function new_reader(r: io::Reader) -> io::Reader {
    let mutable bz2 = &Reader {}
    bz2.br = new_bit_reader(r)
    return bz2
}

const BZIP2_FILE_MAGIC = 0x425a

const BZIP2_BLOCK_MAGIC = 0x314159265359

const BZIP2_FINAL_MAGIC = 0x177245385090

// Reader.setup parses the bzip2 header.
function (mutable bz2: &Reader).setup(need_magic: boolean) -> Error {
    let mutable br = &bz2.br
    if need_magic {
        let magic = br.read_bits(16)
        if magic != BZIP2_FILE_MAGIC {
            return "bad magic value" as StructuralError
        }
    }
    let t = br.read_bits(8)
    if t != 'h' {
        return "non-Huffman entropy encoding" as StructuralError
    }
    let level = br.read_bits(8)
    if level < '1' or level > '9' {
        return "invalid compression level" as StructuralError
    }
    bz2.file_crc = 0
    bz2.block_size = 100 * 1000 * (level - '0')
    if bz2.block_size > bz2.tt.length() {
        bz2.tt = ([uint32])::with_length(bz2.block_size)
    }
    return nil
}

export function (mutable bz2: &Reader).read(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if bz2.eof {
        return (0, io::eof)
    }
    if not bz2.setup_done {
        err = bz2.setup(true)
        let br_err = bz2.br.err()
        if br_err != nil {
            err = br_err
        }
        if err != nil {
            return (0, err)
        }
        bz2.setup_done = true
    }
    (n, err) = bz2.read_inner(buf)
    let br_err = bz2.br.err()
    if br_err != nil {
        err = br_err
    }
    return (n, err)
}

function (mutable bz2: &Reader).read_from_block(mutable buf: [byte]) -> integer {
    let mutable n = 0
    while (bz2.repeats > 0 or bz2.pre_rle_used < bz2.pre_rle.length()) and n < buf.length() {
        if bz2.repeats > 0 {
            buf[n] = bz2.last_byte as byte
            n += 1
            bz2.repeats -= 1
            if bz2.repeats == 0 {
                bz2.last_byte = -1
            }
            continue
        }
        bz2.t_pos = bz2.pre_rle[bz2.t_pos]
        let b = bz2.t_pos as byte
        bz2.t_pos >>= 8
        bz2.pre_rle_used += 1
        if bz2.byte_repeats == 3 {
            bz2.repeats = b as uint
            bz2.byte_repeats = 0
            continue
        }
        if bz2.last_byte == b as integer {
            bz2.byte_repeats += 1
        } else {
            bz2.byte_repeats = 0
        }
        bz2.last_byte = b as integer
        buf[n] = b
        n += 1
    }
    return n
}

function (mutable bz2: &Reader).read_inner(buf: [byte]) -> (integer, Error) {
    loop {
        let n = bz2.read_from_block(buf)
        if n > 0 or buf.length() == 0 {
            bz2.block_crc = update_crc(bz2.block_crc, buf[..<n])
            return (n, nil)
        }
        if bz2.block_crc != bz2.want_block_crc {
            bz2.br.err_field = "block checksum mismatch" as StructuralError
            return (0, bz2.br.err_field)
        }
        let mutable br = &bz2.br
        when br.read_bits64(48) is {
            BZIP2_BLOCK_MAGIC => {
                let err = bz2.read_block()
                if err != nil {
                    return (0, err)
                }
            }
            BZIP2_FINAL_MAGIC => {
                let want_file_crc = br.read_bits64(32) as uint32
                if br.err_field != nil {
                    return (0, br.err_field)
                }
                if bz2.file_crc != want_file_crc {
                    br.err_field = "file checksum mismatch" as StructuralError
                    return (0, br.err_field)
                }
                if br.bits % 8 != 0 {
                    br.read_bits(br.bits % 8)
                }
                let (b, mutable err) = br.r.read_byte()
                if err == io::eof {
                    br.err_field = io::eof
                    bz2.eof = true
                    return (0, io::eof)
                }
                if err != nil {
                    br.err_field = err
                    return (0, err)
                }
                let mutable z: byte = 0
                (z, err) = br.r.read_byte()
                if err != nil {
                    if err == io::eof {
                        err = io::err_unexpected_eof
                    }
                    br.err_field = err
                    return (0, err)
                }
                if b != 'B' or z != 'Z' {
                    return (0, "bad magic value in continuation file" as StructuralError)
                }
                {
                    let err = bz2.setup(false)
                    if err != nil {
                        return (0, err)
                    }
                }
            }
            _ => {
                return (0, "bad magic value found" as StructuralError)
            }
        }
    }
}

// Reader.read_block reads a bzip2 block. The magic number should already have been consumed.
function (mutable bz2: &Reader).read_block() -> Error {
    let mutable err: Error = nil
    let mutable br = &bz2.br
    bz2.want_block_crc = br.read_bits64(32) as uint32
    bz2.block_crc = 0
    bz2.file_crc = ((bz2.file_crc << 1) | (bz2.file_crc >> 31)) ^ bz2.want_block_crc
    let randomized = br.read_bits(1)
    if randomized != 0 {
        return "deprecated randomized files" as StructuralError
    }
    let orig_ptr = br.read_bits(24) as uint
    let symbol_range_used_bitmap = br.read_bits(16)
    let mutable symbol_present = ([boolean])::with_length(256)
    let mutable num_symbols = 0
    {
        let mutable sym_range = 0 as uint
        while sym_range < 16 {
            if symbol_range_used_bitmap & (1 << (15 - sym_range)) != 0 {
                let bits = br.read_bits(16)
                {
                    let mutable symbol = 0 as uint
                    while symbol < 16 {
                        if bits & (1 << (15 - symbol)) != 0 {
                            symbol_present[16 * sym_range + symbol] = true
                            num_symbols += 1
                        }
                        symbol += 1
                    }
                }
            }
            sym_range += 1
        }
    }
    if num_symbols == 0 {
        return "no symbols in input" as StructuralError
    }
    let num_huffman_trees = br.read_bits(3)
    if num_huffman_trees < 2 or num_huffman_trees > 6 {
        return "invalid number of Huffman trees" as StructuralError
    }
    let num_selectors = br.read_bits(15)
    let mutable tree_indexes = ([uint8])::with_length(num_selectors)
    let mtf_tree_decoder = new_mtf_decoder_with_range(num_huffman_trees)
    for i in 0..<tree_indexes.length() {
        let mutable c = 0
        loop {
            let inc = br.read_bits(1)
            if inc == 0 {
                break
            }
            c += 1
        }
        if c >= num_huffman_trees {
            return "tree index too large" as StructuralError
        }
        tree_indexes[i] = mtf_tree_decoder.decode(c)
    }
    let mutable symbols = ([byte])::with_length(num_symbols)
    let mutable next_symbol = 0
    {
        let mutable i = 0
        while i < 256 {
            if symbol_present[i] {
                symbols[next_symbol] = i as byte
                next_symbol += 1
            }
            i += 1
        }
    }
    let mtf = new_mtf_decoder(symbols)
    num_symbols += 2
    let mutable huffman_trees = ([HuffmanTree])::with_length(num_huffman_trees)
    let mutable lengths = ([uint8])::with_length(num_symbols)
    for i in 0..<huffman_trees.length() {
        let mutable length = br.read_bits(5)
        for j in 0..<lengths.length() {
            loop {
                if length < 1 or length > 20 {
                    return "Huffman length out of range" as StructuralError
                }
                if not br.read_bit() {
                    break
                }
                if br.read_bit() {
                    length -= 1
                } else {
                    length += 1
                }
            }
            lengths[j] = length as uint8
        }
        (huffman_trees[i], err) = new_huffman_tree(lengths)
        if err != nil {
            return err
        }
    }
    let mutable selector_index = 1
    if tree_indexes.length() == 0 {
        return "no tree selectors given" as StructuralError
    }
    if tree_indexes[0] as integer >= huffman_trees.length() {
        return "tree selector out of range" as StructuralError
    }
    let mutable current_huffman_tree = huffman_trees[tree_indexes[0]]
    let mutable buf_index = 0
    let mutable repeat = 0
    let mutable repeat_power = 0
    bz2.c[..].clear()
    let mutable decoded = 0
    loop {
        if decoded == 50 {
            if selector_index >= num_selectors {
                return "insufficient selector indices for number of symbols" as StructuralError
            }
            if tree_indexes[selector_index] as integer >= huffman_trees.length() {
                return "tree selector out of range" as StructuralError
            }
            current_huffman_tree = huffman_trees[tree_indexes[selector_index]]
            selector_index += 1
            decoded = 0
        }
        let v = current_huffman_tree.decode(br)
        decoded += 1
        if v < 2 {
            if repeat == 0 {
                repeat_power = 1
            }
            repeat += repeat_power << v
            repeat_power <<= 1
            if repeat > 2 * 1024 * 1024 {
                return "repeat count too large" as StructuralError
            }
            continue
        }
        if repeat > 0 {
            if repeat > bz2.block_size - buf_index {
                return "repeats past end of block" as StructuralError
            }
            {
                let mutable i = 0
                while i < repeat {
                    let b = mtf.first()
                    bz2.tt[buf_index] = b as uint32
                    bz2.c[b] += 1
                    buf_index += 1
                    i += 1
                }
            }
            repeat = 0
        }
        if v as integer == num_symbols - 1 {
            break
        }
        let b = mtf.decode((v - 1) as integer)
        if buf_index >= bz2.block_size {
            return "data exceeds block size" as StructuralError
        }
        bz2.tt[buf_index] = b as uint32
        bz2.c[b] += 1
        buf_index += 1
    }
    if orig_ptr >= buf_index as uint {
        return "origPtr out of bounds" as StructuralError
    }
    bz2.pre_rle = bz2.tt[..<buf_index]
    bz2.pre_rle_used = 0
    bz2.t_pos = inverse_bwt(bz2.pre_rle, orig_ptr, bz2.c[..])
    bz2.last_byte = -1
    bz2.byte_repeats = 0
    bz2.repeats = 0
    return nil
}

// inverse_bwt implements the inverse Burrows-Wheeler transform as described in
// http://www.hpl.hp.com/techreports/Compaq-DEC/SRC-RR-124.pdf, section 4.2.
// In that document, origPtr is called “I” and c is the “C” array after the
// first pass over the data. It's an argument here because we merge the first
// pass with the Huffman decoding.
// This also implements the “single array” method from the bzip2 source code
// which leaves the output, still shuffled, in the bottom 8 bits of tt with the
// index of the next byte in the top 24-bits. The index of the first byte is
// returned.
function inverse_bwt(mutable tt: [uint32], orig_ptr: uint, mutable c: [uint]) -> uint32 {
    let mutable sum = 0 as uint
    {
        let mutable i = 0
        while i < 256 {
            sum += c[i]
            c[i] = sum - c[i]
            i += 1
        }
    }
    for i in 0..<tt.length() {
        let b = tt[i] & 0xff
        tt[c[b]] |= (i as uint32) << 8
        c[b] += 1
    }
    return tt[orig_ptr] >> 8
}

let mutable crctab: [uint32; 256] = ([uint32; 256])::zero()

function init() {
    const POLY = 0x04C11DB7
    for i in 0..<crctab.length() {
        let mutable crc = (i as uint32) << 24
        {
            let mutable j = 0
            while j < 8 {
                if crc & 0x80000000 != 0 {
                    crc = (crc << 1) ^ POLY
                } else {
                    crc <<= 1
                }
                j += 1
            }
        }
        crctab[i] = crc
    }
}

// update_crc updates the crc value to incorporate the data in b.
// The initial value is 0.
function update_crc(val: uint32, b: [byte]) -> uint32 {
    let mutable crc = ~val
    for v in b {
        crc = crctab[((crc >> 24) as byte) ^ v] ^ (crc << 8)
    }
    return ~crc
}
