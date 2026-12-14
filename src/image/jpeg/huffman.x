// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/jpeg/huffman.go
module jpeg

import io

// MAX_CODE_LENGTH is the maximum (inclusive) number of bits in a Huffman code.
const MAX_CODE_LENGTH = 16

// MAX_N_CODES is the maximum (inclusive) number of codes in a Huffman tree.
const MAX_N_CODES = 256

// LUT_SIZE is the log-2 size of the Huffman decoder's look-up table.
const LUT_SIZE = 8

// Huffman is a Huffman decoder, specified in section C.
struct Huffman {
    n_codes: int32,
    lut: [uint16; 1 << LUT_SIZE],
    vals: [uint8; MAX_N_CODES],
    min_codes: [int32; MAX_CODE_LENGTH],
    max_codes: [int32; MAX_CODE_LENGTH],
    vals_indices: [int32; MAX_CODE_LENGTH],
}

// err_short_huffman_data means that an unexpected EOF occurred while decoding
// Huffman data.
let err_short_huffman_data = "short Huffman data" as FormatError

// Decoder.ensure_n_bits reads bytes from the byte buffer to ensure that d.bits.n is at
// least n. For best performance (avoiding function calls inside hot loops),
// the caller is the one responsible for first checking that d.bits.n < n.
function (mutable d: &Decoder).ensure_n_bits(n: int32) -> Error {
    loop {
        let (c, err) = d.read_byte_stuffed_byte()
        if err != nil {
            if err == io::err_unexpected_eof {
                return err_short_huffman_data
            }
            return err
        }
        d.bits.a = (d.bits.a << 8) | (c as uint32)
        d.bits.n += 8
        if d.bits.m == 0 {
            d.bits.m = 1 << 7
        } else {
            d.bits.m <<= 8
        }
        if d.bits.n >= n {
            break
        }
    }
    return nil
}

// Decoder.receive_extend is the composition of RECEIVE and EXTEND, specified in section
// F.2.2.1.
// It returns the signed integer that's encoded in t bits, where t < 16. The
// possible return values are:
// - t ==  0:   0
// - t ==  1:   -1, +1
// - t ==  2:   -3, -2, +2, +3
// - t ==  3:   -7, -6, -5, -4, +4, +5, +6, +7
// - ...
// - t == 15:   -32767, -32766, ..., -16384, +16384, ..., +32766, +32767
function (mutable d: &Decoder).receive_extend(t: uint8) -> (int32, Error) {
    if d.bits.n < t as int32 {
        {
            let err = d.ensure_n_bits(t as int32)
            if err != nil {
                return (0, err)
            }
        }
    }
    d.bits.n -= t as int32
    d.bits.m >>= t
    let s = (1 as int32) << t
    let mutable x = ((d.bits.a >> (d.bits.n as uint8)) as int32) & (s - 1)
    let sign = (x >> (t - 1)) - 1
    x += sign & ((-1 << t) + 1)
    return (x, nil)
}

