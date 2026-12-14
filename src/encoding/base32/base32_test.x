// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/base32/base32_test.go
module base32

import bytes
import errors
import io
import math
import strconv
import strings
import testing

struct Testpair {
    decoded: string,
    encoded: string,
}

let pairs: [Testpair] = [
    Testpair { decoded: "", encoded: "" }, Testpair { decoded: "f", encoded: "MY======" },
    Testpair { decoded: "fo", encoded: "MZXQ====" },
    Testpair { decoded: "foo", encoded: "MZXW6===" },
    Testpair { decoded: "foob", encoded: "MZXW6YQ=" },
    Testpair { decoded: "fooba", encoded: "MZXW6YTB" },
    Testpair { decoded: "foobar", encoded: "MZXW6YTBOI======" },
    Testpair { decoded: "sure.", encoded: "ON2XEZJO" },
    Testpair { decoded: "sure", encoded: "ON2XEZI=" },
    Testpair { decoded: "sur", encoded: "ON2XE===" },
    Testpair { decoded: "su", encoded: "ON2Q====" },
    Testpair { decoded: "leasure.", encoded: "NRSWC43VOJSS4===" },
    Testpair { decoded: "easure.", encoded: "MVQXG5LSMUXA====" },
    Testpair { decoded: "asure.", encoded: "MFZXK4TFFY======" },
    Testpair { decoded: "sure.", encoded: "ON2XEZJO" }
]

let bigtest = Testpair { decoded: "Twas brillig, and the slithy toves", encoded: "KR3WC4ZAMJZGS3DMNFTSYIDBNZSCA5DIMUQHG3DJORUHSIDUN53GK4Y=" }

function test_equal(mutable t: &testing::T, msg: string, args: [any]...) -> boolean {
    t.common.helper()
    if args[args.length() - 2] != args[args.length() - 1] {
        t.common.errorf(msg, args...)
        return false
    }
    return true
}

export function test_encode(t: &testing::T) {
    for p in pairs {
        let got = std_encoding.encode_to_string(p.decoded as [byte])
        test_equal(t, "Encode(%q) = %q, want %q", p.decoded, got, p.encoded)
        let dst = std_encoding.append_encode("lead" as [byte], p.decoded as [byte])
        test_equal(t, "AppendEncode(\"lead\", %q) = %q, want %q", p.decoded, dst as string, "lead" + p.encoded)
    }
}

export function test_encoder(t: &testing::T) {
    for p in pairs {
        let mutable bb = &strings::Builder {}
        let encoder = new_encoder(std_encoding, bb)
        encoder.write(p.decoded as [byte])
        encoder.close()
        test_equal(t, "Encode(%q) = %q, want %q", p.decoded, bb.string(), p.encoded)
    }
}

export function test_encoder_buffering(t: &testing::T) {
    let input = bigtest.decoded as [byte]
    {
        let mutable bs = 1
        while bs <= 12 {
            let mutable bb = &strings::Builder {}
            let encoder = new_encoder(std_encoding, bb)
            {
                let mutable pos = 0
                while pos < input.length() {
                    let mutable end = pos + bs
                    if end > input.length() {
                        end = input.length()
                    }
                    let (n, err) = encoder.write(input[pos..<end])
                    test_equal(t, "Write(%q) gave error %v, want %v", input[pos..<end], err, nil as Error)
                    test_equal(t, "Write(%q) gave length %v, want %v", input[pos..<end], n, end - pos)
                    pos += bs
                }
            }
            let err = encoder.close()
            test_equal(t, "Close gave error %v, want %v", err, nil as Error)
            test_equal(t, "Encoding/%d of %q = %q, want %q", bs, bigtest.decoded, bb.string(), bigtest.encoded)
            bs += 1
        }
    }
}

export function test_decoder_buffering_with_padding(mutable t: &testing::T) {
    {
        let mutable bs = 0
        while bs <= 12 {
            for s in pairs {
                let decoder = new_decoder(std_encoding, strings::new_reader(s.encoded))
                let buf = ([byte])::with_length(s.decoded.length() + bs)
                let mutable n: integer = 0
                let mutable err: Error = nil
                (n, err) = decoder.read(buf)
                if err != nil and err != io::eof {
                    t.common.errorf("Read from %q at pos %d = %d, unexpected error %v", s.encoded, s.decoded.length(), n, err)
                }
                test_equal(t, "Decoding/%d of %q = %q, want %q\n", bs, s.encoded, buf[..<n] as string, s.decoded)
            }
            bs += 1
        }
    }
}

