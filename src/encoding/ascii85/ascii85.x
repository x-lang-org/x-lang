// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ascii85 implements the ascii85 data encoding
// as used in the btoa tool and Adobe's PostScript and PDF document formats.

// Translated from go1.27.5 src/encoding/ascii85/ascii85.go
module ascii85

import io
import strconv

// encode encodes src into at most [MaxEncodedLen](src.length())
// bytes of dst, returning the actual number of bytes written.
// The encoding handles 4-byte chunks, using a special encoding
// for the last fragment, so Encode is not appropriate for use on
// individual blocks of a large data stream. Use `new_encoder` instead.
// Often, ascii85-encoded data is wrapped in <~ and ~> symbols.
// Encode does not add these.
export function encode(mutable dst: [byte], mutable src: [byte]) -> integer {
    if src.length() == 0 {
        return 0
    }
    let mutable n = 0
    while src.length() > 0 {
        dst[0] = 0
        dst[1] = 0
        dst[2] = 0
        dst[3] = 0
        dst[4] = 0
        let mutable v: uint32 = 0
        when src.length() is {
            3 => {
                v |= (src[2] as uint32) << 8
                {
                    v |= (src[1] as uint32) << 16
                }
                {
                    v |= (src[0] as uint32) << 24
                }
            }
            2 => {
                v |= (src[1] as uint32) << 16
                {
                    v |= (src[0] as uint32) << 24
                }
            }
            1 => {
                v |= (src[0] as uint32) << 24
            }
            _ => {
                v |= src[3] as uint32
                {
                    v |= (src[2] as uint32) << 8
                }
                {
                    v |= (src[1] as uint32) << 16
                }
                {
                    v |= (src[0] as uint32) << 24
                }
            }
        }
        if v == 0 and src.length() >= 4 {
            dst[0] = 'z'
            dst = dst[1..]
            src = src[4..]
            n += 1
            continue
        }
        {
            let mutable i = 4
            while i >= 0 {
                dst[i] = '!' + ((v % 85) as byte)
                v /= 85
                i -= 1
            }
        }
        let mutable m = 5
        if src.length() < 4 {
            m -= 4 - src.length()
            src = nil
        } else {
            src = src[4..]
        }
        dst = dst[m..]
        n += m
    }
    return n
}

// max_encoded_len returns the maximum length of an encoding of n source bytes.
export function max_encoded_len(n: integer) -> integer {
    return (n + 3) / 4 * 5
}

// new_encoder returns a new ascii85 stream encoder. Data written to
// the returned writer will be encoded and then written to w.
// Ascii85 encodings operate in 32-bit blocks; when finished
// writing, the caller must Close the returned encoder to flush any
// trailing partial block.
export function new_encoder(w: io::Writer) -> io::WriteCloser {
    return &Encoder { w: w }
}

