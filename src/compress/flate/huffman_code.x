// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/huffman_code.go
module flate

import math
import math.bits
import slices
import sync

const MAX_BITS_LIMIT = 16

// number of valid literals
const LITERAL_COUNT = 286

// Hcode is a huffman code with a bit code and bit length.
type Hcode = uint32

// Hcode.len returns the length of the code in bits.
function (h: Hcode).len() -> uint8 {
    return h as uint8
}

// Hcode.code64 returns the code as a uint64.
function (h: Hcode).code64() -> uint64 {
    return (h >> 8) as uint64
}

// Hcode.zero returns true if the code is unset.
function (h: Hcode).zero() -> boolean {
    return h == 0
}

// Hcode.set sets the code and length of an hcode.
function (mutable h: &Hcode).set(code: uint16, length: uint8) {
    *h = newhcode(code, length)
}

// newhcode combines a code and length into an hcode.
function newhcode(code: uint16, length: uint8) -> Hcode {
    return (length as Hcode) | ((code as Hcode) << 8)
}

// HuffmanEncoder provides a fast way to generate Huffman codes for a given
// frequency table.  It is based on the algorithm described in RFC 1951,
// section 3.2.2.
struct HuffmanEncoder {
    codes: [Hcode],
    bit_count: [int32; 17],
    freqcache: [LiteralNode; LITERAL_COUNT + 1],
}

// new_huffman_encoder returns a new huffmanEncoder with the given size.
function new_huffman_encoder(size: integer) -> &HuffmanEncoder {
    let c = bits::len32((size - 1) as uint32) as uint
    return &HuffmanEncoder { codes: ([Hcode])::with_length_and_capacity(size, 1 << c) }
}

// LiteralNode represents a literal node in the huffman tree.
struct LiteralNode {
    literal: uint16,
    freq: uint16,
}

// max_node returns a literalNode with the maximum possible literal and frequency.
function max_node() -> LiteralNode {
    return LiteralNode { literal: math::MAX_UINT16, freq: math::MAX_UINT16 }
}

// A levelInfo describes the state of the constructed tree for a given depth.
struct LevelInfo {
    level: int32,
    last_freq: int32,
    next_char_freq: int32,
    next_pair_freq: int32,
    needed: int32,
}

// reverse_bits returns the b-bit reversal of x.
// It shifts x into the top b bits, reverses all 16, leaving the result in the low b bits.
function reverse_bits(x: uint16, b: byte) -> uint16 {
    return bits::reverse16(x << ((16 - b) & 15))
}

// generate_fixed_literal_encoding returns the encoder for the fixed literal table.
function generate_fixed_literal_encoding() -> &HuffmanEncoder {
    let h = new_huffman_encoder(LITERAL_COUNT)
    let mutable codes = h.codes
    let mutable ch: uint16 = 0
    {
        let mutable _range_k: uint16 = 0
        while _range_k < LITERAL_COUNT as uint16 {
            ch = _range_k
            let mutable bits: uint16 = 0
            let mutable size: uint8 = 0
            when {
                ch < 144 => {
                    bits = ch + 48
                    size = 8
                }
                ch < 256 => {
                    bits = ch + 400 - 144
                    size = 9
                }
                ch < 280 => {
                    bits = ch - 256
                    size = 7
                }
                _ => {
                    bits = ch + 192 - 280
                    size = 8
                }
            }
            codes[ch] = newhcode(reverse_bits(bits, size), size)
            _range_k += 1
        }
    }
    return h
}

function generate_fixed_offset_encoding() -> &HuffmanEncoder {
    let h = new_huffman_encoder(30)
    let mutable codes = h.codes
    for ch in 0..<codes.length() {
        codes[ch] = newhcode(reverse_bits(ch as uint16, 5), 5)
    }
    return h
}

let fixed_literal_encoding = sync::once_value(generate_fixed_literal_encoding)

