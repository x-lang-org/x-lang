// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package base32 implements base32 encoding as specified by RFC 4648.

// Translated from go1.27.5 src/encoding/base32/base32.go
module base32

import io
import slices
import strconv

// An Encoding is a radix 32 encoding/decoding scheme, defined by a
// 32-character alphabet. The most common is the "base32" encoding
// introduced for SASL GSSAPI and standardized in RFC 4648.
// The alternate "base32hex" encoding is used in DNSSEC.
export struct Encoding {
    encode_field: [byte; 32],
    decode_map: [uint8; 256],
    pad_char: character,
}

export const STD_PADDING: character = '='

export const NO_PADDING: character = -1

const DECODE_MAP_INITIALIZE = "" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff"

const INVALID_INDEX = '\xff'

// new_encoding returns a new padded Encoding defined by the given alphabet,
// which must be a 32-byte string that contains unique byte values and
// does not contain the padding character or CR / LF ('\r', '\n').
// The alphabet is treated as a sequence of byte values
// without any special treatment for multi-byte UTF-8.
// The resulting Encoding uses the default padding character ('='),
// which may be changed or disabled via `Encoding.with_padding`.
export function new_encoding(encoder: string) -> &Encoding {
    if encoder.length() != 32 {
        panic("encoding alphabet is not 32-bytes long")
    }
    let mutable e = &Encoding {}
    e.pad_char = STD_PADDING
    e.encode_field[..].copy_from(encoder)
    e.decode_map[..].copy_from(DECODE_MAP_INITIALIZE)
    {
        let mutable i = 0
        while i < encoder.length() {
            when {
                encoder[i] == '\n' or encoder[i] == '\r' => {
                    panic("encoding alphabet contains newline character")
                }
                e.decode_map[encoder[i]] != INVALID_INDEX => {
                    panic("encoding alphabet includes duplicate symbols")
                }
            }
            e.decode_map[encoder[i]] = i as uint8
            i += 1
        }
    }
    return e
}

