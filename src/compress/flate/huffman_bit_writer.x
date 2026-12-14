// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/huffman_bit_writer.go
module flate

import io
import math
import sync

// The largest offset code.
const OFFSET_CODE_COUNT = 30

// The special code used to mark the end of a block.
const END_BLOCK_MARKER = 256

// The first length code.
const LENGTH_CODES_START = 257

// The number of codegen codes.
const CODEGEN_CODE_COUNT = 19

const BAD_CODE = 255

// MAX_PREDEFINED_TOKENS is the maximum number of tokens
// where we check if fixed size is smaller.
const MAX_PREDEFINED_TOKENS = 250

// BUFFER_FLUSH_SIZE indicates the buffer size
// after which bytes are flushed to the writer.
// Should preferably be a multiple of 6, since
// we accumulate 6 bytes between writes to the buffer.
const BUFFER_FLUSH_SIZE = 246

// LENGTH_EXTRA_BITS_MIN_CODE is the minimum length code that emits extra bits.
const LENGTH_EXTRA_BITS_MIN_CODE = 8

// lengthExtraBits[i] is the number of extra bits needed by
// length code i + lengthCodesStart.
let length_extra_bits = ([uint8; 32]) { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }

// lengthBase[i] is the length indicated by length code i + lengthCodesStart.
let length_base = ([uint8; 32]) { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 20, 24, 28, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 255 }

// OFFSET_EXTRA_BITS_MIN_CODE is the minimum offset code that emits extra bits.
const OFFSET_EXTRA_BITS_MIN_CODE = 4

// offsetExtraBits[i] is the number of extra bits for offset code i.
let offset_extra_bits = ([int8; 32]) { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14 }

// offset_combined combines offset lookup of extra bits and offset code in a single table.
let offset_combined = ([uint32; 32]) { 0x0, 0x0, 0x0, 0x0, 0x401, 0x601, 0x802, 0xc02, 0x1003, 0x1803, 0x2004, 0x3004, 0x4005, 0x6005, 0x8006, 0xc006, 0x10007, 0x18007, 0x20008, 0x30008, 0x40009, 0x60009, 0x8000a, 0xc000a, 0x10000b, 0x18000b, 0x20000c, 0x30000c, 0x40000d, 0x60000d, 0x0, 0x0 }

// codegen_order is the order in which codegen code sizes are written.
let codegen_order: [uint32] = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

// HuffmanBitWriter encodes tokens and values to a stream.
// The huffmanBitWriter supports reusing huffman tables and will combine
// blocks, if compression is less than creating a new table.
// An incoming block estimates the output size of a new table using a
// 'fresh' by calculating the optimal size and adding a penalty.
// A Huffman table is not optimal, which is why we add a penalty,
// and generating a new table is slower for both compression and decompression.
struct HuffmanBitWriter {
    writer: io::Writer,
    bits: uint64,
    nbits: uint8,
    nbytes: uint8,
    wrote_huffman: boolean,
    literal_encoding: &HuffmanEncoder,
    tmp_lit_encoding: &HuffmanEncoder,
    offset_encoding: &HuffmanEncoder,
    codegen_encoding: &HuffmanEncoder,
    err: Error,
    prev_header: integer,
    log_new_table_penalty: uint,
    bytes: [byte; 256 + 8],
    literal_freq: [uint16; LENGTH_CODES_START + 32],
    offset_freq: [uint16; 32],
    codegen_freq: [uint16; CODEGEN_CODE_COUNT],
    codegen: [uint8; LITERAL_COUNT + OFFSET_CODE_COUNT + 1],
}

// new_huffman_bit_writer creates a new huffmanBitWriter that will write to w.
function new_huffman_bit_writer(w: io::Writer) -> &HuffmanBitWriter {
    return &HuffmanBitWriter {
        writer: w,
        literal_encoding: new_huffman_encoder(LITERAL_COUNT),
        tmp_lit_encoding: new_huffman_encoder(LITERAL_COUNT),
        codegen_encoding: new_huffman_encoder(CODEGEN_CODE_COUNT),
        offset_encoding: new_huffman_encoder(OFFSET_CODE_COUNT),
    }
}