struct Encoder {
    err: Error,
    w: io::Writer,
    buf: [byte; 4],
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
            while i < p.length() and e.nbuf < 4 {
                e.buf[e.nbuf] = p[i]
                e.nbuf += 1
                i += 1
            }
        }
        n += i
        p = p[i..]
        if e.nbuf < 4 {
            return (n, err)
        }
        let nout = encode(e.out[0..], e.buf[0..])
        {
            (_, e.err) = e.w.write(e.out[0..<nout])
            if e.err != nil {
                return (n, e.err)
            }
        }
        e.nbuf = 0
    }
    while p.length() >= 4 {
        let mutable nn = e.out.length() / 5 * 4
        if nn > p.length() {
            nn = p.length()
        }
        nn -= nn % 4
        if nn > 0 {
            let nout = encode(e.out[0..], p[0..<nn])
            {
                (_, e.err) = e.w.write(e.out[0..<nout])
                if e.err != nil {
                    return (n, e.err)
                }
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
        let nout = encode(e.out[0..], e.buf[0..<e.nbuf])
        e.nbuf = 0
        (_, e.err) = e.w.write(e.out[0..<nout])
    }
    return e.err
}

export type CorruptInputError = int64

export function (e: CorruptInputError).error() -> string {
    return "illegal ascii85 data at input byte " + strconv::format_int(e as int64, 10)
}

// decode decodes src into dst, returning both the number
// of bytes written to dst and the number consumed from src.
// If src contains invalid ascii85 data, Decode will return the
// number of bytes successfully written and a `CorruptInputError`.
// Decode ignores space and control characters in src.
// Often, ascii85-encoded data is wrapped in <~ and ~> symbols.
// Decode expects these to have been stripped by the caller.
// If flush is true, Decode assumes that src represents the
// end of the input stream and processes it completely rather
// than wait for the completion of another 32-bit block.
// `new_decoder` wraps an `io::Reader` interface around Decode.
export function decode(mutable dst: [byte], src: [byte], flush: boolean) -> (integer, integer, Error) {
    let mutable ndst: integer = 0
    let mutable nsrc: integer = 0
    let err: Error = nil
    let mutable v: uint32 = 0
    let mutable nb: integer = 0
    for (i, b) in src {
        if dst.length() - ndst < 4 {
            return (ndst, nsrc, err)
        }
        when {
            b <= ' ' => {
                continue
            }
            b == 'z' and nb == 0 => {
                nb = 5
                v = 0
            }
            '!' <= b and b <= 'u' => {
                v = v * 85 + ((b - '!') as uint32)
                nb += 1
            }
            _ => {
                return (0, 0, i as CorruptInputError)
            }
        }
        if nb == 5 {
            nsrc = i + 1
            dst[ndst] = (v >> 24) as byte
            dst[ndst + 1] = (v >> 16) as byte
            dst[ndst + 2] = (v >> 8) as byte
            dst[ndst + 3] = v as byte
            ndst += 4
            nb = 0
            v = 0
        }
    }
    if flush {
        nsrc = src.length()
        if nb > 0 {
            if nb == 1 {
                return (0, 0, src.length() as CorruptInputError)
            }
            {
                let mutable i = nb
                while i < 5 {
                    v = v * 85 + 84
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < nb - 1 {
                    dst[ndst] = (v >> 24) as byte
                    v <<= 8
                    ndst += 1
                    i += 1
                }
            }
        }
    }
    return (ndst, nsrc, err)
}

// new_decoder constructs a new ascii85 stream decoder.
export function new_decoder(r: io::Reader) -> io::Reader {
    return &Decoder { r: r }
}

struct Decoder {
    err: Error,
    read_err: Error,
    r: io::Reader,
    buf: [byte; 1024],
    nbuf: integer,
    out: [byte],
    outbuf: [byte; 1024],
}

export function (mutable d: &Decoder).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if p.length() == 0 {
        return (0, nil)
    }
    if d.err != nil {
        return (0, d.err)
    }
    loop {
        if d.out.length() > 0 {
            n = p.copy_from(d.out)
            d.out = d.out[n..]
            return (n, err)
        }
        let mutable nn: integer = 0
        let mutable nsrc: integer = 0
        let mutable ndst: integer = 0
        if d.nbuf > 0 {
            (ndst, nsrc, d.err) = decode(d.outbuf[0..], d.buf[0..<d.nbuf], d.read_err != nil)
            if ndst > 0 {
                d.out = d.outbuf[0..<ndst]
                d.nbuf = d.buf[0..].copy_from(d.buf[nsrc..<d.nbuf])
                continue
            }
            if ndst == 0 and d.err == nil {
                let mutable off = 0
                {
                    let mutable i = 0
                    while i < d.nbuf {
                        if d.buf[i] > ' ' {
                            d.buf[off] = d.buf[i]
                            off += 1
                        }
                        i += 1
                    }
                }
                d.nbuf = off
            }
        }
        if d.err != nil {
            return (0, d.err)
        }
        if d.read_err != nil {
            d.err = d.read_err
            return (0, d.err)
        }
        (nn, d.read_err) = d.r.read(d.buf[d.nbuf..])
        d.nbuf += nn
    }
}