let fixed_offset_encoding = sync::once_value(generate_fixed_offset_encoding)

// HuffmanEncoder.bit_length returns the number of bits needed to encode freq.
function (h: &HuffmanEncoder).bit_length(freq: [uint16]) -> integer {
    let mutable total: integer = 0
    for (i, f) in freq {
        if f != 0 {
            total += (f as integer) * (h.codes[i].len() as integer)
        }
    }
    return total
}

// HuffmanEncoder.bit_length_raw will return the number of bits needed to encode b.
// For unset codes 1 bit/entry will be added.
function (h: &HuffmanEncoder).bit_length_raw(b: [byte]) -> integer {
    let mutable total: integer = 0
    for f in b {
        total += max(1, h.codes[f].len() as integer)
    }
    return total
}

// HuffmanEncoder.can_encode_len returns the number of bits to encode freq.
// It returns math.MaxInt32 if freq cannot be encoded.
function (h: &HuffmanEncoder).can_encode_len(freq: [uint16]) -> integer {
    let mutable total: integer = 0
    for (i, f) in freq {
        if f != 0 {
            let code = h.codes[i]
            if code.zero() {
                return math::MAX_INT32
            }
            total += (f as integer) * (code.len() as integer)
        }
    }
    return total
}

// HuffmanEncoder.bit_counts returns an integer slice in which slice[i] is the number
// of literals that should be encoded using i bits.
// This method is only called when list.length() >= 3.
// The cases of 0, 1, and 2 literals are handled by special case code.
// list is an array of the literals with non-zero frequencies
// and their associated frequencies. The array is in order of increasing
// frequency and has as its last element a special element with frequency
// MaxInt32.
// maxBits is the maximum number of bits that should be used to encode any literal.
// It must be less than 16.
function (h: &HuffmanEncoder).bit_counts(mutable list: [LiteralNode], mutable max_bits: int32) -> [int32] {
    if max_bits >= MAX_BITS_LIMIT {
        panic("flate: maxBits too large")
    }
    let n = list.length() as int32
    list = list[0..<n + 1]
    list[n] = max_node()
    if max_bits > n - 1 {
        max_bits = n - 1
    }
    let mutable levels: [LevelInfo; MAX_BITS_LIMIT] = ([LevelInfo; 16])::zero()
    let mutable leaf_counts: [[int32; MAX_BITS_LIMIT]; MAX_BITS_LIMIT] = ([[int32; 16]; 16])::zero()
    _ = list[2]
    {
        let mutable level = 1 as int32
        while level <= max_bits {
            levels[level] = LevelInfo {
                level: level,
                last_freq: list[1].freq as int32,
                next_char_freq: list[2].freq as int32,
                next_pair_freq: (list[0].freq as int32) + (list[1].freq as int32),
            }
            leaf_counts[level][level] = 2
            if level == 1 {
                levels[level].next_pair_freq = math::MAX_INT32
            }
            level += 1
        }
    }
    levels[max_bits].needed = 2 * n - 4
    let mutable level = max_bits as uint32
    while level < 16 {
        let mutable l = &levels[level]
        if l.next_pair_freq == math::MAX_INT32 and l.next_char_freq == math::MAX_INT32 {
            l.needed = 0
            levels[level + 1].next_pair_freq = math::MAX_INT32
            level += 1
            continue
        }
        let prev_freq = l.last_freq
        if l.next_char_freq < l.next_pair_freq {
            let n = leaf_counts[level][level] + 1
            l.last_freq = l.next_char_freq
            leaf_counts[level][level] = n
            let e = list[n]
            if e.literal < math::MAX_UINT16 {
                l.next_char_freq = e.freq as int32
            } else {
                l.next_char_freq = math::MAX_INT32
            }
        } else {
            l.last_freq = l.next_pair_freq
            let save = leaf_counts[level][level]
            leaf_counts[level] = leaf_counts[level - 1]
            leaf_counts[level][level] = save
            levels[l.level - 1].needed = 2
        }
        {
            l.needed -= 1
            if l.needed == 0 {
                if l.level == max_bits {
                    break
                }
                levels[l.level + 1].next_pair_freq = prev_freq + l.last_freq
                level += 1
            } else {
                while levels[level - 1].needed > 0 {
                    level -= 1
                }
            }
        }
    }
    if leaf_counts[max_bits][max_bits] != n {
        panic("leafCounts[maxBits][maxBits] != n")
    }
    let mutable bit_count = h.bit_count[..<max_bits + 1]
    let mutable bits = 1
    let counts = &leaf_counts[max_bits]
    {
        let mutable level = max_bits
        while level > 0 {
            bit_count[bits] = counts[level] - counts[level - 1]
            bits += 1
            level -= 1
        }
    }
    return bit_count
}