// HuffmanBitWriter.reset the huffmanBitWriter state and replace the output.
function (mutable w: &HuffmanBitWriter).reset(writer: io::Writer) {
    w.writer = writer
    (w.bits, w.nbits, w.nbytes, w.err) = (0, 0, 0, nil)
    w.prev_header = 0
    w.wrote_huffman = false
}

// HuffmanBitWriter.can_reuse checks if the current generated tables can be
// reused for the provided tokens.
function (w: &HuffmanBitWriter).can_reuse(t: &Tokens) -> boolean {
    let mutable a = t.off_hist[..<OFFSET_CODE_COUNT]
    let mutable b = w.offset_encoding.codes
    b = b[..<a.length()]
    for (i, v) in a {
        if v != 0 and b[i].zero() {
            return false
        }
    }
    a = t.extra_hist[..<LITERAL_COUNT - 256]
    b = w.literal_encoding.codes[256..<LITERAL_COUNT]
    b = b[..<a.length()]
    for (i, v) in a {
        if v != 0 and b[i].zero() {
            return false
        }
    }
    a = t.lit_hist[..<256]
    b = w.literal_encoding.codes[..<a.length()]
    for (i, v) in a {
        if v != 0 and b[i].zero() {
            return false
        }
    }
    return true
}

// HuffmanBitWriter.flush flushes the currently encoded data.
// An EOB will be written if the current block hasn't been ended.
function (mutable w: &HuffmanBitWriter).flush() {
    if w.err != nil {
        w.nbits = 0
        return
    }
    if w.prev_header > 0 {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
    }
    let mutable n = w.nbytes
    while w.nbits != 0 {
        w.bytes[n] = w.bits as byte
        w.bits >>= 8
        if w.nbits > 8 {
            w.nbits -= 8
        } else {
            w.nbits = 0
        }
        n += 1
    }
    w.bits = 0
    if n > 0 {
        w.write(w.bytes[..<n])
    }
    w.nbytes = 0
}

// HuffmanBitWriter.write writes the provided bytes directly to the output,
// ignoring all queued bytes.
function (mutable w: &HuffmanBitWriter).write(b: [byte]) {
    if w.err != nil {
        return
    }
    (_, w.err) = w.writer.write(b)
}

// HuffmanBitWriter.write_bits writes nb bits from b to the stream.
function (mutable w: &HuffmanBitWriter).write_bits(b: int32, nb: uint8) {
    w.bits |= (b as uint64) << (w.nbits & 63)
    w.nbits += nb
    if w.nbits >= 48 {
        w.flush_bits()
    }
}

// HuffmanBitWriter.write_bytes writes the provided bytes to the stream.
function (mutable w: &HuffmanBitWriter).write_bytes(bytes: [byte]) {
    if w.err != nil {
        return
    }
    let mutable n = w.nbytes
    if w.nbits & 7 != 0 {
        w.err = "writeBytes with unfinished bits" as InternalError
        return
    }
    while w.nbits != 0 {
        w.bytes[n] = w.bits as byte
        w.bits >>= 8
        w.nbits -= 8
        n += 1
    }
    if n != 0 {
        w.write(w.bytes[..<n])
    }
    w.nbytes = 0
    w.write(bytes)
}