export function test_decoder_buffering_without_padding(mutable t: &testing::T) {
    {
        let mutable bs = 0
        while bs <= 12 {
            for s in pairs {
                let encoded = strings::trim_right(s.encoded, "=")
                let decoder = new_decoder(std_encoding.with_padding(NO_PADDING), strings::new_reader(encoded))
                let buf = ([byte])::with_length(s.decoded.length() + bs)
                let mutable n: integer = 0
                let mutable err: Error = nil
                (n, err) = decoder.read(buf)
                if err != nil and err != io::eof {
                    t.common.errorf("Read from %q at pos %d = %d, unexpected error %v", encoded, s.decoded.length(), n, err)
                }
                test_equal(t, "Decoding/%d of %q = %q, want %q\n", bs, encoded, buf[..<n] as string, s.decoded)
            }
            bs += 1
        }
    }
}

export function test_decode(mutable t: &testing::T) {
    for p in pairs {
        let mutable dbuf = ([byte])::with_length(std_encoding.decoded_len(p.encoded.length()))
        let (count, end, mutable err) = std_encoding.decode_inner(dbuf, p.encoded as [byte])
        test_equal(t, "Decode(%q) = error %v, want %v", p.encoded, err, nil as Error)
        test_equal(t, "Decode(%q) = length %v, want %v", p.encoded, count, p.decoded.length())
        if p.encoded.length() > 0 {
            test_equal(t, "Decode(%q) = end %v, want %v", p.encoded, end, p.encoded[p.encoded.length() - 1] == '=')
        }
        test_equal(t, "Decode(%q) = %q, want %q", p.encoded, dbuf[0..<count] as string, p.decoded)
        (dbuf, err) = std_encoding.decode_string(p.encoded)
        test_equal(t, "DecodeString(%q) = error %v, want %v", p.encoded, err, nil as Error)
        test_equal(t, "DecodeString(%q) = %q, want %q", p.encoded, dbuf as string, p.decoded)
        let mutable dst: [byte] = nil
        (dst, err) = std_encoding.append_decode("lead" as [byte], p.encoded as [byte])
        test_equal(t, "AppendDecode(%q) = error %v, want %v", p.encoded, err, nil as Error)
        test_equal(t, "AppendDecode(\"lead\", %q) = %q, want %q", p.encoded, dst as string, "lead" + p.decoded)
        let mutable dst2: [byte] = nil
        (dst2, err) = std_encoding.append_decode(dst[..<0].with_max_capacity(p.decoded.length()), p.encoded as [byte])
        test_equal(t, "AppendDecode(%q) = error %v, want %v", p.encoded, err, nil as Error)
        test_equal(t, "AppendDecode(\"\", %q) = %q, want %q", p.encoded, dst2 as string, p.decoded)
        if dst.length() > 0 and dst2.length() > 0 and &dst[0] != &dst2[0] {
            t.common.errorf("unexpected capacity growth: got %d, want %d", dst2.capacity(), dst.capacity())
        }
    }
}

export function test_decoder(mutable t: &testing::T) {
    for p in pairs {
        let decoder = new_decoder(std_encoding, strings::new_reader(p.encoded))
        let dbuf = ([byte])::with_length(std_encoding.decoded_len(p.encoded.length()))
        let (count, mutable err) = decoder.read(dbuf)
        if err != nil and err != io::eof {
            t.common.fatal("Read failed", err)
        }
        test_equal(t, "Read from %q = length %v, want %v", p.encoded, count, p.decoded.length())
        test_equal(t, "Decoding of %q = %q, want %q", p.encoded, dbuf[0..<count] as string, p.decoded)
        if err != io::eof {
            (_, err) = decoder.read(dbuf)
        }
        test_equal(t, "Read from %q = %v, want %v", p.encoded, err, io::eof)
    }
}

struct BadReader {
    data: [byte],
    errs: [Error],
    called: integer,
    limit: integer,
}

// Populates p with data, returns a count of the bytes written and an
// error.  The error returned is taken from badReader.errs, with each
// invocation of Read returning the next error in this slice, or io.EOF,
// if all errors from the slice have already been returned.  The
// number of bytes returned is determined by the size of the input buffer
// the test passes to decoder.Read and will be a multiple of 8, unless
// badReader.limit is non zero.
export function (mutable b: &BadReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable lim = p.length()
    if b.limit != 0 and b.limit < lim {
        lim = b.limit
    }
    if b.data.length() < lim {
        lim = b.data.length()
    }
    for i in 0..<p[..<lim].length() {
        p[i] = b.data[i]
    }
    b.data = b.data[lim..]
    let mutable err = io::eof
    if b.called < b.errs.length() {
        err = b.errs[b.called]
    }
    b.called += 1
    return (lim, err)
}

