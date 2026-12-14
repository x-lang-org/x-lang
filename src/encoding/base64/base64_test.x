// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/base64/base64_test.go
module base64

import bytes
import errors
import fmt
import io
import math
import reflect
import runtime.debug
import strconv
import strings
import testing
import time

struct Testpair {
    decoded: string,
    encoded: string,
}

let pairs: [Testpair] = [
    Testpair { decoded: "\x14\xfb\x9c\x03\xd9\x7e", encoded: "FPucA9l+" },
    Testpair { decoded: "\x14\xfb\x9c\x03\xd9", encoded: "FPucA9k=" },
    Testpair { decoded: "\x14\xfb\x9c\x03", encoded: "FPucAw==" },
    Testpair { decoded: "", encoded: "" }, Testpair { decoded: "f", encoded: "Zg==" },
    Testpair { decoded: "fo", encoded: "Zm8=" }, Testpair { decoded: "foo", encoded: "Zm9v" },
    Testpair { decoded: "foob", encoded: "Zm9vYg==" },
    Testpair { decoded: "fooba", encoded: "Zm9vYmE=" },
    Testpair { decoded: "foobar", encoded: "Zm9vYmFy" },
    Testpair { decoded: "sure.", encoded: "c3VyZS4=" },
    Testpair { decoded: "sure", encoded: "c3VyZQ==" },
    Testpair { decoded: "sur", encoded: "c3Vy" }, Testpair { decoded: "su", encoded: "c3U=" },
    Testpair { decoded: "leasure.", encoded: "bGVhc3VyZS4=" },
    Testpair { decoded: "easure.", encoded: "ZWFzdXJlLg==" },
    Testpair { decoded: "asure.", encoded: "YXN1cmUu" },
    Testpair { decoded: "sure.", encoded: "c3VyZS4=" }
]

// Do nothing to a reference base64 string (leave in standard format)
function std_ref(ref: string) -> string {
    return ref
}

// Convert a reference string to URL-encoding
function url_ref(mutable ref: string) -> string {
    ref = strings::replace_all(ref, "+", "-")
    ref = strings::replace_all(ref, "/", "_")
    return ref
}

// Convert a reference string to raw, unpadded format
function raw_ref(ref: string) -> string {
    return strings::trim_right(ref, "=")
}

// Both URL and unpadding conversions
function raw_url_ref(ref: string) -> string {
    return raw_ref(url_ref(ref))
}

const ENCODE_STD = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

// A nonstandard encoding with a funny padding character, for testing
let funny_encoding = new_encoding(ENCODE_STD).with_padding('@' as character)

function funny_ref(ref: string) -> string {
    return strings::replace_all(ref, "=", "@")
}

struct EncodingTest {
    enc: &Encoding,
    conv: (string) -> string,
}

let encoding_tests: [EncodingTest] = [
    EncodingTest { enc: std_encoding, conv: std_ref },
    EncodingTest { enc: url_encoding, conv: url_ref },
    EncodingTest { enc: raw_std_encoding, conv: raw_ref },
    EncodingTest { enc: raw_url_encoding, conv: raw_url_ref },
    EncodingTest { enc: funny_encoding, conv: funny_ref },
    EncodingTest { enc: std_encoding.strict(), conv: std_ref },
    EncodingTest { enc: url_encoding.strict(), conv: url_ref },
    EncodingTest { enc: raw_std_encoding.strict(), conv: raw_ref },
    EncodingTest { enc: raw_url_encoding.strict(), conv: raw_url_ref },
    EncodingTest { enc: funny_encoding.strict(), conv: funny_ref }
]

let bigtest = Testpair { decoded: "Twas brillig, and the slithy toves", encoded: "VHdhcyBicmlsbGlnLCBhbmQgdGhlIHNsaXRoeSB0b3Zlcw==" }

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
        for tt in encoding_tests {
            let got = tt.enc.encode_to_string(p.decoded as [byte])
            test_equal(t, "Encode(%q) = %q, want %q", p.decoded, got, tt.conv(p.encoded))
            let dst = tt.enc.append_encode("lead" as [byte], p.decoded as [byte])
            test_equal(t, "AppendEncode(\"lead\", %q) = %q, want %q", p.decoded, dst as string, "lead" + tt.conv(p.encoded))
        }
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