// RFC 1951 3.2.7 specifies a special run-length encoding for specifying
// the literal and offset lengths arrays (which are concatenated into a single
// array).  This method generates that run-length encoding.
// The result is written into the codegen array, and the frequencies
// of each code is written into the codegenFreq array.
// Codes 0-15 are single byte codes. Codes 16-18 are followed by additional
// information. Code badCode is an end marker
// numLiterals      The number of literals in literalEncoding
// numOffsets       The number of offsets in offsetEncoding
// litenc, offenc   The literal and offset encoder to use
function (mutable w: &HuffmanBitWriter).generate_codegen(num_literals: integer, num_offsets: integer, lit_enc: &HuffmanEncoder, off_enc: &HuffmanEncoder) {
    w.codegen_freq[..].clear()
    let mutable codegen = w.codegen[..]
    let mutable cgnl = codegen[..<num_literals]
    for i in 0..<cgnl.length() {
        cgnl[i] = lit_enc.codes[i].len()
    }
    cgnl = codegen[num_literals..<num_literals + num_offsets]
    for i in 0..<cgnl.length() {
        cgnl[i] = off_enc.codes[i].len()
    }
    codegen[num_literals + num_offsets] = BAD_CODE
    let mutable size = codegen[0]
    let mutable count = 1
    let mutable out_index = 0
    {
        let mutable in_index = 1
        while size != BAD_CODE {
            let next_size = codegen[in_index]
            if next_size == size {
                count += 1
                in_index += 1
                continue
            }
            if size != 0 {
                codegen[out_index] = size
                out_index += 1
                w.codegen_freq[size] += 1
                count -= 1
                while count >= 3 {
                    let n = min(6, count)
                    codegen[out_index] = 16
                    out_index += 1
                    codegen[out_index] = (n - 3) as uint8
                    out_index += 1
                    w.codegen_freq[16] += 1
                    count -= n
                }
            } else {
                while count >= 11 {
                    let n = min(138, count)
                    codegen[out_index] = 18
                    out_index += 1
                    codegen[out_index] = (n - 11) as uint8
                    out_index += 1
                    w.codegen_freq[18] += 1
                    count -= n
                }
                if count >= 3 {
                    codegen[out_index] = 17
                    out_index += 1
                    codegen[out_index] = (count - 3) as uint8
                    out_index += 1
                    w.codegen_freq[17] += 1
                    count = 0
                }
            }
            count -= 1
            while count >= 0 {
                codegen[out_index] = size
                out_index += 1
                w.codegen_freq[size] += 1
                count -= 1
            }
            size = next_size
            count = 1
            in_index += 1
        }
    }
    codegen[out_index] = BAD_CODE
}

// HuffmanBitWriter.codegens returns current number of non-zero codegens.
function (w: &HuffmanBitWriter).codegens() -> integer {
    let mutable num_codegens = w.codegen_freq.length()
    while num_codegens > 4 and w.codegen_freq[codegen_order[num_codegens - 1]] == 0 {
        num_codegens -= 1
    }
    return num_codegens
}

// HuffmanBitWriter.header_size returns the size of the header with the current encodings.
function (mutable w: &HuffmanBitWriter).header_size() -> (integer, integer) {
    let mutable num_codegens: integer = 0
    num_codegens = w.codegen_freq.length()
    while num_codegens > 4 and w.codegen_freq[codegen_order[num_codegens - 1]] == 0 {
        num_codegens -= 1
    }
    return (3 + 5 + 5 + 4 + 3 * num_codegens + w.codegen_encoding.bit_length(w.codegen_freq[..]) + (w.codegen_freq[16] as integer) * 2 + (w.codegen_freq[17] as integer) * 3 + (w.codegen_freq[18] as integer) * 7, num_codegens)
}

// dynamicSize returns the size of dynamically encoded data in bits.
function (w: &HuffmanBitWriter).dynamic_reuse_size(mutable lit_enc: &HuffmanEncoder, mutable off_enc: &HuffmanEncoder) -> integer {
    let mutable size: integer = 0
    size = lit_enc.bit_length(w.literal_freq[..]) + off_enc.bit_length(w.offset_freq[..])
    return size
}

// HuffmanBitWriter.dynamic_size returns the size of dynamically encoded data in bits.
function (mutable w: &HuffmanBitWriter).dynamic_size(mutable lit_enc: &HuffmanEncoder, mutable off_enc: &HuffmanEncoder, extra_bits: integer) -> (integer, integer) {
    let mutable size: integer = 0
    let mutable num_codegens: integer = 0
    let mutable header: integer = 0
    (header, num_codegens) = w.header_size()
    size = header + lit_enc.bit_length(w.literal_freq[..]) + off_enc.bit_length(w.offset_freq[..]) + extra_bits
    return (size, num_codegens)
}

// HuffmanBitWriter.extra_bit_size returns the number of bits that will be written
// as "extra" bits on matches.
function (w: &HuffmanBitWriter).extra_bit_size() -> integer {
    let mutable total = 0
    for (i, n) in w.literal_freq[257..<LITERAL_COUNT] {
        total += (n as integer) * (length_extra_bits[i & 31] as integer)
    }
    for (i, n) in w.offset_freq[..<OFFSET_CODE_COUNT] {
        total += (n as integer) * (offset_extra_bits[i & 31] as integer)
    }
    return total
}