// test_issue20044 tests that decoder.Read behaves correctly when the caller
// supplied reader returns an error.
export function test_issue20044(t: &testing::T) {
    let bad_err = errors::new("bad reader error")
    let test_cases: [struct { r: BadReader, res: string, err: Error, dbuflen: integer }] = [struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "MY======" as [byte], errs: [bad_err] }, res: "f", err: bad_err }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "\n\n\n\n\n\n\n\n" as [byte], errs: [bad_err, nil] }, res: "", err: bad_err }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } {
        r: BadReader { data: "\n\n\n\n\n\n\n\nMY======" as [byte], errs: [nil, bad_err] },
        res: "f",
        err: bad_err,
        dbuflen: 8,
    }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "MY=====" as [byte], errs: [bad_err] }, res: "", err: bad_err }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "MY=====" as [byte], errs: [nil] }, res: "", err: io::err_unexpected_eof }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "Ma======" as [byte], errs: [bad_err] }, res: "", err: bad_err }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "MZXW6YTB" as [byte], errs: [io::eof] }, res: "fooba", err: io::eof }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } {
        r: BadReader { data: "NRSWC43VOJSS4===" as [byte], errs: [nil, bad_err] },
        res: "leasure.",
        err: bad_err,
        dbuflen: 1,
    }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } {
        r: BadReader { data: "NRSWC43VOJSS4===" as [byte], errs: [nil, io::eof] },
        res: "leasure.",
        err: io::eof,
        dbuflen: 1,
    }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } {
        r: BadReader { data: "NRSWC43VOJSS4===" as [byte], errs: [io::eof] },
        res: "leasure.",
        err: io::eof,
        dbuflen: 11,
    }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } {
        r: BadReader { data: "NRSWC43VOJSS4===" as [byte], errs: [bad_err] },
        res: "leasure.",
        err: bad_err,
        dbuflen: 11,
    }, struct { r: BadReader, res: string, err: Error, dbuflen: integer } { r: BadReader { data: "NRSWC43VOJSS4===" as [byte], errs: [nil, bad_err], limit: 11 }, res: "leasure.", err: bad_err }]
    for tc in test_cases {
        let input = tc.r.data
        let decoder = new_decoder(std_encoding, &tc.r)
        let mutable dbuflen: integer = 0
        if tc.dbuflen > 0 {
            dbuflen = tc.dbuflen
        } else {
            dbuflen = std_encoding.decoded_len(input.length())
        }
        let dbuf = ([byte])::with_length(dbuflen)
        let mutable err: Error = nil
        let mutable res: [byte] = nil
        while err == nil {
            let mutable n: integer = 0
            (n, err) = decoder.read(dbuf)
            if n > 0 {
                res = res.extend(dbuf[..<n])
            }
        }
        test_equal(t, "Decoding of %q = %q, want %q", input as string, res as string, tc.res)
        test_equal(t, "Decoding of %q err = %v, expected %v", input as string, err, tc.err)
    }
}

// test_decoder_error verifies decode errors are propagated when there are no read
// errors.
export function test_decoder_error(mutable t: &testing::T) {
    for read_err in [io::eof, nil] {
        let input = "MZXW6YTb"
        let dbuf = ([byte])::with_length(std_encoding.decoded_len(input.length()))
        let mutable br = BadReader { data: input as [byte], errs: [read_err] }
        let decoder = new_decoder(std_encoding, &br)
        let (n, err) = decoder.read(dbuf)
        test_equal(t, "Read after EOF, n = %d, expected %d", n, 0)
        {
            let (_, ok) = try_as<CorruptInputError>(err)
            if not ok {
                t.common.errorf("Corrupt input error expected.  Found %T", err)
            }
        }
    }
}

// test_reader_eof ensures decoder.Read behaves correctly when input data is
// exhausted.
export function test_reader_eof(t: &testing::T) {
    for read_err in [io::eof, nil] {
        let input = "MZXW6YTB"
        let mutable br = BadReader { data: input as [byte], errs: [nil, read_err] }
        let decoder = new_decoder(std_encoding, &br)
        let dbuf = ([byte])::with_length(std_encoding.decoded_len(input.length()))
        let (mutable n, mutable err) = decoder.read(dbuf)
        test_equal(t, "Decoding of %q err = %v, expected %v", input, err, nil as Error)
        (n, err) = decoder.read(dbuf)
        test_equal(t, "Read after EOF, n = %d, expected %d", n, 0)
        test_equal(t, "Read after EOF, err = %v, expected %v", err, io::eof)
        (n, err) = decoder.read(dbuf)
        test_equal(t, "Read after EOF, n = %d, expected %d", n, 0)
        test_equal(t, "Read after EOF, err = %v, expected %v", err, io::eof)
    }
}