// std_encoding is the standard base32 encoding, as defined in RFC 4648.
export let std_encoding = new_encoding("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

// hex_encoding is the “Extended Hex Alphabet” defined in RFC 4648.
// It is typically used in DNS.
export let hex_encoding = new_encoding("0123456789ABCDEFGHIJKLMNOPQRSTUV")

// Encoding.with_padding creates a new encoding identical to enc except
// with a specified padding character, or NoPadding to disable padding.
// The padding character must not be '\r' or '\n',
// must not be contained in the encoding's alphabet,
// must not be negative, and must be a character equal or below '\xff'.
// Padding characters above '\x7f' are encoded as their exact byte value
// rather than using the UTF-8 representation of the codepoint.
export function (mutable enc: Encoding).with_padding(padding: character) -> &Encoding {
    when {
        padding < NO_PADDING or padding == '\r' or padding == '\n' or padding > 0xff => {
            panic("invalid padding")
        }
        padding != NO_PADDING and enc.decode_map[padding as byte] != INVALID_INDEX => {
            panic("padding contained in alphabet")
        }
    }
    enc.pad_char = padding
    return &enc
}

// Encoding.encode encodes src using the encoding enc,
// writing [Encoding.EncodedLen](src.length()) bytes to dst.
// The encoding pads the output to a multiple of 8 bytes,
// so Encode is not appropriate for use on individual blocks
// of a large data stream. Use `new_encoder` instead.
export function (enc: &Encoding).encode(mutable dst: [byte], mutable src: [byte]) {
    if src.length() == 0 {
        return
    }
    _ = enc.encode_field
    while src.length() >= 5 {
        let hi = ((src[0] as uint32) << 24) | ((src[1] as uint32) << 16) | ((src[2] as uint32) << 8) | (src[3] as uint32)
        let lo = (hi << 8) | (src[4] as uint32)
        _ = dst[7]
        dst[0] = enc.encode_field[(hi >> 27) & 0x1F]
        dst[1] = enc.encode_field[(hi >> 22) & 0x1F]
        dst[2] = enc.encode_field[(hi >> 17) & 0x1F]
        dst[3] = enc.encode_field[(hi >> 12) & 0x1F]
        dst[4] = enc.encode_field[(hi >> 7) & 0x1F]
        dst[5] = enc.encode_field[(hi >> 2) & 0x1F]
        dst[6] = enc.encode_field[(lo >> 5) & 0x1F]
        dst[7] = enc.encode_field[lo & 0x1F]
        src = src[5..]
        dst = dst[8..]
    }
    if src.length() == 0 {
        return
    }
    let mutable val = 0 as uint32
    when src.length() is {
        4 => {
            val |= src[3] as uint32
            dst[6] = enc.encode_field[(val << 3) & 0x1F]
            dst[5] = enc.encode_field[(val >> 2) & 0x1F]
            {
                val |= (src[2] as uint32) << 8
                dst[4] = enc.encode_field[(val >> 7) & 0x1F]
            }
            {
                val |= (src[1] as uint32) << 16
                dst[3] = enc.encode_field[(val >> 12) & 0x1F]
                dst[2] = enc.encode_field[(val >> 17) & 0x1F]
            }
            {
                val |= (src[0] as uint32) << 24
                dst[1] = enc.encode_field[(val >> 22) & 0x1F]
                dst[0] = enc.encode_field[(val >> 27) & 0x1F]
            }
        }
        3 => {
            val |= (src[2] as uint32) << 8
            dst[4] = enc.encode_field[(val >> 7) & 0x1F]
            {
                val |= (src[1] as uint32) << 16
                dst[3] = enc.encode_field[(val >> 12) & 0x1F]
                dst[2] = enc.encode_field[(val >> 17) & 0x1F]
            }
            {
                val |= (src[0] as uint32) << 24
                dst[1] = enc.encode_field[(val >> 22) & 0x1F]
                dst[0] = enc.encode_field[(val >> 27) & 0x1F]
            }
        }
        2 => {
            val |= (src[1] as uint32) << 16
            dst[3] = enc.encode_field[(val >> 12) & 0x1F]
            dst[2] = enc.encode_field[(val >> 17) & 0x1F]
            {
                val |= (src[0] as uint32) << 24
                dst[1] = enc.encode_field[(val >> 22) & 0x1F]
                dst[0] = enc.encode_field[(val >> 27) & 0x1F]
            }
        }
        1 => {
            val |= (src[0] as uint32) << 24
            dst[1] = enc.encode_field[(val >> 22) & 0x1F]
            dst[0] = enc.encode_field[(val >> 27) & 0x1F]
        }
    }
    if enc.pad_char != NO_PADDING {
        let n_pad = src.length() * 8 / 5 + 1
        {
            let mutable i = n_pad
            while i < 8 {
                dst[i] = enc.pad_char as byte
                i += 1
            }
        }
    }
}

// Encoding.append_encode appends the base32 encoded src to dst
// and returns the extended buffer.
export function (mutable enc: &Encoding).append_encode(mutable dst: [byte], src: [byte]) -> [byte] {
    let n = enc.encoded_len(src.length())
    dst = slices::grow(dst, n)
    enc.encode(dst[dst.length()..][..<n], src)
    return dst[..<dst.length() + n]
}

// Encoding.encode_to_string returns the base32 encoding of src.
export function (mutable enc: &Encoding).encode_to_string(src: [byte]) -> string {
    let buf = ([byte])::with_length(enc.encoded_len(src.length()))
    enc.encode(buf, src)
    return buf as string
}

struct Encoder {
    err: Error,
    enc: &Encoding,
    w: io::Writer,
    buf: [byte; 5],
    nbuf: integer,
    out: [byte; 1024],
}

export function (mutable e: &Encoder).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if e.err != nil {
        return (0, e.err)
    }
    if e.nbuf > 0 {
        let mutable i: integer = 0
        {
            i = 0
            while i < p.length() and e.nbuf < 5 {
                e.buf[e.nbuf] = p[i]
                e.nbuf += 1
                i += 1
            }
        }
        n += i
        p = p[i..]
        if e.nbuf < 5 {
            return (n, err)
        }
        e.enc.encode(e.out[0..], e.buf[0..])
        {
            (_, e.err) = e.w.write(e.out[0..<8])
            if e.err != nil {
                return (n, e.err)
            }
        }
        e.nbuf = 0
    }
    while p.length() >= 5 {
        let mutable nn = e.out.length() / 8 * 5
        if nn > p.length() {
            nn = p.length()
            nn -= nn % 5
        }
        e.enc.encode(e.out[0..], p[0..<nn])
        {
            (_, e.err) = e.w.write(e.out[0..<nn / 5 * 8])
            if e.err != nil {
                return (n, e.err)
            }
        }
        n += nn
        p = p[nn..]
    }
    e.buf[..].copy_from(p)
    e.nbuf = p.length()
    n += p.length()
    return (n, err)
}

