// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package base64 implements base64 encoding as specified by RFC 4648.

// Translated from go1.27.5 src/encoding/base64/base64.go
module base64

import internal.byteorder
import io
import slices
import strconv

// An Encoding is a radix 64 encoding/decoding scheme, defined by a
// 64-character alphabet. The most common encoding is the "base64"
// encoding defined in RFC 4648 and used in MIME (RFC 2045) and PEM
// (RFC 1421).  RFC 4648 also defines an alternate encoding, which is
// the standard encoding with - and _ substituted for + and /.
export struct Encoding {
    encode_field: [byte; 64],
    decode_map: [uint8; 256],
    pad_char: character,
    strict_field: boolean,
}

export const STD_PADDING: character = '='

export const NO_PADDING: character = -1

const DECODE_MAP_INITIALIZE = "" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff"

const INVALID_INDEX = '\xff'

// new_encoding returns a new padded Encoding defined by the given alphabet,
// which must be a 64-byte string that contains unique byte values and
// does not contain the padding character or CR / LF ('\r', '\n').
// The alphabet is treated as a sequence of byte values
// without any special treatment for multi-byte UTF-8.
// The resulting Encoding uses the default padding character ('='),
// which may be changed or disabled via `Encoding.with_padding`.
export function new_encoding(encoder: string) -> &Encoding {
    if encoder.length() != 64 {
        panic("encoding alphabet is not 64-bytes long")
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

// Encoding.with_padding creates a new encoding identical to enc except
// with a specified padding character, or `NO_PADDING` to disable padding.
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

// Encoding.strict creates a new encoding identical to enc except with
// strict decoding enabled. In this mode, the decoder requires that
// trailing padding bits are zero, as described in RFC 4648 section 3.5.
// Note that the input is still malleable, as new line characters
// (CR and LF) are still ignored.
export function (mutable enc: Encoding).strict() -> &Encoding {
    enc.strict_field = true
    return &enc
}

// std_encoding is the standard base64 encoding, as defined in RFC 4648.
export let std_encoding = new_encoding("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

// url_encoding is the alternate base64 encoding defined in RFC 4648.
// It is typically used in URLs and file names.
export let url_encoding = new_encoding("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")

// raw_std_encoding is the standard raw, unpadded base64 encoding,
// as defined in RFC 4648 section 3.2.
// This is the same as `std_encoding` but omits padding characters.
export let raw_std_encoding = std_encoding.with_padding(NO_PADDING)

// raw_url_encoding is the unpadded alternate base64 encoding defined in RFC 4648.
// It is typically used in URLs and file names.
// This is the same as `url_encoding` but omits padding characters.
export let raw_url_encoding = url_encoding.with_padding(NO_PADDING)

// Encoding.encode encodes src using the encoding enc,
// writing [Encoding.EncodedLen](src.length()) bytes to dst.
// The encoding pads the output to a multiple of 4 bytes,
// so Encode is not appropriate for use on individual blocks
// of a large data stream. Use `new_encoder` instead.
export function (enc: &Encoding).encode(mutable dst: [byte], mutable src: [byte]) {
    if src.length() == 0 {
        return
    }
    _ = enc.encode_field
    while src.length() >= 3 {
        let val = ((src[0] as uint) << 16) | ((src[1] as uint) << 8) | (src[2] as uint)
        _ = dst[3]
        dst[0] = enc.encode_field[(val >> 18) & 0x3F]
        dst[1] = enc.encode_field[(val >> 12) & 0x3F]
        dst[2] = enc.encode_field[(val >> 6) & 0x3F]
        dst[3] = enc.encode_field[val & 0x3F]
        src = src[3..]
        dst = dst[4..]
    }
    when src.length() is {
        0 => {
            return
        }
        1 => {
            let val = (src[0] as uint) << 16
            dst[0] = enc.encode_field[(val >> 18) & 0x3F]
            dst[1] = enc.encode_field[(val >> 12) & 0x3F]
            if enc.pad_char != NO_PADDING {
                dst[2] = enc.pad_char as byte
                dst[3] = enc.pad_char as byte
            }
        }
        2 => {
            let val = ((src[0] as uint) << 16) | ((src[1] as uint) << 8)
            dst[0] = enc.encode_field[(val >> 18) & 0x3F]
            dst[1] = enc.encode_field[(val >> 12) & 0x3F]
            dst[2] = enc.encode_field[(val >> 6) & 0x3F]
            if enc.pad_char != NO_PADDING {
                dst[3] = enc.pad_char as byte
            }
        }
    }
}

// Encoding.append_encode appends the base64 encoded src to dst
// and returns the extended buffer.
export function (mutable enc: &Encoding).append_encode(mutable dst: [byte], src: [byte]) -> [byte] {
    let n = enc.encoded_len(src.length())
    dst = slices::grow(dst, n)
    enc.encode(dst[dst.length()..][..<n], src)
    return dst[..<dst.length() + n]
}

// Encoding.encode_to_string returns the base64 encoding of src.
export function (mutable enc: &Encoding).encode_to_string(src: [byte]) -> string {
    let buf = ([byte])::with_length(enc.encoded_len(src.length()))
    enc.encode(buf, src)
    return buf as string
}

struct Encoder {
    err: Error,
    enc: &Encoding,
    w: io::Writer,
    buf: [byte; 3],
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
            while i < p.length() and e.nbuf < 3 {
                e.buf[e.nbuf] = p[i]
                e.nbuf += 1
                i += 1
            }
        }
        n += i
        p = p[i..]
        if e.nbuf < 3 {
            return (n, err)
        }
        e.enc.encode(e.out[..], e.buf[..])
        {
            (_, e.err) = e.w.write(e.out[..<4])
            if e.err != nil {
                return (n, e.err)
            }
        }
        e.nbuf = 0
    }
    while p.length() >= 3 {
        let mutable nn = e.out.length() / 4 * 3
        if nn > p.length() {
            nn = p.length()
            nn -= nn % 3
        }
        e.enc.encode(e.out[..], p[..<nn])
        {
            (_, e.err) = e.w.write(e.out[0..<nn / 3 * 4])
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
        e.enc.encode(e.out[..], e.buf[..<e.nbuf])
        (_, e.err) = e.w.write(e.out[..<e.enc.encoded_len(e.nbuf)])
        e.nbuf = 0
    }
    return e.err
}

// new_encoder returns a new base64 stream encoder. Data written to
// the returned writer will be encoded using enc and then written to w.
// Base64 encodings operate in 4-byte blocks; when finished
// writing, the caller must Close the returned encoder to flush any
// partially written blocks.
export function new_encoder(enc: &Encoding, w: io::Writer) -> io::WriteCloser {
    return &Encoder { enc: enc, w: w }
}

// Encoding.encoded_len returns the length in bytes of the base64 encoding
// of an input buffer of length n.
export function (enc: &Encoding).encoded_len(n: integer) -> integer {
    if enc.pad_char == NO_PADDING {
        return n / 3 * 4 + (n % 3 * 8 + 5) / 6
    }
    return (n + 2) / 3 * 4
}

export type CorruptInputError = int64

export function (e: CorruptInputError).error() -> string {
    return "illegal base64 data at input byte " + strconv::format_int(e as int64, 10)
}

// Encoding.decode_quantum decodes up to 4 base64 bytes. The received parameters are
// the destination buffer dst, the source buffer src and an index in the
// source buffer si.
// It returns the number of bytes read from src, the number of bytes written
// to dst, and an error, if any.
function (enc: &Encoding).decode_quantum(mutable dst: [byte], src: [byte], mutable si: integer) -> (integer, integer, Error) {
    let mutable err: Error = nil
    let mutable dbuf: [byte; 4] = ([byte; 4])::zero()
    let mutable dlen = 4
    _ = enc.decode_map
    {
        let mutable j = 0
        while j < dbuf.length() {
            if src.length() == si {
                when {
                    j == 0 => {
                        return (si, 0, nil)
                    }
                    j == 1 | enc.pad_char != NO_PADDING => {
                        return (si, 0, (si - j) as CorruptInputError)
                    }
                }
                dlen = j
                break
            }
            let in = src[si]
            si += 1
            let out = enc.decode_map[in]
            if out != 0xff {
                dbuf[j] = out
                j += 1
                continue
            }
            if in == '\n' or in == '\r' {
                j -= 1
                j += 1
                continue
            }
            if in as character != enc.pad_char {
                return (si, 0, (si - 1) as CorruptInputError)
            }
            when j is {
                0 | 1 => {
                    return (si, 0, (si - 1) as CorruptInputError)
                }
                2 => {
                    while si < src.length() and (src[si] == '\n' or src[si] == '\r') {
                        si += 1
                    }
                    if si == src.length() {
                        return (si, 0, src.length() as CorruptInputError)
                    }
                    if src[si] as character != enc.pad_char {
                        return (si, 0, (si - 1) as CorruptInputError)
                    }
                    si += 1
                }
            }
            while si < src.length() and (src[si] == '\n' or src[si] == '\r') {
                si += 1
            }
            if si < src.length() {
                err = si as CorruptInputError
            }
            dlen = j
            break
            j += 1
        }
    }
    let val = ((dbuf[0] as uint) << 18) | ((dbuf[1] as uint) << 12) | ((dbuf[2] as uint) << 6) | (dbuf[3] as uint)
    (dbuf[2], dbuf[1], dbuf[0]) = ((val >> 0) as byte, (val >> 8) as byte, (val >> 16) as byte)
    when dlen is {
        4 => {
            dst[2] = dbuf[2]
            dbuf[2] = 0
            {
                dst[1] = dbuf[1]
                if enc.strict_field and dbuf[2] != 0 {
                    return (si, 0, (si - 1) as CorruptInputError)
                }
                dbuf[1] = 0
            }
            {
                dst[0] = dbuf[0]
                if enc.strict_field and (dbuf[1] != 0 or dbuf[2] != 0) {
                    return (si, 0, (si - 2) as CorruptInputError)
                }
            }
        }
        3 => {
            dst[1] = dbuf[1]
            if enc.strict_field and dbuf[2] != 0 {
                return (si, 0, (si - 1) as CorruptInputError)
            }
            dbuf[1] = 0
            {
                dst[0] = dbuf[0]
                if enc.strict_field and (dbuf[1] != 0 or dbuf[2] != 0) {
                    return (si, 0, (si - 2) as CorruptInputError)
                }
            }
        }
        2 => {
            dst[0] = dbuf[0]
            if enc.strict_field and (dbuf[1] != 0 or dbuf[2] != 0) {
                return (si, 0, (si - 2) as CorruptInputError)
            }
        }
    }
    return (si, dlen - 1, err)
}

// Encoding.append_decode appends the base64 decoded src to dst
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

// Encoding.decode_string returns the bytes represented by the base64 string s.
// If the input is malformed, it returns the partially decoded data and
// `CorruptInputError`. New line characters (\r and \n) are ignored.
export function (mutable enc: &Encoding).decode_string(s: string) -> ([byte], Error) {
    let dbuf = ([byte])::with_length(enc.decoded_len(s.length()))
    let (n, err) = enc.decode(dbuf, s as [byte])
    return (dbuf[..<n], err)
}

struct Decoder {
    err: Error,
    read_err: Error,
    enc: &Encoding,
    r: io::Reader,
    buf: [byte; 1024],
    nbuf: integer,
    out: [byte],
    outbuf: [byte; 1024 / 4 * 3],
}

export function (mutable d: &Decoder).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if d.out.length() > 0 {
        n = p.copy_from(d.out)
        d.out = d.out[n..]
        return (n, nil)
    }
    if d.err != nil {
        return (0, d.err)
    }
    while d.nbuf < 4 and d.read_err == nil {
        let mutable nn = p.length() / 3 * 4
        if nn < 4 {
            nn = 4
        }
        if nn > d.buf.length() {
            nn = d.buf.length()
        }
        (nn, d.read_err) = d.r.read(d.buf[d.nbuf..<nn])
        d.nbuf += nn
    }
    if d.nbuf < 4 {
        if d.enc.pad_char == NO_PADDING and d.nbuf > 0 {
            let mutable nw: integer = 0
            (nw, d.err) = d.enc.decode(d.outbuf[..], d.buf[..<d.nbuf])
            d.nbuf = 0
            d.out = d.outbuf[..<nw]
            n = p.copy_from(d.out)
            d.out = d.out[n..]
            if n > 0 or (p.length() == 0 and d.out.length() > 0) {
                return (n, nil)
            }
            if d.err != nil {
                return (0, d.err)
            }
        }
        d.err = d.read_err
        if d.err == io::eof and d.nbuf > 0 {
            d.err = io::err_unexpected_eof
        }
        return (0, d.err)
    }
    let nr = d.nbuf / 4 * 4
    let mutable nw = d.nbuf / 4 * 3
    if nw > p.length() {
        (nw, d.err) = d.enc.decode(d.outbuf[..], d.buf[..<nr])
        d.out = d.outbuf[..<nw]
        n = p.copy_from(d.out)
        d.out = d.out[n..]
    } else {
        (n, d.err) = d.enc.decode(p, d.buf[..<nr])
    }
    d.nbuf -= nr
    d.buf[..<d.nbuf].copy_from(d.buf[nr..])
    return (n, d.err)
}

// Encoding.decode decodes src using the encoding enc. It writes at most
// [Encoding.DecodedLen](src.length()) bytes to dst and returns the number of bytes
// written. The caller must ensure that dst is large enough to hold all
// the decoded data. If src contains invalid base64 data, it will return the
// number of bytes successfully written and `CorruptInputError`.
// New line characters (\r and \n) are ignored.
export function (mutable enc: &Encoding).decode(dst: [byte], src: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if src.length() == 0 {
        return (0, nil)
    }
    _ = enc.decode_map
    let mutable si = 0
    while strconv::INT_SIZE >= 64 and src.length() - si >= 8 and dst.length() - n >= 8 {
        let src2 = src[si..<si + 8]
        {
            let (dn, ok) = assemble64(enc.decode_map[src2[0]], enc.decode_map[src2[1]], enc.decode_map[src2[2]], enc.decode_map[src2[3]], enc.decode_map[src2[4]], enc.decode_map[src2[5]], enc.decode_map[src2[6]], enc.decode_map[src2[7]])
            if ok {
                byteorder::be_put_uint64(dst[n..], dn)
                n += 6
                si += 8
            } else {
                let mutable ninc: integer = 0
                (si, ninc, err) = enc.decode_quantum(dst[n..], src, si)
                n += ninc
                if err != nil {
                    return (n, err)
                }
            }
        }
    }
    while src.length() - si >= 4 and dst.length() - n >= 4 {
        let src2 = src[si..<si + 4]
        {
            let (dn, ok) = assemble32(enc.decode_map[src2[0]], enc.decode_map[src2[1]], enc.decode_map[src2[2]], enc.decode_map[src2[3]])
            if ok {
                byteorder::be_put_uint32(dst[n..], dn)
                n += 3
                si += 4
            } else {
                let mutable ninc: integer = 0
                (si, ninc, err) = enc.decode_quantum(dst[n..], src, si)
                n += ninc
                if err != nil {
                    return (n, err)
                }
            }
        }
    }
    while si < src.length() {
        let mutable ninc: integer = 0
        (si, ninc, err) = enc.decode_quantum(dst[n..], src, si)
        n += ninc
        if err != nil {
            return (n, err)
        }
    }
    return (n, err)
}

// assemble32 assembles 4 base64 digits into 3 bytes.
// Each digit comes from the decode map, and will be 0xff
// if it came from an invalid character.
function assemble32(n1: byte, n2: byte, n3: byte, n4: byte) -> (uint32, boolean) {
    if n1 | n2 | n3 | n4 == 0xff {
        return (0, false)
    }
    return (((n1 as uint32) << 26) | ((n2 as uint32) << 20) | ((n3 as uint32) << 14) | ((n4 as uint32) << 8), true)
}

// assemble64 assembles 8 base64 digits into 6 bytes.
// Each digit comes from the decode map, and will be 0xff
// if it came from an invalid character.
function assemble64(n1: byte, n2: byte, n3: byte, n4: byte, n5: byte, n6: byte, n7: byte, n8: byte) -> (uint64, boolean) {
    if n1 | n2 | n3 | n4 | n5 | n6 | n7 | n8 == 0xff {
        return (0, false)
    }
    return (((n1 as uint64) << 58) | ((n2 as uint64) << 52) | ((n3 as uint64) << 46) | ((n4 as uint64) << 40) | ((n5 as uint64) << 34) | ((n6 as uint64) << 28) | ((n7 as uint64) << 22) | ((n8 as uint64) << 16), true)
}

struct NewlineFilteringReader {
    wrapped: io::Reader,
}

export function (r: &NewlineFilteringReader).read(mutable p: [byte]) -> (integer, Error) {
    let (mutable n, mutable err) = r.wrapped.read(p)
    while n > 0 {
        let mutable offset = 0
        for (i, b) in p[..<n] {
            if b != '\r' and b != '\n' {
                if i != offset {
                    p[offset] = b
                }
                offset += 1
            }
        }
        if offset > 0 {
            return (offset, err)
        }
        (n, err) = r.wrapped.read(p)
    }
    return (n, err)
}

// new_decoder constructs a new base64 stream decoder.
export function new_decoder(enc: &Encoding, r: io::Reader) -> io::Reader {
    return &Decoder { enc: enc, r: &NewlineFilteringReader { wrapped: r } }
}

// Encoding.decoded_len returns the maximum length in bytes of the decoded data
// corresponding to n bytes of base64-encoded data.
export function (enc: &Encoding).decoded_len(n: integer) -> integer {
    return decoded_len(n, enc.pad_char)
}

function decoded_len(n: integer, pad_char: character) -> integer {
    if pad_char == NO_PADDING {
        return n / 4 * 3 + n % 4 * 6 / 8
    }
    return n / 4 * 3
}