// HuffmanBitWriter.fixed_size returns the size of dynamically encoded data in bits.
function (w: &HuffmanBitWriter).fixed_size(extra_bits: integer) -> integer {
    return 3 + fixed_literal_encoding().bit_length(w.literal_freq[..]) + fixed_offset_encoding().bit_length(w.offset_freq[..]) + extra_bits
}

// HuffmanBitWriter.stored_size calculates the stored size, including header.
// The function returns the size in bits and whether the block
// fits inside a single block.
function (w: &HuffmanBitWriter).stored_size(in: [byte]) -> (integer, boolean) {
    if in == nil {
        return (0, false)
    }
    if in.length() <= MAX_STORE_BLOCK_SIZE {
        return ((in.length() + 5) * 8, true)
    }
    return (0, false)
}

// HuffmanBitWriter.write_code writes 'c' to the stream.
function (mutable w: &HuffmanBitWriter).write_code(c: Hcode) {
    w.bits |= c.code64() << (w.nbits & REG8_SIZE_MASK64)
    w.nbits += c.len()
    if w.nbits >= 48 {
        w.flush_bits()
    }
}

// HuffmanBitWriter.flush_bits writes accumulated bits to the byte buffer.
function (mutable w: &HuffmanBitWriter).flush_bits() {
    let bits = w.bits
    w.bits >>= 48
    w.nbits -= 48
    let mutable n = w.nbytes
    store_le64(w.bytes[n..], bits)
    n += 6
    if n >= BUFFER_FLUSH_SIZE {
        if w.err != nil {
            n = 0
            return
        }
        w.write(w.bytes[..<n])
        n = 0
    }
    w.nbytes = n
}

// HuffmanBitWriter.write_dynamic_header writes the header of a dynamic Huffman block to the output stream.
// numLiterals is the number of literals specified in codegen.
// numOffsets is the number of offsets specified in codegen.
// numCodegens is the number of codegens used in codegen.
function (mutable w: &HuffmanBitWriter).write_dynamic_header(num_literals: integer, num_offsets: integer, num_codegens: integer, is_eof: boolean) {
    if w.err != nil {
        return
    }
    let mutable first_bits: int32 = 4
    if is_eof {
        first_bits = 5
    }
    w.write_bits(first_bits, 3)
    w.write_bits((num_literals - 257) as int32, 5)
    w.write_bits((num_offsets - 1) as int32, 5)
    w.write_bits((num_codegens - 4) as int32, 4)
    for i in 0..<num_codegens {
        let value = w.codegen_encoding.codes[codegen_order[i]].len() as uint
        w.write_bits(value as int32, 3)
    }
    let mutable i = 0
    loop {
        let code_word = w.codegen[i] as uint32
        i += 1
        if code_word == BAD_CODE {
            break
        }
        w.write_code(w.codegen_encoding.codes[code_word])
        when code_word is {
            16 => {
                w.write_bits(w.codegen[i] as int32, 2)
                i += 1
            }
            17 => {
                w.write_bits(w.codegen[i] as int32, 3)
                i += 1
            }
            18 => {
                w.write_bits(w.codegen[i] as int32, 7)
                i += 1
            }
        }
    }
}

// HuffmanBitWriter.write_stored_header writes a stored header.
// If the stored block is only used for EOF,
// it is replaced with a fixed huffman block.
function (mutable w: &HuffmanBitWriter).write_stored_header(length: integer, is_eof: boolean) {
    if w.err != nil {
        return
    }
    if w.prev_header > 0 {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
    }
    if length == 0 and is_eof {
        w.write_fixed_header(is_eof)
        w.write_bits(0, 7)
        w.flush()
        return
    }
    let mutable flag: int32 = 0
    if is_eof {
        flag = 1
    }
    w.write_bits(flag, 3)
    w.flush()
    w.write_bits(length as int32, 16)
    w.write_bits((~(length as uint16)) as int32, 16)
}