export function test_decoder_buffering(mutable t: &testing::T) {
    {
        let mutable bs = 1
        while bs <= 12 {
            let decoder = new_decoder(std_encoding, strings::new_reader(bigtest.encoded))
            let buf = ([byte])::with_length(bigtest.decoded.length() + 12)
            let mutable total: integer = 0
            let mutable n: integer = 0
            let mutable err: Error = nil
            {
                total = 0
                while total < bigtest.decoded.length() and err == nil {
                    (n, err) = decoder.read(buf[total..<total + bs])
                    total += n
                }
            }
            if err != nil and err != io::eof {
                t.common.errorf("Read from %q at pos %d = %d, unexpected error %v", bigtest.encoded, total, n, err)
            }
            test_equal(t, "Decoding/%d of %q = %q, want %q", bs, bigtest.encoded, buf[0..<total] as string, bigtest.decoded)
            bs += 1
        }
    }
}

export function test_decode_corrupt(mutable t: &testing::T) {
    let test_cases: [struct { input: string, offset: integer }] = [
        struct { input: string, offset: integer } { input: "", offset: -1 },
        struct { input: string, offset: integer } { input: "!!!!", offset: 0 },
        struct { input: string, offset: integer } { input: "x===", offset: 0 },
        struct { input: string, offset: integer } { input: "AA=A====", offset: 2 },
        struct { input: string, offset: integer } { input: "AAA=AAAA", offset: 3 },
        struct { input: string, offset: integer } { input: "MMMMMMMMM", offset: 8 },
        struct { input: string, offset: integer } { input: "MMMMMM", offset: 0 },
        struct { input: string, offset: integer } { input: "A=", offset: 1 },
        struct { input: string, offset: integer } { input: "AA=", offset: 3 },
        struct { input: string, offset: integer } { input: "AA==", offset: 4 },
        struct { input: string, offset: integer } { input: "AA===", offset: 5 },
        struct { input: string, offset: integer } { input: "AAAA=", offset: 5 },
        struct { input: string, offset: integer } { input: "AAAA==", offset: 6 },
        struct { input: string, offset: integer } { input: "AAAAA=", offset: 6 },
        struct { input: string, offset: integer } { input: "AAAAA==", offset: 7 },
        struct { input: string, offset: integer } { input: "A=======", offset: 1 },
        struct { input: string, offset: integer } { input: "AA======", offset: -1 },
        struct { input: string, offset: integer } { input: "AAA=====", offset: 3 },
        struct { input: string, offset: integer } { input: "AAAA====", offset: -1 },
        struct { input: string, offset: integer } { input: "AAAAA===", offset: -1 },
        struct { input: string, offset: integer } { input: "AAAAAA==", offset: 6 },
        struct { input: string, offset: integer } { input: "AAAAAAA=", offset: -1 },
        struct { input: string, offset: integer } { input: "AAAAAAAA", offset: -1 }
    ]
    for tc in test_cases {
        let dbuf = ([byte])::with_length(std_encoding.decoded_len(tc.input.length()))
        let (_, err) = std_encoding.decode(dbuf, tc.input as [byte])
        if tc.offset == -1 {
            if err != nil {
                t.common.error("Decoder wrongly detected corruption in", tc.input)
            }
            continue
        }
        when err is {
            CorruptInputError as err => {
                test_equal(t, "Corruption in %q at offset %v, want %v", tc.input, err as integer, tc.offset)
            }
            _ => {
                t.common.error("Decoder failed to detect corruption in", tc)
            }
        }
    }
}

export function test_big(mutable t: &testing::T) {
    let n = 3 * 1000 + 1
    let mutable raw = ([byte])::with_length(n)
    const ALPHA = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    {
        let mutable i = 0
        while i < n {
            raw[i] = ALPHA[i % ALPHA.length()]
            i += 1
        }
    }
    let encoded = &bytes::Buffer {}
    let w = new_encoder(std_encoding, encoded)
    let (nn, mutable err) = w.write(raw)
    if nn != n or err != nil {
        t.common.fatalf("Encoder.Write(raw) = %d, %v want %d, nil", nn, err, n)
    }
    err = w.close()
    if err != nil {
        t.common.fatalf("Encoder.Close() = %v want nil", err)
    }
    let mutable decoded: [byte] = nil
    (decoded, err) = io::read_all(new_decoder(std_encoding, encoded))
    if err != nil {
        t.common.fatalf("io.ReadAll(NewDecoder(...)): %v", err)
    }
    if not bytes::equal(raw, decoded) {
        let mutable i: integer = 0
        {
            i = 0
            while i < decoded.length() and i < raw.length() {
                if decoded[i] != raw[i] {
                    break
                }
                i += 1
            }
        }
        t.common.errorf("Decode(Encode(%d-byte string)) failed at offset %d", n, i)
    }
}

