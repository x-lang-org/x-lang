// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package hex implements hexadecimal encoding and decoding.

// Translated from go1.27.5 src/encoding/hex/hex.go
module hex

import errors
import fmt
import io
import slices
import strings

const HEXTABLE = "0123456789abcdef"

const REVERSE_HEX_TABLE = "" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\xff\xff\xff\xff\xff\xff" + "\xff\x0a\x0b\x0c\x0d\x0e\x0f\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\x0a\x0b\x0c\x0d\x0e\x0f\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff" + "\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff"

// encoded_len returns the length of an encoding of n source bytes.
// Specifically, it returns n * 2.
export function encoded_len(n: integer) -> integer {
    return n * 2
}

// encode encodes src into [EncodedLen](src.length())
// bytes of dst. As a convenience, it returns the number
// of bytes written to dst, but this value is always [EncodedLen](src.length()).
// Encode implements hexadecimal encoding.
export function encode(mutable dst: [byte], src: [byte]) -> integer {
    let mutable j = 0
    for v in src {
        dst[j] = HEXTABLE[v >> 4]
        dst[j + 1] = HEXTABLE[v & 0x0f]
        j += 2
    }
    return src.length() * 2
}

// append_encode appends the hexadecimally encoded src to dst
// and returns the extended buffer.
export function append_encode(mutable dst: [byte], src: [byte]) -> [byte] {
    let n = encoded_len(src.length())
    dst = slices::grow(dst, n)
    encode(dst[dst.length()..][..<n], src)
    return dst[..<dst.length() + n]
}

// err_length reports an attempt to decode an odd-length input
// using `decode` or `decode_string`.
// The stream-based Decoder returns `io::err_unexpected_eof` instead of ErrLength.
export let err_length = errors::new("encoding/hex: odd length hex string")

// InvalidByteError values describe errors resulting from an invalid byte in a hex string.
export type InvalidByteError = byte

export function (e: InvalidByteError).error() -> string {
    return fmt::sprintf("encoding/hex: invalid byte: %#U", e as character)
}

// decoded_len returns the length of a decoding of x source bytes.
// Specifically, it returns x / 2.
export function decoded_len(x: integer) -> integer {
    return x / 2
}

// decode decodes src into [DecodedLen](src.length()) bytes,
// returning the actual number of bytes written to dst.
// Decode expects that src contains only hexadecimal
// characters and that src has even length.
// If the input is malformed, Decode returns the number
// of bytes decoded before the error.
export function decode(mutable dst: [byte], src: [byte]) -> (integer, Error) {
    let mutable i = 0
    let mutable j = 0
    while j < src.length() - 1 {
        let p = src[j]
        let q = src[j + 1]
        let a = REVERSE_HEX_TABLE[p]
        let b = REVERSE_HEX_TABLE[q]
        if a > 0x0f {
            return (i, p as InvalidByteError)
        }
        if b > 0x0f {
            return (i, q as InvalidByteError)
        }
        dst[i] = (a << 4) | b
        i += 1
        j += 2
    }
    if src.length() % 2 == 1 {
        if REVERSE_HEX_TABLE[src[j]] > 0x0f {
            return (i, src[j] as InvalidByteError)
        }
        return (i, err_length)
    }
    return (i, nil)
}

// append_decode appends the hexadecimally decoded src to dst
// and returns the extended buffer.
// If the input is malformed, it returns the partially decoded src and an error.
export function append_decode(mutable dst: [byte], src: [byte]) -> ([byte], Error) {
    let mutable n = decoded_len(src.length())
    dst = slices::grow(dst, n)
    let mutable err: Error = nil
    (n, err) = decode(dst[dst.length()..][..<n], src)
    return (dst[..<dst.length() + n], err)
}

// encode_to_string returns the hexadecimal encoding of src.
export function encode_to_string(src: [byte]) -> string {
    let dst = ([byte])::with_length(encoded_len(src.length()))
    encode(dst, src)
    return dst as string
}

// decode_string returns the bytes represented by the hexadecimal string s.
// DecodeString expects that src contains only hexadecimal
// characters and that src has even length.
// If the input is malformed, DecodeString returns
// the bytes decoded before the error.
export function decode_string(s: string) -> ([byte], Error) {
    let dst = ([byte])::with_length(decoded_len(s.length()))
    let (n, err) = decode(dst, s as [byte])
    return (dst[..<n], err)
}

// dump returns a string that contains a hex dump of the given data. The format
// of the hex dump matches the output of `hexdump -C` on the command line.
export function dump(data: [byte]) -> string {
    if data.length() == 0 {
        return ""
    }
    let mutable buf = strings::Builder {}
    buf.grow((1 + (data.length() - 1) / 16) * 79)
    let dumper_1 = dumper(&buf)
    dumper_1.write(data)
    dumper_1.close()
    return buf.string()
}

// BUFFER_SIZE is the number of hexadecimal characters to buffer in encoder and decoder.
const BUFFER_SIZE = 1024

struct Encoder {
    w: io::Writer,
    err: Error,
    out: [byte; BUFFER_SIZE],
}