// HuffmanBitWriter.write_fixed_header writes a fixed encoding header to the output stream.
function (mutable w: &HuffmanBitWriter).write_fixed_header(is_eof: boolean) {
    if w.err != nil {
        return
    }
    if w.prev_header > 0 {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
    }
    let mutable value: int32 = 2
    if is_eof {
        value = 3
    }
    w.write_bits(value, 3)
}

// HuffmanBitWriter.write_block writes a block of tokens using the smallest encoding.
// The original input can be supplied, and if the Huffman-encoded data
// is larger than the original bytes, the data will be written as a
// stored block.
// If the input is nil, the tokens will always be Huffman encoded.
function (mutable w: &HuffmanBitWriter).write_block(mutable tokens: &Tokens, eof: boolean, input: [byte]) {
    if w.err != nil {
        return
    }
    tokens.add_eob()
    if w.prev_header > 0 {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
    }
    let (num_literals, num_offsets) = w.index_tokens(tokens)
    w.generate()
    let mutable extra_bits: integer = 0
    let (stored_size, storable) = w.stored_size(input)
    if storable {
        extra_bits = w.extra_bit_size()
    }
    let mutable literal_encoding = fixed_literal_encoding()
    let mutable offset_encoding = fixed_offset_encoding()
    let mutable size = math::MAX_INT32
    if tokens.n < MAX_PREDEFINED_TOKENS {
        size = w.fixed_size(extra_bits)
    }
    let mutable num_codegens: integer = 0
    w.generate_codegen(num_literals, num_offsets, w.literal_encoding, w.offset_encoding)
    w.codegen_encoding.generate(w.codegen_freq[..], 7)
    let mutable dynamic_size: integer = 0
    (dynamic_size, num_codegens) = w.dynamic_size(w.literal_encoding, w.offset_encoding, extra_bits)
    if dynamic_size < size {
        size = dynamic_size
        literal_encoding = w.literal_encoding
        offset_encoding = w.offset_encoding
    }
    if storable and stored_size <= size {
        w.write_stored_header(input.length(), eof)
        w.write_bytes(input)
        return
    }
    if literal_encoding == fixed_literal_encoding() {
        w.write_fixed_header(eof)
    } else {
        w.write_dynamic_header(num_literals, num_offsets, num_codegens, eof)
    }
    w.write_tokens(tokens.slice(), literal_encoding.codes, offset_encoding.codes)
}

// HuffmanBitWriter.write_block_dynamic encodes a block using a dynamic Huffman table.
// This should be used if the symbols used have a disproportionate
// histogram distribution.
function (mutable w: &HuffmanBitWriter).write_block_dynamic(mutable tokens: &Tokens, eof: boolean, input: [byte], mutable sync: boolean) {
    if w.err != nil {
        return
    }
    sync = sync or eof
    if sync {
        tokens.add_eob()
    } else {
        tokens.extra_hist[0] = 1
    }
    if (w.wrote_huffman or eof) and w.prev_header > 0 {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
        w.wrote_huffman = false
    }
    if w.prev_header > 0 and not w.can_reuse(tokens) {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
    }
    let (num_literals, num_offsets) = w.index_tokens(tokens)
    let mutable extra_bits = 0
    let (ssize, storable) = w.stored_size(input)
    if storable or w.prev_header > 0 {
        extra_bits = w.extra_bit_size()
    }
    let mutable size: integer = 0
    if w.prev_header > 0 {
        let mutable new_size = w.prev_header + tokens.estimated_bits()
        new_size += (w.literal_encoding.codes[END_BLOCK_MARKER].len() as integer) + (new_size >> w.log_new_table_penalty)
        let reuse_size = w.dynamic_reuse_size(w.literal_encoding, w.offset_encoding) + extra_bits
        if new_size < reuse_size {
            w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
            size = new_size
            w.prev_header = 0
        } else {
            size = reuse_size
        }
        if tokens.n < MAX_PREDEFINED_TOKENS {
            {
                let pre_size = w.fixed_size(extra_bits) + 7
                if pre_size < size {
                    if storable and ssize <= size {
                        w.write_stored_header(input.length(), eof)
                        w.write_bytes(input)
                        return
                    }
                    w.write_fixed_header(eof)
                    if not sync {
                        tokens.add_eob()
                    }
                    w.write_tokens(tokens.slice(), fixed_literal_encoding().codes, fixed_offset_encoding().codes)
                    return
                }
            }
        }
        if storable and ssize <= size {
            w.write_stored_header(input.length(), eof)
            w.write_bytes(input)
            return
        }
    }
    if w.prev_header == 0 {
        w.literal_freq[END_BLOCK_MARKER] = 1
        w.generate()
        w.generate_codegen(num_literals, num_offsets, w.literal_encoding, w.offset_encoding)
        w.codegen_encoding.generate(w.codegen_freq[..], 7)
        let mutable num_codegens: integer = 0
        (size, num_codegens) = w.dynamic_size(w.literal_encoding, w.offset_encoding, extra_bits)
        if tokens.n < MAX_PREDEFINED_TOKENS {
            {
                let pre_size = w.fixed_size(extra_bits)
                if pre_size <= size {
                    if storable and ssize <= pre_size {
                        w.write_stored_header(input.length(), eof)
                        w.write_bytes(input)
                        return
                    }
                    w.write_fixed_header(eof)
                    if not sync {
                        tokens.add_eob()
                    }
                    w.write_tokens(tokens.slice(), fixed_literal_encoding().codes, fixed_offset_encoding().codes)
                    return
                }
            }
        }
        if storable and ssize <= size {
            w.write_stored_header(input.length(), eof)
            w.write_bytes(input)
            return
        }
        w.write_dynamic_header(num_literals, num_offsets, num_codegens, eof)
        if not sync {
            (w.prev_header, _) = w.header_size()
        }
        w.wrote_huffman = false
    }
    if sync {
        w.prev_header = 0
    }
    w.write_tokens(tokens.slice(), w.literal_encoding.codes, w.offset_encoding.codes)
}