export function test_decode(mutable t: &testing::T) {
    for p in pairs {
        for tt in encoding_tests {
            let encoded = tt.conv(p.encoded)
            let mutable dbuf = ([byte])::with_length(tt.enc.decoded_len(encoded.length()))
            let (count, mutable err) = tt.enc.decode(dbuf, encoded as [byte])
            test_equal(t, "Decode(%q) = error %v, want %v", encoded, err, nil as Error)
            test_equal(t, "Decode(%q) = length %v, want %v", encoded, count, p.decoded.length())
            test_equal(t, "Decode(%q) = %q, want %q", encoded, dbuf[0..<count] as string, p.decoded)
            (dbuf, err) = tt.enc.decode_string(encoded)
            test_equal(t, "DecodeString(%q) = error %v, want %v", encoded, err, nil as Error)
            test_equal(t, "DecodeString(%q) = %q, want %q", encoded, dbuf as string, p.decoded)
            let mutable dst: [byte] = nil
            (dst, err) = tt.enc.append_decode("lead" as [byte], encoded as [byte])
            test_equal(t, "AppendDecode(%q) = error %v, want %v", p.encoded, err, nil as Error)
            test_equal(t, "AppendDecode(\"lead\", %q) = %q, want %q", p.encoded, dst as string, "lead" + p.decoded)
            let mutable dst2: [byte] = nil
            (dst2, err) = tt.enc.append_decode(dst[..<0].with_max_capacity(p.decoded.length()), encoded as [byte])
            test_equal(t, "AppendDecode(%q) = error %v, want %v", p.encoded, err, nil as Error)
            test_equal(t, "AppendDecode(\"\", %q) = %q, want %q", p.encoded, dst2 as string, p.decoded)
            if dst.length() > 0 and dst2.length() > 0 and &dst[0] != &dst2[0] {
                t.common.errorf("unexpected capacity growth: got %d, want %d", dst2.capacity(), dst.capacity())
            }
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
        struct { input: string, offset: integer } { input: "\n", offset: -1 },
        struct { input: string, offset: integer } { input: "AAA=\n", offset: -1 },
        struct { input: string, offset: integer } { input: "AAAA\n", offset: -1 },
        struct { input: string, offset: integer } { input: "!!!!", offset: 0 },
        struct { input: string, offset: integer } { input: "====", offset: 0 },
        struct { input: string, offset: integer } { input: "x===", offset: 1 },
        struct { input: string, offset: integer } { input: "=AAA", offset: 0 },
        struct { input: string, offset: integer } { input: "A=AA", offset: 1 },
        struct { input: string, offset: integer } { input: "AA=A", offset: 2 },
        struct { input: string, offset: integer } { input: "AA==A", offset: 4 },
        struct { input: string, offset: integer } { input: "AAA=AAAA", offset: 4 },
        struct { input: string, offset: integer } { input: "AAAAA", offset: 4 },
        struct { input: string, offset: integer } { input: "AAAAAA", offset: 4 },
        struct { input: string, offset: integer } { input: "A=", offset: 1 },
        struct { input: string, offset: integer } { input: "A==", offset: 1 },
        struct { input: string, offset: integer } { input: "AA=", offset: 3 },
        struct { input: string, offset: integer } { input: "AA==", offset: -1 },
        struct { input: string, offset: integer } { input: "AAA=", offset: -1 },
        struct { input: string, offset: integer } { input: "AAAA", offset: -1 },
        struct { input: string, offset: integer } { input: "AAAAAA=", offset: 7 },
        struct { input: string, offset: integer } { input: "YWJjZA=====", offset: 8 },
        struct { input: string, offset: integer } { input: "A!\n", offset: 1 },
        struct { input: string, offset: integer } { input: "A=\n", offset: 1 }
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

export function test_decode_bounds(mutable t: &testing::T) {
    let buf: [byte; 32] = ([byte; 32])::zero()
    let s = std_encoding.encode_to_string(buf[..])
    defer function() {
        {
            let err = recover()
            if err != nil {
                t.common.fatalf("Decode panicked unexpectedly: %v\n%s", err, debug::stack())
            }
        }
    }()
    let (n, err) = std_encoding.decode(buf[..], s as [byte])
    if n != buf.length() or err != nil {
        t.common.fatalf("StdEncoding.Decode = %d, %v, want %d, nil", n, err, buf.length())
    }
}

export function test_encoded_len(mutable t: &testing::T) {
    struct Test {
        enc: &Encoding,
        n: integer,
        want: int64,
    }
    let mutable tests: [Test] = [
        Test { enc: raw_std_encoding, n: 0, want: 0 },
        Test { enc: raw_std_encoding, n: 1, want: 2 },
        Test { enc: raw_std_encoding, n: 2, want: 3 },
        Test { enc: raw_std_encoding, n: 3, want: 4 },
        Test { enc: raw_std_encoding, n: 7, want: 10 }, Test { enc: std_encoding, n: 0, want: 0 },
        Test { enc: std_encoding, n: 1, want: 4 }, Test { enc: std_encoding, n: 2, want: 4 },
        Test { enc: std_encoding, n: 3, want: 4 }, Test { enc: std_encoding, n: 4, want: 8 },
        Test { enc: std_encoding, n: 7, want: 12 }
    ]
    when strconv::INT_SIZE is {
        32 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: (math::MAX_INT - 5) / 8 + 1, want: 357913942 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 4 * 3 + 2, want: math::MAX_INT })
        }
        64 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: (math::MAX_INT - 5) / 8 + 1, want: 1537228672809129302 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 4 * 3 + 2, want: math::MAX_INT })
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
    struct Test {
        enc: &Encoding,
        n: integer,
        want: int64,
    }
    let mutable tests: [Test] = [
        Test { enc: raw_std_encoding, n: 0, want: 0 },
        Test { enc: raw_std_encoding, n: 2, want: 1 },
        Test { enc: raw_std_encoding, n: 3, want: 2 },
        Test { enc: raw_std_encoding, n: 4, want: 3 },
        Test { enc: raw_std_encoding, n: 10, want: 7 }, Test { enc: std_encoding, n: 0, want: 0 },
        Test { enc: std_encoding, n: 4, want: 3 }, Test { enc: std_encoding, n: 8, want: 6 }
    ]
    when strconv::INT_SIZE is {
        32 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 6 + 1, want: 268435456 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT, want: 1610612735 })
        }
        64 => {
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT / 6 + 1, want: 1152921504606846976 })
            tests = tests.appending(Test { enc: raw_std_encoding, n: math::MAX_INT, want: 6917529027641081855 })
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