// Encoder.close flushes any pending output from the encoder.
// It is an error to call Write after calling Close.
export function (mutable e: &Encoder).close() -> Error {
    if e.err == nil and e.nbuf > 0 {
        e.enc.encode(e.out[0..], e.buf[0..<e.nbuf])
        let encoded_len = e.enc.encoded_len(e.nbuf)
        e.nbuf = 0
        (_, e.err) = e.w.write(e.out[0..<encoded_len])
    }
    return e.err
}

// new_encoder returns a new base32 stream encoder. Data written to
// the returned writer will be encoded using enc and then written to w.
// Base32 encodings operate in 5-byte blocks; when finished
// writing, the caller must Close the returned encoder to flush any
// partially written blocks.
export function new_encoder(enc: &Encoding, w: io::Writer) -> io::WriteCloser {
    return &Encoder { enc: enc, w: w }
}

// Encoding.encoded_len returns the length in bytes of the base32 encoding
// of an input buffer of length n.
export function (enc: &Encoding).encoded_len(n: integer) -> integer {
    if enc.pad_char == NO_PADDING {
        return n / 5 * 8 + (n % 5 * 8 + 4) / 5
    }
    return (n + 4) / 5 * 8
}

export type CorruptInputError = int64

export function (e: CorruptInputError).error() -> string {
    return "illegal base32 data at input byte " + strconv::format_int(e as int64, 10)
}