// Decoder.process_dht processes a Define Huffman Table marker, and initializes a huffman
// struct from its contents. Specified in section B.2.4.2.
function (mutable d: &Decoder).process_dht(mutable n: integer) -> Error {
    while n > 0 {
        if n < 17 {
            return "DHT has wrong length" as FormatError
        }
        {
            let err = d.read_full(d.tmp[..<17])
            if err != nil {
                return err
            }
        }
        let tc = d.tmp[0] >> 4
        if tc > MAX_TC {
            return "bad Tc value" as FormatError
        }
        let th = d.tmp[0] & 0x0f
        if th > MAX_TH or (d.baseline and th > 1) {
            return "bad Th value" as FormatError
        }
        let mutable h = &d.huff[tc][th]
        h.n_codes = 0
        let mutable n_codes: [int32; MAX_CODE_LENGTH] = ([int32; 16])::zero()
        for i in 0..<n_codes.length() {
            n_codes[i] = d.tmp[i + 1] as int32
            h.n_codes += n_codes[i]
        }
        if h.n_codes == 0 {
            return "Huffman table has zero length" as FormatError
        }
        if h.n_codes > MAX_N_CODES {
            return "Huffman table has excessive length" as FormatError
        }
        n -= (h.n_codes as integer) + 17
        if n < 0 {
            return "DHT has wrong length" as FormatError
        }
        {
            let err = d.read_full(h.vals[..<h.n_codes])
            if err != nil {
                return err
            }
        }
        h.lut[..].clear()
        let mutable x: uint32 = 0
        let mutable code: uint32 = 0
        {
            let mutable i = 0 as uint32
            while i < LUT_SIZE {
                code <<= 1
                {
                    let mutable j = 0 as int32
                    while j < n_codes[i] {
                        let base = (code << (7 - i)) as uint8
                        let lut_value = ((h.vals[x] as uint16) << 8) | ((2 + i) as uint16)
                        {
                            let mutable k = 0 as uint8
                            while k < 1 << (7 - i) {
                                h.lut[base | k] = lut_value
                                k += 1
                            }
                        }
                        code += 1
                        x += 1
                        j += 1
                    }
                }
                i += 1
            }
        }
        let mutable c: int32 = 0
        let mutable index: int32 = 0
        for (i, n) in n_codes {
            if n == 0 {
                h.min_codes[i] = -1
                h.max_codes[i] = -1
                h.vals_indices[i] = -1
            } else {
                h.min_codes[i] = c
                h.max_codes[i] = c + n - 1
                h.vals_indices[i] = index
                c += n
                index += n
            }
            c <<= 1
        }
    }
    return nil
}

// Decoder.decode_huffman returns the next Huffman-coded value from the bit-stream,
// decoded according to h.
function (mutable d: &Decoder).decode_huffman(h: &Huffman) -> (uint8, Error) {
    if h.n_codes == 0 {
        return (0, "uninitialized Huffman table" as FormatError)
    }
    if d.bits.n < 8 {
        {
            let err = d.ensure_n_bits(8)
            if err != nil {
                if err != err_missing_ff00 and err != err_short_huffman_data {
                    return (0, err)
                }
                if d.bytes.n_unreadable != 0 {
                    d.unread_byte_stuffed_byte()
                }
                jump 'slow_path
            }
        }
    }
    {
        let v = h.lut[(d.bits.a >> ((d.bits.n - LUT_SIZE) as uint32)) & 0xff]
        if v != 0 {
            let n = (v & 0xff) - 1
            d.bits.n -= n as int32
            d.bits.m >>= n
            return ((v >> 8) as uint8, nil)
        }
    }
    label 'slow_path:
    let mutable i = 0
    let mutable code = 0 as int32
    while i < MAX_CODE_LENGTH {
        if d.bits.n == 0 {
            {
                let err = d.ensure_n_bits(1)
                if err != nil {
                    return (0, err)
                }
            }
        }
        if d.bits.a & d.bits.m != 0 {
            code |= 1
        }
        d.bits.n -= 1
        d.bits.m >>= 1
        if code <= h.max_codes[i] {
            return (h.vals[h.vals_indices[i] + code - h.min_codes[i]], nil)
        }
        code <<= 1
        i += 1
    }
    return (0, "bad Huffman code" as FormatError)
}

function (mutable d: &Decoder).decode_bit() -> (boolean, Error) {
    if d.bits.n == 0 {
        {
            let err = d.ensure_n_bits(1)
            if err != nil {
                return (false, err)
            }
        }
    }
    let ret = d.bits.a & d.bits.m != 0
    d.bits.n -= 1
    d.bits.m >>= 1
    return (ret, nil)
}

function (mutable d: &Decoder).decode_bits(n: int32) -> (uint32, Error) {
    if d.bits.n < n {
        {
            let err = d.ensure_n_bits(n)
            if err != nil {
                return (0, err)
            }
        }
    }
    let mutable ret = d.bits.a >> ((d.bits.n - n) as uint32)
    ret &= (1 << (n as uint32)) - 1
    d.bits.n -= n
    d.bits.m >>= n as uint32
    return (ret, nil)
}