export function test_new_line_characters(mutable t: &testing::T) {
    // Each of these should decode to the string "sure", without errors.
    const EXPECTED = "sure"
    let examples = [
        "c3VyZQ==", "c3VyZQ==\r", "c3VyZQ==\n", "c3VyZQ==\r\n", "c3VyZ\r\nQ==", "c3V\ryZ\nQ==",
        "c3V\nyZ\rQ==", "c3VyZ\nQ==", "c3VyZQ\n==", "c3VyZQ=\n=", "c3VyZQ=\r\n\r\n="
    ]
    for e in examples {
        let (buf, err) = std_encoding.decode_string(e)
        if err != nil {
            t.common.errorf("Decode(%q) failed: %v", e, err)
            continue
        }
        {
            let s = buf as string
            if s != EXPECTED {
                t.common.errorf("Decode(%q) = %q, want %q", e, s, EXPECTED)
            }
        }
    }
}

struct NextRead {
    n: integer,
    err: Error,
}

// FaultInjectReader returns data from source, rate-limited
// and with the errors as written to nextc.
struct FaultInjectReader {
    source: string,
    nextc: Channel<NextRead>,
}

export function (mutable r: &FaultInjectReader).read(mutable p: [byte]) -> (integer, Error) {
    let nr = r.nextc.receive()
    if p.length() > nr.n {
        p = p[..<nr.n]
    }
    let n = p.copy_from(r.source)
    r.source = r.source[n..]
    return (n, nr.err)
}

// tests that we don't ignore errors from our underlying reader
export function test_decoder_issue3577(mutable t: &testing::T) {
    let next = Channel<NextRead>::new(10)
    let want_err = errors::new("my error")
    next.send(NextRead { n: 5, err: nil })
    next.send(NextRead { n: 10, err: want_err })
    next.send(NextRead { n: 0, err: want_err })
    let d = new_decoder(std_encoding, &FaultInjectReader { source: "VHdhcyBicmlsbGlnLCBhbmQgdGhlIHNsaXRoeSB0b3Zlcw==", nextc: next })
    let errc = Channel<Error>::new(1)
    concurrently { function() {
        let (_, err) = io::read_all(d)
        errc.send(err)
    }() }
    wait race {
        let err = errc.receive() => {
            if err != want_err {
                t.common.errorf("got error %v; want %v", err, want_err)
            }
        }
        time::after(5 * time::SECOND).receive() => {
            t.common.errorf("timeout; Decoder blocked without returning an error")
        }
    }
}