// Encoding.decode_inner is like Decode but returns an additional 'end' value, which
// indicates if end-of-message padding was encountered and thus any
// additional data is an error. This method assumes that src has been
// stripped of all supported whitespace ('\r' and '\n').
function (enc: &Encoding).decode_inner(mutable dst: [byte], mutable src: [byte]) -> (integer, boolean, Error) {
    let mutable n: integer = 0
    let mutable end: boolean = false
    _ = enc.decode_map
    let mutable dsti = 0
    let olen = src.length()
    while src.length() > 0 and not end {
        let mutable dbuf: [byte; 8] = ([byte; 8])::zero()
        let mutable dlen = 8
        {
            let mutable j = 0
            while j < 8 {
                if src.length() == 0 {
                    if enc.pad_char != NO_PADDING {
                        return (n, false, (olen - src.length() - j) as CorruptInputError)
                    }
                    (dlen, end) = (j, true)
                    break
                }
                let in = src[0]
                src = src[1..]
                if in == enc.pad_char as byte and j >= 2 and src.length() < 8 {
                    if src.length() + j < 8 - 1 {
                        return (n, false, olen as CorruptInputError)
                    }
                    {
                        let mutable k = 0
                        while k < 8 - 1 - j {
                            if src.length() > k and src[k] != enc.pad_char as byte {
                                return (n, false, (olen - src.length() + k - 1) as CorruptInputError)
                            }
                            k += 1
                        }
                    }
                    (dlen, end) = (j, true)
                    if dlen == 1 or dlen == 3 or dlen == 6 {
                        return (n, false, (olen - src.length() - 1) as CorruptInputError)
                    }
                    break
                }
                dbuf[j] = enc.decode_map[in]
                if dbuf[j] == 0xFF {
                    return (n, false, (olen - src.length() - 1) as CorruptInputError)
                }
                j += 1
            }
        }
        when dlen is {
            8 => {
                dst[dsti + 4] = (dbuf[6] << 5) | dbuf[7]
                n += 1
                {
                    dst[dsti + 3] = (dbuf[4] << 7) | (dbuf[5] << 2) | (dbuf[6] >> 3)
                    n += 1
                }
                {
                    dst[dsti + 2] = (dbuf[3] << 4) | (dbuf[4] >> 1)
                    n += 1
                }
                {
                    dst[dsti + 1] = (dbuf[1] << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4)
                    n += 1
                }
                {
                    dst[dsti + 0] = (dbuf[0] << 3) | (dbuf[1] >> 2)
                    n += 1
                }
            }
            7 => {
                dst[dsti + 3] = (dbuf[4] << 7) | (dbuf[5] << 2) | (dbuf[6] >> 3)
                n += 1
                {
                    dst[dsti + 2] = (dbuf[3] << 4) | (dbuf[4] >> 1)
                    n += 1
                }
                {
                    dst[dsti + 1] = (dbuf[1] << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4)
                    n += 1
                }
                {
                    dst[dsti + 0] = (dbuf[0] << 3) | (dbuf[1] >> 2)
                    n += 1
                }
            }
            5 => {
                dst[dsti + 2] = (dbuf[3] << 4) | (dbuf[4] >> 1)
                n += 1
                {
                    dst[dsti + 1] = (dbuf[1] << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4)
                    n += 1
                }
                {
                    dst[dsti + 0] = (dbuf[0] << 3) | (dbuf[1] >> 2)
                    n += 1
                }
            }
            4 => {
                dst[dsti + 1] = (dbuf[1] << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4)
                n += 1
                {
                    dst[dsti + 0] = (dbuf[0] << 3) | (dbuf[1] >> 2)
                    n += 1
                }
            }
            2 => {
                dst[dsti + 0] = (dbuf[0] << 3) | (dbuf[1] >> 2)
                n += 1
            }
        }
        dsti += 5
    }
    return (n, end, nil)
}

// Encoding.decode decodes src using the encoding enc. It writes at most
// [Encoding.DecodedLen](src.length()) bytes to dst and returns the number of bytes
// written. The caller must ensure that dst is large enough to hold all
// the decoded data. If src contains invalid base32 data, it will return the
// number of bytes successfully written and `CorruptInputError`.
// Newline characters (\r and \n) are ignored.
export function (mutable enc: &Encoding).decode(dst: [byte], src: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let buf = ([byte])::with_length(src.length())
    let l = strip_newlines(buf, src)
    (n, _, err) = enc.decode_inner(dst, buf[..<l])
    return (n, err)
}

// Encoding.append_decode appends the base32 decoded src to dst
// and returns the extended buffer.
// If the input is malformed, it returns the partially decoded src and an error.
// New line characters (\r and \n) are ignored.
export function (mutable enc: &Encoding).append_decode(mutable dst: [byte], src: [byte]) -> ([byte], Error) {
    let mutable n = src.length()
    while n > 0 and src[n - 1] as character == enc.pad_char {
        n -= 1
    }
    n = decoded_len(n, NO_PADDING)
    dst = slices::grow(dst, n)
    let mutable err: Error = nil
    (n, err) = enc.decode(dst[dst.length()..][..<n], src)
    return (dst[..<dst.length() + n], err)
}

// Encoding.decode_string returns the bytes represented by the base32 string s.
// If the input is malformed, it returns the partially decoded data and
// `CorruptInputError`. New line characters (\r and \n) are ignored.
export function (mutable enc: &Encoding).decode_string(s: string) -> ([byte], Error) {
    let buf = s as [byte]
    let l = strip_newlines(buf, buf)
    let (n, _, err) = enc.decode_inner(buf, buf[..<l])
    return (buf[..<n], err)
}

struct Decoder {
    err: Error,
    enc: &Encoding,
    r: io::Reader,
    end: boolean,
    buf: [byte; 1024],
    nbuf: integer,
    out: [byte],
    outbuf: [byte; 1024 / 8 * 5],
}