function test_string_encoding(mutable t: &testing::T, expected: string, examples: [string]) {
    for e in examples {
        let (buf, err) = std_encoding.decode_string(e)
        if err != nil {
            t.common.errorf("Decode(%q) failed: %v", e, err)
            continue
        }
        {
            let s = buf as string
            if s != expected {
                t.common.errorf("Decode(%q) = %q, want %q", e, s, expected)
            }
        }
    }
}

export function test_new_line_characters(t: &testing::T) {
    let mutable examples = [
        "ON2XEZI=", "ON2XEZI=\r", "ON2XEZI=\n", "ON2XEZI=\r\n", "ON2XEZ\r\nI=", "ON2X\rEZ\nI=",
        "ON2X\nEZ\rI=", "ON2XEZ\nI=", "ON2XEZI\n="
    ]
    test_string_encoding(t, "sure", examples)
    examples = ["MZXW6YTBOI======", "MZXW6YTBOI=\r\n====="]
    test_string_encoding(t, "foobar", examples)
}

export function test_decoder_issue4779(mutable t: &testing::T) {
    let encoded = "JRXXEZLNEBUXA43VNUQGI33MN5ZCA43JOQQGC3LFOQWCAY3PNZZWKY3UMV2HK4\nRAMFSGS4DJONUWG2LOM4QGK3DJOQWCA43FMQQGI3YKMVUXK43NN5SCA5DFNVYG64RANFXGG2LENFSH\nK3TUEB2XIIDMMFRG64TFEBSXIIDEN5WG64TFEBWWCZ3OMEQGC3DJOF2WCLRAKV2CAZLONFWQUYLEEB\nWWS3TJNUQHMZLONFQW2LBAOF2WS4ZANZXXG5DSOVSCAZLYMVZGG2LUMF2GS33OEB2WY3DBNVRW6IDM\nMFRG64TJOMQG42LTNEQHK5AKMFWGS4LVNFYCAZLYEBSWCIDDN5WW233EN4QGG33OONSXC5LBOQXCAR\nDVNFZSAYLVORSSA2LSOVZGKIDEN5WG64RANFXAU4TFOBZGK2DFNZSGK4TJOQQGS3RAOZXWY5LQORQX\nIZJAOZSWY2LUEBSXG43FEBRWS3DMOVWSAZDPNRXXEZJAMV2SAZTVM5UWC5BANZ2WY3DBBJYGC4TJMF\n2HK4ROEBCXQY3FOB2GK5LSEBZWS3TUEBXWGY3BMVRWC5BAMN2XA2LEMF2GC5BANZXW4IDQOJXWSZDF\nNZ2CYIDTOVXHIIDJNYFGG5LMOBQSA4LVNEQG6ZTGNFRWSYJAMRSXGZLSOVXHIIDNN5WGY2LUEBQW42\nLNEBUWIIDFON2CA3DBMJXXE5LNFY==\n===="
    let encoded_short = strings::replace_all(encoded, "\n", "")
    let mutable dec = new_decoder(std_encoding, strings::new_reader(encoded))
    let (res1, mutable err) = io::read_all(dec)
    if err != nil {
        t.common.errorf("ReadAll failed: %v", err)
    }
    dec = new_decoder(std_encoding, strings::new_reader(encoded_short))
    let mutable res2: [byte] = nil
    (res2, err) = io::read_all(dec)
    if err != nil {
        t.common.errorf("ReadAll failed: %v", err)
    }
    if not bytes::equal(res1, res2) {
        t.common.error("Decoded results not equal")
    }
}

export function benchmark_encode(mutable b: &testing::B) {
    let data = ([byte])::with_length(8192)
    let buf = ([byte])::with_length(std_encoding.encoded_len(data.length()))
    b.set_bytes(data.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            std_encoding.encode(buf, data)
            i += 1
        }
    }
}

export function benchmark_encode_to_string(mutable b: &testing::B) {
    let data = ([byte])::with_length(8192)
    b.set_bytes(data.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            std_encoding.encode_to_string(data)
            i += 1
        }
    }
}

export function benchmark_decode(mutable b: &testing::B) {
    let data = ([byte])::with_length(std_encoding.encoded_len(8192))
    std_encoding.encode(data, ([byte])::with_length(8192))
    let buf = ([byte])::with_length(8192)
    b.set_bytes(data.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            std_encoding.decode(buf, data)
            i += 1
        }
    }
}