// HuffmanEncoder.assign_encoding_and_size assigns bit counts and encodings to the leaves
// as specified in RFC 1951 3.2.2.
function (mutable h: &HuffmanEncoder).assign_encoding_and_size(bit_count: [int32], mutable list: [LiteralNode]) {
    let mutable code = 0 as uint16
    for (n, bits) in bit_count {
        code <<= 1
        if n == 0 or bits == 0 {
            continue
        }
        let chunk = list[list.length() - (bits as integer)..]
        slices::sort_func(chunk, function(a: LiteralNode, b: LiteralNode) -> integer {
            return (a.literal as integer) - (b.literal as integer)
        })
        for node in chunk {
            h.codes[node.literal] = newhcode(reverse_bits(code, n as uint8), n as uint8)
            code += 1
        }
        list = list[0..<list.length() - (bits as integer)]
    }
}

// HuffmanEncoder.generate rewrites h to be the Huffman code for the given frequency count.
// freq[i] is the frequency of literal i, and maxBits is the maximum number
// of bits to use for any literal.
function (mutable h: &HuffmanEncoder).generate(freq: [uint16], max_bits: int32) {
    let mutable list = h.freqcache[..<freq.length() + 1]
    let mutable codes = h.codes[..<freq.length()]
    let mutable count = 0
    for (i, f) in freq {
        if f != 0 {
            list[count] = LiteralNode { literal: i as uint16, freq: f }
            count += 1
        } else {
            codes[i] = 0
        }
    }
    list[count] = LiteralNode {}
    list = list[..<count]
    if count <= 2 {
        for (i, node) in list {
            h.codes[node.literal].set(i as uint16, 1)
        }
        return
    }
    slices::sort_func(list, function(a: LiteralNode, b: LiteralNode) -> integer {
        return ((a.freq as integer) << 10) + (a.literal as integer) - (((b.freq as integer) << 10) + (b.literal as integer))
    })
    let bit_count = h.bit_counts(list, max_bits)
    h.assign_encoding_and_size(bit_count, list)
}

function histogram(b: [byte], mutable h: [uint16]) {
    if b.length() >= 8 << 10 {
        histogram_split(b, h)
        return
    }
    h = h[..<256]
    for t in b {
        h[t] += 1
    }
}

function histogram_split(mutable b: [byte], mutable h: [uint16]) {
    h = h[..<256]
    while b.length() & 3 != 0 {
        h[b[0]] += 1
        b = b[1..]
    }
    let n = b.length() / 4
    let x = b[..<n]
    let mutable y = b[n..]
    let mutable z = b[n + n..]
    let mutable w = b[n + n + n..]
    (y, z, w) = (y[..<x.length()], z[..<x.length()], w[..<x.length()])
    for (i, t) in x {
        let mutable v0 = &h[t]
        let mutable v1 = &h[y[i]]
        let mutable v2 = &h[z[i]]
        let mutable v3 = &h[w[i]]
        *v0 += 1
        *v1 += 1
        *v2 += 1
        *v3 += 1
    }
}