// HuffmanBitWriter.index_tokens indexes a slice of tokens, updates literalFreq and offsetFreq,
// and generates literalEncoding and offsetEncoding.
// It returns the number of literal and offset tokens.
function (mutable w: &HuffmanBitWriter).index_tokens(t: &Tokens) -> (integer, integer) {
    let mutable num_literals: integer = 0
    let mutable num_offsets: integer = 0
    *(w.literal_freq[..] as &[uint16; 256]) = t.lit_hist
    *(w.literal_freq[256..] as &[uint16; 32]) = t.extra_hist
    w.offset_freq = t.off_hist
    if t.n == 0 {
        return (num_literals, num_offsets)
    }
    num_literals = w.literal_freq.length()
    while w.literal_freq[num_literals - 1] == 0 {
        num_literals -= 1
    }
    num_offsets = w.offset_freq.length()
    while num_offsets > 0 and w.offset_freq[num_offsets - 1] == 0 {
        num_offsets -= 1
    }
    if num_offsets == 0 {
        w.offset_freq[0] = 1
        num_offsets = 1
    }
    return (num_literals, num_offsets)
}

// HuffmanBitWriter.generate literalEncoding and offsetEncoding based on respective histograms.
function (mutable w: &HuffmanBitWriter).generate() {
    w.literal_encoding.generate(w.literal_freq[..<LITERAL_COUNT], 15)
    w.offset_encoding.generate(w.offset_freq[..<OFFSET_CODE_COUNT], 15)
}