export function benchmark_decode_string(mutable b: &testing::B) {
    let data = std_encoding.encode_to_string(([byte])::with_length(8192))
    b.set_bytes(data.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            std_encoding.decode_string(data)
            i += 1
        }
    }
}

export function test_with_custom_padding(mutable t: &testing::T) {
    for testcase in pairs {
        let default_padding = std_encoding.encode_to_string(testcase.decoded as [byte])
        let custom_padding = std_encoding.with_padding('@').encode_to_string(testcase.decoded as [byte])
        let expected = strings::replace_all(default_padding, "=", "@")
        if expected != custom_padding {
            t.common.errorf("Expected custom %s, got %s", expected, custom_padding)
        }
        if testcase.encoded != default_padding {
            t.common.errorf("Expected %s, got %s", testcase.encoded, default_padding)
        }
    }
}

export function test_without_padding(mutable t: &testing::T) {
    for testcase in pairs {
        let default_padding = std_encoding.encode_to_string(testcase.decoded as [byte])
        let custom_padding = std_encoding.with_padding(NO_PADDING).encode_to_string(testcase.decoded as [byte])
        let expected = strings::trim_right(default_padding, "=")
        if expected != custom_padding {
            t.common.errorf("Expected custom %s, got %s", expected, custom_padding)
        }
        if testcase.encoded != default_padding {
            t.common.errorf("Expected %s, got %s", testcase.encoded, default_padding)
        }
    }
}

export function test_decode_with_padding(mutable t: &testing::T) {
    let encodings: [&Encoding] = [std_encoding, std_encoding.with_padding('-'), std_encoding.with_padding(NO_PADDING)]
    for (i, enc) in encodings {
        for pair in pairs {
            let input = pair.decoded
            let encoded = enc.encode_to_string(input as [byte])
            let (decoded, err) = enc.decode_string(encoded)
            if err != nil {
                t.common.errorf("DecodeString Error for encoding %d (%q): %v", i, input, err)
            }
            if input != decoded as string {
                t.common.errorf("Unexpected result for encoding %d: got %q; want %q", i, decoded, input)
            }
        }
    }
}

export function test_decode_with_wrong_padding(mutable t: &testing::T) {
    let encoded = std_encoding.encode_to_string("foobar" as [byte])
    let (_, mutable err) = std_encoding.with_padding('-').decode_string(encoded)
    if err == nil {
        t.common.error("expected error")
    }
    (_, err) = std_encoding.with_padding(NO_PADDING).decode_string(encoded)
    if err == nil {
        t.common.error("expected error")
    }
}

export function test_buffered_decoding_same_error(mutable t: &testing::T) {
    let testcases: [struct { prefix: string, chunk_combinations: [[string]], expected: Error }] = [struct { prefix: string, chunk_combinations: [[string]], expected: Error } { prefix: "helloworld", chunk_combinations: [
        ["NBSW", "Y3DP", "O5XX", "E3DE", "ZZ"], ["NBSWY3DPO5XXE3DE", "ZZ"], ["NBSWY3DPO5XXE3DEZZ"],
        ["NBS", "WY3", "DPO", "5XX", "E3D", "EZZ"], ["NBSWY3DPO5XXE3", "DEZZ"]
    ], expected: io::err_unexpected_eof }, struct { prefix: string, chunk_combinations: [[string]], expected: Error } { prefix: "helloworld", chunk_combinations: [
        ["NBSW", "Y3DP", "O5XX", "E3DE", "ZZY"], ["NBSWY3DPO5XXE3DE", "ZZY"],
        ["NBSWY3DPO5XXE3DEZZY"], ["NBS", "WY3", "DPO", "5XX", "E3D", "EZZY"],
        ["NBSWY3DPO5XXE3", "DEZZY"]
    ], expected: io::err_unexpected_eof }, struct { prefix: string, chunk_combinations: [[string]], expected: Error } { prefix: "helloworld", chunk_combinations: [["NBSW", "Y3DP", "O5XX", "E3DE"], ["NBSWY3DPO5XXE3DE"], ["NBS", "WY3", "DPO", "5XX", "E3D", "E"], ["NBSWY3DPO5XXE3", "DE"]], expected: nil }, struct { prefix: string, chunk_combinations: [[string]], expected: Error } { prefix: "fooba", chunk_combinations: [
        ["MZXW6YTBZZ"], ["MZXW6YTBZ", "Z"], ["MZXW6YTB", "ZZ"], ["MZXW6YT", "BZZ"],
        ["MZXW6Y", "TBZZ"], ["MZXW6Y", "TB", "ZZ"], ["MZXW6", "YTBZZ"], ["MZXW6", "YTB", "ZZ"],
        ["MZXW6", "YT", "BZZ"]
    ], expected: io::err_unexpected_eof }, struct { prefix: string, chunk_combinations: [[string]], expected: Error } { prefix: "fooba", chunk_combinations: [
        ["MZXW6YTB"], ["MZXW6YT", "B"], ["MZXW6Y", "TB"], ["MZXW6", "YTB"], ["MZXW6", "YT", "B"],
        ["MZXW", "6YTB"], ["MZXW", "6Y", "TB"]
    ], expected: nil }]
    for testcase in testcases {
        for chunks in testcase.chunk_combinations {
            let (pr, mutable pw) = io::pipe()
            concurrently { function() {
                for chunk in chunks {
                    pw.write(chunk as [byte])
                }
                pw.close()
            }() }
            let decoder = new_decoder(std_encoding, pr)
            let (_, err) = io::read_all(decoder)
            if err != testcase.expected {
                t.common.errorf("Expected %v, got %v; case %s %+v", testcase.expected, err, testcase.prefix, chunks)
            }
        }
    }
}