export function test_decoder_issue4779(mutable t: &testing::T) {
    let encoded = "CP/EAT8AAAEF\nAQEBAQEBAAAAAAAAAAMAAQIEBQYHCAkKCwEAAQUBAQEBAQEAAAAAAAAAAQACAwQFBgcICQoLEAAB\nBAEDAgQCBQcGCAUDDDMBAAIRAwQhEjEFQVFhEyJxgTIGFJGhsUIjJBVSwWIzNHKC0UMHJZJT8OHx\nY3M1FqKygyZEk1RkRcKjdDYX0lXiZfKzhMPTdePzRieUpIW0lcTU5PSltcXV5fVWZnaGlqa2xtbm\n9jdHV2d3h5ent8fX5/cRAAICAQIEBAMEBQYHBwYFNQEAAhEDITESBEFRYXEiEwUygZEUobFCI8FS\n0fAzJGLhcoKSQ1MVY3M08SUGFqKygwcmNcLSRJNUoxdkRVU2dGXi8rOEw9N14/NGlKSFtJXE1OT0\npbXF1eX1VmZ2hpamtsbW5vYnN0dXZ3eHl6e3x//aAAwDAQACEQMRAD8A9VSSSSUpJJJJSkkkJ+Tj\n1kiy1jCJJDnAcCTykpKkuQ6p/jN6FgmxlNduXawwAzaGH+V6jn/R/wCt71zdn+N/qL3kVYFNYB4N\nji6PDVjWpKp9TSXnvTf8bFNjg3qOEa2n6VlLpj/rT/pf567DpX1i6L1hs9Py67X8mqdtg/rUWbbf\n+gkp0kkkklKSSSSUpJJJJT//0PVUkkklKVLq3WMDpGI7KzrNjADtYNXvI/Mqr/Pd/q9W3vaxjnvM\nNaCXE9gNSvGPrf8AWS3qmba5jjsJhoB0DAf0NDf6sevf+/lf8Hj0JJATfWT6/dV6oXU1uOLQeKKn\nEQP+Hubtfe/+R7Mf/g7f5xcocp++Z11JMCJPgFBxOg7/AOuqDx8I/ikpkXkmSdU8mJIJA/O8EMAy\nj+mSARB/17pKVXYWHXjsj7yIex0PadzXMO1zT5KHoNA3HT8ietoGhgjsfA+CSnvvqh/jJtqsrwOv\n2b6NGNzXfTYexzJ+nU7/ALkf4P8Awv6P9KvTQQ4AgyDqCF85Pho3CTB7eHwXoH+LT65uZbX9X+o2\nbqbPb06551Y4\n"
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

export function test_decoder_issue7733(mutable t: &testing::T) {
    let (s, err) = std_encoding.decode_string("YWJjZA=====")
    let want = 8 as CorruptInputError
    if not reflect::deep_equal(want, err) {
        t.common.errorf("Error = %v; want CorruptInputError(8)", err)
    }
    if s as string != "abcd" {
        t.common.errorf("DecodeString = %q; want abcd", s)
    }
}

export function test_decoder_issue15656(mutable t: &testing::T) {
    let (_, mutable err) = std_encoding.strict().decode_string("WvLTlMrX9NpYDQlEIFlnDB==")
    let want = 22 as CorruptInputError
    if not reflect::deep_equal(want, err) {
        t.common.errorf("Error = %v; want CorruptInputError(22)", err)
    }
    (_, err) = std_encoding.strict().decode_string("WvLTlMrX9NpYDQlEIFlnDA==")
    if err != nil {
        t.common.errorf("Error = %v; want nil", err)
    }
    (_, err) = std_encoding.decode_string("WvLTlMrX9NpYDQlEIFlnDB==")
    if err != nil {
        t.common.errorf("Error = %v; want nil", err)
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

export function benchmark_decode_string(mutable b: &testing::B) {
    let sizes = [2, 4, 8, 64, 8192]
    let bench_func = function(mutable b: &testing::B, bench_size: integer) {
        let data = std_encoding.encode_to_string(([byte])::with_length(bench_size))
        b.set_bytes(data.length() as int64)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                std_encoding.decode_string(data)
                i += 1
            }
        }
    }
    for size in sizes {
        b.run(fmt::sprintf("%d", size), function(b: &testing::B) {
            bench_func(b, size)
        })
    }
}

export function benchmark_new_encoding(mutable b: &testing::B) {
    b.set_bytes(Encoding {}.decode_map.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            let e = new_encoding(ENCODE_STD)
            for v in e.decode_map {
                _ = v
            }
            i += 1
        }
    }
}

export function test_decoder_raw(mutable t: &testing::T) {
    let source = "AAAAAA"
    let want: [byte] = [0, 0, 0, 0]
    let (dec1, mutable err) = raw_url_encoding.decode_string(source)
    if err != nil or not bytes::equal(dec1, want) {
        t.common.errorf("RawURLEncoding.DecodeString(%q) = %x, %v, want %x, nil", source, dec1, err, want)
    }
    let mutable r = new_decoder(raw_url_encoding, bytes::new_reader(source as [byte]))
    let mutable dec2: [byte] = nil
    (dec2, err) = io::read_all(io::limit_reader(r, 100))
    if err != nil or not bytes::equal(dec2, want) {
        t.common.errorf("reading NewDecoder(RawURLEncoding, %q) = %x, %v, want %x, nil", source, dec2, err, want)
    }
    r = new_decoder(url_encoding, bytes::new_reader((source + "==") as [byte]))
    let mutable dec3: [byte] = nil
    (dec3, err) = io::read_all(r)
    if err != nil or not bytes::equal(dec3, want) {
        t.common.errorf("reading NewDecoder(URLEncoding, %q) = %x, %v, want %x, nil", source + "==", dec3, err, want)
    }
}