// HuffmanBitWriter.write_tokens writes a slice of tokens to the output.
// Codes for literal and offset encoding must be supplied.
function (mutable w: &HuffmanBitWriter).write_tokens(mutable tokens: [Token], len_codes: [Hcode], off_codes: [Hcode]) {
    if w.err != nil {
        return
    }
    if tokens.length() == 0 {
        return
    }
    let mutable defer_eob: boolean = false
    if tokens[tokens.length() - 1] == END_BLOCK_MARKER {
        tokens = tokens[..<tokens.length() - 1]
        defer_eob = true
    }
    let lits = len_codes[..<256]
    let offs = off_codes[..<32]
    let mutable lengths = len_codes[LENGTH_CODES_START..]
    lengths = lengths[..<32]
    let mutable bits = w.bits
    let mutable nbits = w.nbits
    let mutable nbytes = w.nbytes
    for t in tokens {
        if t < 256 {
            let c = lits[t]
            bits |= c.code64() << (nbits & 63)
            nbits += c.len()
            if nbits >= 48 {
                store_le64(w.bytes[nbytes..], bits)
                bits >>= 48
                nbits -= 48
                nbytes += 6
                if nbytes >= BUFFER_FLUSH_SIZE {
                    if w.err != nil {
                        nbytes = 0
                        return
                    }
                    (_, w.err) = w.writer.write(w.bytes[..<nbytes])
                    nbytes = 0
                }
            }
            continue
        }
        let length = t.length()
        let len_code = length_code(length) & 31
        let mutable c = lengths[len_code]
        bits |= c.code64() << (nbits & 63)
        nbits += c.len()
        if nbits >= 48 {
            store_le64(w.bytes[nbytes..], bits)
            bits >>= 48
            nbits -= 48
            nbytes += 6
            if nbytes >= BUFFER_FLUSH_SIZE {
                if w.err != nil {
                    nbytes = 0
                    return
                }
                (_, w.err) = w.writer.write(w.bytes[..<nbytes])
                nbytes = 0
            }
        }
        if len_code >= LENGTH_EXTRA_BITS_MIN_CODE {
            let extra_length_bits = length_extra_bits[len_code]
            let extra_length = (length - length_base[len_code]) as int32
            bits |= (extra_length as uint64) << (nbits & 63)
            nbits += extra_length_bits
            if nbits >= 48 {
                store_le64(w.bytes[nbytes..], bits)
                bits >>= 48
                nbits -= 48
                nbytes += 6
                if nbytes >= BUFFER_FLUSH_SIZE {
                    if w.err != nil {
                        nbytes = 0
                        return
                    }
                    (_, w.err) = w.writer.write(w.bytes[..<nbytes])
                    nbytes = 0
                }
            }
        }
        let offset = t.offset()
        let off_code = (offset >> 16) & 31
        c = offs[off_code]
        bits |= c.code64() << (nbits & 63)
        nbits += c.len()
        if nbits >= 48 {
            store_le64(w.bytes[nbytes..], bits)
            bits >>= 48
            nbits -= 48
            nbytes += 6
            if nbytes >= BUFFER_FLUSH_SIZE {
                if w.err != nil {
                    nbytes = 0
                    return
                }
                (_, w.err) = w.writer.write(w.bytes[..<nbytes])
                nbytes = 0
            }
        }
        if off_code >= OFFSET_EXTRA_BITS_MIN_CODE {
            let offset_comb = offset_combined[off_code]
            bits |= (((offset - (offset_comb >> 8)) & MATCH_OFFSET_ONLY_MASK) as uint64) << (nbits & 63)
            nbits += offset_comb as uint8
            if nbits >= 48 {
                store_le64(w.bytes[nbytes..], bits)
                bits >>= 48
                nbits -= 48
                nbytes += 6
                if nbytes >= BUFFER_FLUSH_SIZE {
                    if w.err != nil {
                        nbytes = 0
                        return
                    }
                    (_, w.err) = w.writer.write(w.bytes[..<nbytes])
                    nbytes = 0
                }
            }
        }
    }
    (w.bits, w.nbits, w.nbytes) = (bits, nbits, nbytes)
    if defer_eob {
        w.write_code(len_codes[END_BLOCK_MARKER])
    }
}

// huff_offset is a static offset encoder used for Huffman-only encoding.
// It can be reused since we will not be encoding offset values.
let huff_offset = sync::once_value(function() -> &HuffmanEncoder {
    let mutable w = new_huffman_bit_writer(nil)
    w.offset_freq[0] = 1
    let mutable h = new_huffman_encoder(OFFSET_CODE_COUNT)
    h.generate(w.offset_freq[..<OFFSET_CODE_COUNT], 15)
    return h
})