export function test_buffered_decoding_padding(mutable t: &testing::T) {
    let testcases: [struct { chunks: [string], expected_error: string }] = [
        struct { chunks: [string], expected_error: string } { chunks: ["I4======", "=="], expected_error: "unexpected EOF" },
        struct { chunks: [string], expected_error: string } { chunks: ["I4======N4======"], expected_error: "illegal base32 data at input byte 2" },
        struct { chunks: [string], expected_error: string } { chunks: ["I4======", "N4======"], expected_error: "illegal base32 data at input byte 0" },
        struct { chunks: [string], expected_error: string } { chunks: ["I4======", "========"], expected_error: "illegal base32 data at input byte 0" },
        struct { chunks: [string], expected_error: string } { chunks: ["I4I4I4I4", "I4======", "I4======"], expected_error: "illegal base32 data at input byte 0" }
    ]
    for testcase in testcases {
        let (pr, mutable pw) = io::pipe()
        concurrently { function() {
            for chunk in testcase.chunks {
                (_, _) = pw.write(chunk as [byte])
            }
            _ = pw.close()
        }() }
        let decoder = new_decoder(std_encoding, pr)
        let (_, err) = io::read_all(decoder)
        if err == nil and testcase.expected_error.length() != 0 {
            t.common.errorf("case %q: got nil error, want %v", testcase.chunks, testcase.expected_error)
        } else if err.error() != testcase.expected_error {
            t.common.errorf("case %q: got %v, want %v", testcase.chunks, err, testcase.expected_error)
        }
    }
}

export function test_encoded_len(mutable t: &testing::T) {
    let raw_std_encoding = std_encoding.with_padding(NO_PADDING)
    struct Test {
        enc: &Encoding,
        n: integer,
        want: int64,
    }
    let mutable tests: [Test] = [
        Test { enc: std_encoding, n: 0, want: 0 }, Test { enc: std_encoding, n: 1, want: 8 },
        Test { enc: std_encoding, n: 2, want: 8 }, Test { enc: std_encoding, n: 3, want: 8 },
        Test { enc: std_encoding, n: 4, want: 8 }, Test { enc: std_encoding, n: 5, want: 8 },
        Test { enc: std_encoding, n: 6, want: 16 }, Test { enc: std_encoding, n: 10, want: 16 },
        Test { enc: std_encoding, n: 11, want: 24 }, Test { enc: raw_std_encoding, n: 0, want: 0 },
        Test { enc: raw_std_encoding, n: 1, want: 2 },
        Test { enc: raw_std_encoding, n: 2, want: 4 },
        Test { enc: raw_std_encoding, n: 3, want: 5 },
        Test { enc: raw_std_encoding, n: 4, want: 7 },
        Test { enc: raw_std_encoding, n: 5, want: 8 },
        Test { enc: raw_std_encoding, n: 6, want: 10 },
        Test { enc: raw_std_encoding, n: 7, want: 12 },
        Test { enc: raw_std_encoding, n: 10, want: 16 },
        Test { enc: raw_std_encoding, n: 11, want: 18 }
    ]
    when strconv::INT_SIZE is {
        32 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: (math::MAX_INT - 4) / 8 + 1, want: 429496730 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 8 * 5 + 4, want: math::MAX_INT })
        }
        64 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: (math::MAX_INT - 4) / 8 + 1, want: 1844674407370955162 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 8 * 5 + 4, want: math::MAX_INT })
        }
    }
    for tt in tests {
        {
            let got = tt.enc.encoded_len(tt.n)
            if got as int64 != tt.want {
                t.common.errorf("EncodedLen(%d): got %d, want %d", tt.n, got, tt.want)
            }
        }
    }
}