function read_encoded_data(r: io::Reader, buf: [byte], min: integer, expects_padding: boolean) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    while n < min and err == nil {
        let mutable nn: integer = 0
        (nn, err) = r.read(buf[n..])
        n += nn
    }
    if n < min and n > 0 and err == io::eof {
        err = io::err_unexpected_eof
    }
    if expects_padding and min < 8 and n == 0 and err == io::eof {
        err = io::err_unexpected_eof
    }
    return (n, err)
}

export function (mutable d: &Decoder).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if d.out.length() > 0 {
        n = p.copy_from(d.out)
        d.out = d.out[n..]
        if d.out.length() == 0 {
            return (n, d.err)
        }
        return (n, nil)
    }
    if d.err != nil {
        return (0, d.err)
    }
    let mutable nn = (p.length() + 4) / 5 * 8
    if nn < 8 {
        nn = 8
    }
    if nn > d.buf.length() {
        nn = d.buf.length()
    }
    let mutable min: integer = 0
    let mutable expects_padding: boolean = false
    if d.enc.pad_char == NO_PADDING {
        min = 1
        expects_padding = false
    } else {
        min = 8 - d.nbuf
        expects_padding = true
    }
    (nn, d.err) = read_encoded_data(d.r, d.buf[d.nbuf..<nn], min, expects_padding)
    d.nbuf += nn
    if d.nbuf < min {
        return (0, d.err)
    }
    if nn > 0 and d.end {
        return (0, 0 as CorruptInputError)
    }
    let mutable nr: integer = 0
    if d.enc.pad_char == NO_PADDING {
        nr = d.nbuf
    } else {
        nr = d.nbuf / 8 * 8
    }
    let mutable nw = d.enc.decoded_len(d.nbuf)
    if nw > p.length() {
        (nw, d.end, err) = d.enc.decode_inner(d.outbuf[0..], d.buf[0..<nr])
        d.out = d.outbuf[0..<nw]
        n = p.copy_from(d.out)
        d.out = d.out[n..]
    } else {
        (n, d.end, err) = d.enc.decode_inner(p, d.buf[0..<nr])
    }
    d.nbuf -= nr
    {
        let mutable i = 0
        while i < d.nbuf {
            d.buf[i] = d.buf[i + nr]
            i += 1
        }
    }
    if err != nil and (d.err == nil or d.err == io::eof) {
        d.err = err
    }
    if d.out.length() > 0 {
        return (n, nil)
    }
    return (n, d.err)
}

struct NewlineFilteringReader {
    wrapped: io::Reader,
}

// strip_newlines removes newline characters and returns the number
// of non-newline characters copied to dst.
function strip_newlines(mutable dst: [byte], src: [byte]) -> integer {
    let mutable offset = 0
    for b in src {
        if b == '\r' or b == '\n' {
            continue
        }
        dst[offset] = b
        offset += 1
    }
    return offset
}

export function (r: &NewlineFilteringReader).read(p: [byte]) -> (integer, Error) {
    let (mutable n, mutable err) = r.wrapped.read(p)
    while n > 0 {
        let s = p[0..<n]
        let offset = strip_newlines(s, s)
        if err != nil or offset > 0 {
            return (offset, err)
        }
        (n, err) = r.wrapped.read(p)
    }
    return (n, err)
}

// new_decoder constructs a new base32 stream decoder.
export function new_decoder(enc: &Encoding, r: io::Reader) -> io::Reader {
    return &Decoder { enc: enc, r: &NewlineFilteringReader { wrapped: r } }
}

// Encoding.decoded_len returns the maximum length in bytes of the decoded data
// corresponding to n bytes of base32-encoded data.
export function (enc: &Encoding).decoded_len(n: integer) -> integer {
    return decoded_len(n, enc.pad_char)
}

function decoded_len(n: integer, pad_char: character) -> integer {
    if pad_char == NO_PADDING {
        return n / 8 * 5 + n % 8 * 5 / 8
    }
    return n / 8 * 5
}