// HuffmanBitWriter.write_block_huff encodes a block of bytes as either
// Huffman-encoded literals or uncompressed bytes if the
// results gain very little from compression.
function (mutable w: &HuffmanBitWriter).write_block_huff(eof: boolean, mutable input: [byte], sync: boolean) {
    if w.err != nil {
        return
    }
    w.literal_freq[..].clear()
    if not w.wrote_huffman {
        w.offset_freq[..].clear()
    }
    const NUM_LITERALS = END_BLOCK_MARKER + 1
    const NUM_OFFSETS = 1
    // Estimate size of literal encoding.
    const GUESS_HEADER_SIZE_BITS = 70 * 8
    histogram(input, w.literal_freq[..<NUM_LITERALS])
    let (ssize, storable) = w.stored_size(input)
    if storable and input.length() > 1024 {
        let mutable abs = 0 as float
        let avg = (input.length() as float) / 256
        let max = (input.length() * 2) as float
        for v in w.literal_freq[..<256] {
            let diff = (v as float) - avg
            abs += diff * diff
            if abs >= max {
                break
            }
        }
        if abs < max {
            w.write_stored_header(input.length(), eof)
            w.write_bytes(input)
            return
        }
    }
    w.literal_freq[END_BLOCK_MARKER] = 1
    w.tmp_lit_encoding.generate(w.literal_freq[..<NUM_LITERALS], 15)
    let mutable est_bits = w.tmp_lit_encoding.can_encode_len(w.literal_freq[..<NUM_LITERALS])
    if est_bits < math::MAX_INT32 {
        est_bits += w.prev_header
        if w.prev_header == 0 {
            est_bits += GUESS_HEADER_SIZE_BITS
        }
        est_bits += est_bits >> w.log_new_table_penalty
    }
    if storable and ssize <= est_bits {
        w.write_stored_header(input.length(), eof)
        w.write_bytes(input)
        return
    }
    if w.prev_header > 0 {
        let reuse_size = w.literal_encoding.can_encode_len(w.literal_freq[..<256])
        if est_bits < reuse_size {
            w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
            w.prev_header = 0
        }
    }
    if w.prev_header == 0 {
        (w.literal_encoding, w.tmp_lit_encoding) = (w.tmp_lit_encoding, w.literal_encoding)
        w.generate_codegen(NUM_LITERALS, NUM_OFFSETS, w.literal_encoding, huff_offset())
        w.codegen_encoding.generate(w.codegen_freq[..], 7)
        let num_codegens = w.codegens()
        w.write_dynamic_header(NUM_LITERALS, NUM_OFFSETS, num_codegens, eof)
        w.wrote_huffman = true
        (w.prev_header, _) = w.header_size()
    }
    let encoding = w.literal_encoding.codes[..<256]
    let mutable bits = w.bits
    let mutable nbits = w.nbits
    let mutable nbytes = w.nbytes
    while input.length() > 3 {
        if nbits >= 8 {
            let n = nbits >> 3
            store_le64(w.bytes[nbytes..], bits)
            bits >>= (n * 8) & 63
            nbits -= n * 8
            nbytes += n
        }
        if nbytes >= BUFFER_FLUSH_SIZE {
            if w.err != nil {
                nbytes = 0
                return
            }
            (_, w.err) = w.writer.write(w.bytes[..<nbytes])
            nbytes = 0
        }
        let a = encoding[input[0]]
        let b = encoding[input[1]]
        bits |= a.code64() << (nbits & 63)
        bits |= b.code64() << ((nbits + a.len()) & 63)
        let c = encoding[input[2]]
        nbits += b.len() + a.len()
        bits |= c.code64() << (nbits & 63)
        nbits += c.len()
        input = input[3..]
    }
    for t in input {
        if nbits >= 48 {
            store_le64(w.bytes[nbytes..], bits)
            bits >>= 48
            nbits -= 48
            nbytes += 6
            if nbytes >= BUFFER_FLUSH_SIZE {
                if w.err != nil {
                    nbytes = 0
                    return
                }
                (_, w.err) = w.writer.write(w.bytes[..<nbytes])
                nbytes = 0
            }
        }
        let c = encoding[t]
        bits |= c.code64() << (nbits & 63)
        nbits += c.len()
    }
    (w.bits, w.nbits, w.nbytes) = (bits, nbits, nbytes)
    if w.nbits >= 48 {
        w.flush_bits()
    }
    if eof or sync {
        w.write_code(w.literal_encoding.codes[END_BLOCK_MARKER])
        w.prev_header = 0
        w.wrote_huffman = false
    }
}