export function test_decoded_len(mutable t: &testing::T) {
    let raw_std_encoding = std_encoding.with_padding(NO_PADDING)
    struct Test {
        enc: &Encoding,
        n: integer,
        want: int64,
    }
    let mutable tests: [Test] = [
        Test { enc: std_encoding, n: 0, want: 0 }, Test { enc: std_encoding, n: 8, want: 5 },
        Test { enc: std_encoding, n: 16, want: 10 }, Test { enc: std_encoding, n: 24, want: 15 },
        Test { enc: raw_std_encoding, n: 0, want: 0 },
        Test { enc: raw_std_encoding, n: 2, want: 1 },
        Test { enc: raw_std_encoding, n: 4, want: 2 },
        Test { enc: raw_std_encoding, n: 5, want: 3 },
        Test { enc: raw_std_encoding, n: 7, want: 4 },
        Test { enc: raw_std_encoding, n: 8, want: 5 },
        Test { enc: raw_std_encoding, n: 10, want: 6 },
        Test { enc: raw_std_encoding, n: 12, want: 7 },
        Test { enc: raw_std_encoding, n: 16, want: 10 },
        Test { enc: raw_std_encoding, n: 18, want: 11 }
    ]
    when strconv::INT_SIZE is {
        32 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 5 + 1, want: 268435456 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT, want: 1342177279 })
        }
        64 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 5 + 1, want: 1152921504606846976 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT, want: 5764607523034234879 })
        }
    }
    for tt in tests {
        {
            let got = tt.enc.decoded_len(tt.n)
            if got as int64 != tt.want {
                t.common.errorf("DecodedLen(%d): got %d, want %d", tt.n, got, tt.want)
            }
        }
    }
}

export function test_without_padding_close(mutable t: &testing::T) {
    let encodings: [&Encoding] = [std_encoding, std_encoding.with_padding(NO_PADDING)]
    for encoding in encodings {
        for testpair in pairs {
            let mutable buf = strings::Builder {}
            let encoder = new_encoder(encoding, &buf)
            encoder.write(testpair.decoded as [byte])
            encoder.close()
            let mutable expected = testpair.encoded
            if encoding.pad_char == NO_PADDING {
                expected = strings::replace_all(expected, "=", "")
            }
            let res = buf.string()
            if res != expected {
                t.common.errorf("Expected %s got %s; padChar=%d", expected, res, encoding.pad_char)
            }
        }
    }
}

export function test_decode_read_all(mutable t: &testing::T) {
    let encodings: [&Encoding] = [std_encoding, std_encoding.with_padding(NO_PADDING)]
    for pair in pairs {
        for (enc_index, encoding) in encodings {
            let mutable encoded = pair.encoded
            if encoding.pad_char == NO_PADDING {
                encoded = strings::replace_all(encoded, "=", "")
            }
            let (dec_reader, err) = io::read_all(new_decoder(encoding, strings::new_reader(encoded)))
            if err != nil {
                t.common.errorf("NewDecoder error: %v", err)
            }
            if pair.decoded != dec_reader as string {
                t.common.errorf("Expected %s got %s; Encoding %d", pair.decoded, dec_reader, enc_index)
            }
        }
    }
}

export function test_decode_small_buffer(mutable t: &testing::T) {
    let encodings: [&Encoding] = [std_encoding, std_encoding.with_padding(NO_PADDING)]
    {
        let mutable buffer_size = 1
        while buffer_size < 200 {
            for pair in pairs {
                for (enc_index, encoding) in encodings {
                    let mutable encoded = pair.encoded
                    if encoding.pad_char == NO_PADDING {
                        encoded = strings::replace_all(encoded, "=", "")
                    }
                    let decoder = new_decoder(encoding, strings::new_reader(encoded))
                    let mutable all_read: [byte] = nil
                    loop {
                        let buf = ([byte])::with_length(buffer_size)
                        let (n, err) = decoder.read(buf)
                        all_read = all_read.extend(buf[0..<n])
                        if err == io::eof {
                            break
                        }
                        if err != nil {
                            t.common.error(err)
                        }
                    }
                    if pair.decoded != all_read as string {
                        t.common.errorf("Expected %s got %s; Encoding %d; bufferSize %d", pair.decoded, all_read, enc_index, buffer_size)
                    }
                }
            }
            buffer_size += 1
        }
    }
}