// new_encoder returns an `io::Writer` that writes lowercase hexadecimal characters to w.
export function new_encoder(w: io::Writer) -> io::Writer {
    return &Encoder { w: w }
}

export function (mutable e: &Encoder).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    while p.length() > 0 and e.err == nil {
        let mutable chunk_size = BUFFER_SIZE / 2
        if p.length() < chunk_size {
            chunk_size = p.length()
        }
        let mutable written: integer = 0
        let encoded = encode(e.out[..], p[..<chunk_size])
        (written, e.err) = e.w.write(e.out[..<encoded])
        n += written / 2
        p = p[chunk_size..]
    }
    return (n, e.err)
}

struct Decoder {
    r: io::Reader,
    err: Error,
    in: [byte],
    arr: [byte; BUFFER_SIZE],
}

// new_decoder returns an `io::Reader` that decodes hexadecimal characters from r.
// NewDecoder expects that r contain only an even number of hexadecimal characters.
export function new_decoder(r: io::Reader) -> io::Reader {
    return &Decoder { r: r }
}

export function (mutable d: &Decoder).read(mutable p: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    if d.in.length() < 2 and d.err == nil {
        let mutable num_copy: integer = 0
        let mutable num_read: integer = 0
        num_copy = d.arr[..].copy_from(d.in)
        (num_read, d.err) = d.r.read(d.arr[num_copy..])
        d.in = d.arr[..<num_copy + num_read]
        if d.err == io::eof and d.in.length() % 2 != 0 {
            {
                let a = REVERSE_HEX_TABLE[d.in[d.in.length() - 1]]
                if a > 0x0f {
                    d.err = d.in[d.in.length() - 1] as InvalidByteError
                } else {
                    d.err = io::err_unexpected_eof
                }
            }
        }
    }
    {
        let num_avail = d.in.length() / 2
        if p.length() > num_avail {
            p = p[..<num_avail]
        }
    }
    let mutable num_dec: integer = 0
    (num_dec, err) = decode(p, d.in[..<p.length() * 2])
    d.in = d.in[2 * num_dec..]
    if err != nil {
        (d.in, d.err) = (nil, err)
    }
    if d.in.length() < 2 {
        return (num_dec, d.err)
    }
    return (num_dec, nil)
}

// dumper returns a `io::WriteCloser` that writes a hex dump of all written data to
// w. The format of the dump matches the output of `hexdump -C` on the command
// line.
export function dumper(w: io::Writer) -> io::WriteCloser {
    return &Dumper { w: w }
}

struct Dumper {
    w: io::Writer,
    right_chars: [byte; 18],
    buf: [byte; 14],
    used: integer,
    n: uint,
    closed: boolean,
}

function to_char(b: byte) -> byte {
    if b < 32 or b > 126 {
        return '.'
    }
    return b
}

export function (mutable h: &Dumper).write(data: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if h.closed {
        return (0, errors::new("encoding/hex: dumper closed"))
    }
    for i in 0..<data.length() {
        if h.used == 0 {
            h.buf[0] = (h.n >> 24) as byte
            h.buf[1] = (h.n >> 16) as byte
            h.buf[2] = (h.n >> 8) as byte
            h.buf[3] = h.n as byte
            encode(h.buf[4..], h.buf[..<4])
            h.buf[12] = ' '
            h.buf[13] = ' '
            (_, err) = h.w.write(h.buf[4..])
            if err != nil {
                return (n, err)
            }
        }
        encode(h.buf[..], data[i..<i + 1])
        h.buf[2] = ' '
        let mutable l = 3
        if h.used == 7 {
            h.buf[3] = ' '
            l = 4
        } else if h.used == 15 {
            h.buf[3] = ' '
            h.buf[4] = '|'
            l = 5
        }
        (_, err) = h.w.write(h.buf[..<l])
        if err != nil {
            return (n, err)
        }
        n += 1
        h.right_chars[h.used] = to_char(data[i])
        h.used += 1
        h.n += 1
        if h.used == 16 {
            h.right_chars[16] = '|'
            h.right_chars[17] = '\n'
            (_, err) = h.w.write(h.right_chars[..])
            if err != nil {
                return (n, err)
            }
            h.used = 0
        }
    }
    return (n, err)
}

export function (mutable h: &Dumper).close() -> Error {
    let mutable err: Error = nil
    if h.closed {
        return err
    }
    h.closed = true
    if h.used == 0 {
        return err
    }
    h.buf[0] = ' '
    h.buf[1] = ' '
    h.buf[2] = ' '
    h.buf[3] = ' '
    h.buf[4] = '|'
    let n_bytes = h.used
    while h.used < 16 {
        let mutable l = 3
        if h.used == 7 {
            l = 4
        } else if h.used == 15 {
            l = 5
        }
        (_, err) = h.w.write(h.buf[..<l])
        if err != nil {
            return err
        }
        h.used += 1
    }
    h.right_chars[n_bytes] = '|'
    h.right_chars[n_bytes + 1] = '\n'
    (_, err) = h.w.write(h.right_chars[..<n_bytes + 2])
    return err
}
