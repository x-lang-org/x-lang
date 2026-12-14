// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/ascii85/ascii85_test.go
module ascii85

import bytes
import io
import strings
import testing

struct Testpair {
    decoded: string,
    encoded: string,
}

let bigtest = Testpair { decoded: "Man is distinguished, not only by his reason, but by this singular passion from " + "other animals, which is a lust of the mind, that by a perseverance of delight in " + "the continued and indefatigable generation of knowledge, exceeds the short " + "vehemence of any carnal pleasure.", encoded: "9jqo^BlbD-BleB1DJ+*+F(f,q/0JhKF<GL>Cj@.4Gp$d7F!,L7@<6@)/0JDEF<G%<+EV:2F!,\n" + "O<DJ+*.@<*K0@<6L(Df-\\0Ec5e;DffZ(EZee.Bl.9pF\"AGXBPCsi+DGm>@3BB/F*&OCAfu2/AKY\n" + "i(DIb:@FD,*)+C]U=@3BN#EcYf8ATD3s@q?d$AftVqCh[NqF<G:8+EV:.+Cf>-FD5W8ARlolDIa\n" + "l(DId<j@<?3r@:F%a+D58'ATD4$Bl@l3De:,-DJs`8ARoFb/0JMK@qB4^F!,R<AKZ&-DfTqBG%G\n" + ">uD.RTpAKYo'+CT/5+Cei#DII?(E,9)oF*2M7/c\n" }

let pairs: [Testpair] = [Testpair { decoded: "", encoded: "" }, bigtest, Testpair { decoded: "\000\000\000\000", encoded: "z" }]

function test_equal(mutable t: &testing::T, msg: string, args: [any]...) -> boolean {
    t.common.helper()
    if args[args.length() - 2] != args[args.length() - 1] {
        t.common.errorf(msg, args...)
        return false
    }
    return true
}

function strip85(s: string) -> string {
    let mutable t = ([byte])::with_length(s.length())
    let mutable w = 0
    {
        let mutable r = 0
        while r < s.length() {
            let c = s[r]
            if c > ' ' {
                t[w] = c
                w += 1
            }
            r += 1
        }
    }
    return t[0..<w] as string
}

export function test_encode(t: &testing::T) {
    for p in pairs {
        let mutable buf = ([byte])::with_length(max_encoded_len(p.decoded.length()))
        let n = encode(buf, p.decoded as [byte])
        buf = buf[0..<n]
        test_equal(t, "Encode(%q) = %q, want %q", p.decoded, strip85(buf as string), strip85(p.encoded))
    }
}

export function test_encoder(t: &testing::T) {
    for p in pairs {
        let mutable bb = &strings::Builder {}
        let encoder = new_encoder(bb)
        encoder.write(p.decoded as [byte])
        encoder.close()
        test_equal(t, "Encode(%q) = %q, want %q", p.decoded, strip85(bb.string()), strip85(p.encoded))
    }
}

export function test_encoder_buffering(t: &testing::T) {
    let input = bigtest.decoded as [byte]
    {
        let mutable bs = 1
        while bs <= 12 {
            let mutable bb = &strings::Builder {}
            let encoder = new_encoder(bb)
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
            test_equal(t, "Encoding/%d of %q = %q, want %q", bs, bigtest.decoded, strip85(bb.string()), strip85(bigtest.encoded))
            bs += 1
        }
    }
}

export function test_decode(t: &testing::T) {
    for p in pairs {
        let dbuf = ([byte])::with_length(4 * p.encoded.length())
        let (ndst, nsrc, err) = decode(dbuf, p.encoded as [byte], true)
        test_equal(t, "Decode(%q) = error %v, want %v", p.encoded, err, nil as Error)
        test_equal(t, "Decode(%q) = nsrc %v, want %v", p.encoded, nsrc, p.encoded.length())
        test_equal(t, "Decode(%q) = ndst %v, want %v", p.encoded, ndst, p.decoded.length())
        test_equal(t, "Decode(%q) = %q, want %q", p.encoded, dbuf[0..<ndst] as string, p.decoded)
    }
}

export function test_decoder(mutable t: &testing::T) {
    for p in pairs {
        let decoder = new_decoder(strings::new_reader(p.encoded))
        let (dbuf, err) = io::read_all(decoder)
        if err != nil {
            t.common.fatalf("Read from %q = %v, want nil", p.encoded, err)
        }
        test_equal(t, "Read from %q = length %v, want %v", p.encoded, dbuf.length(), p.decoded.length())
        test_equal(t, "Decoding of %q = %q, want %q", p.encoded, dbuf as string, p.decoded)
    }
}

export function test_decoder_buffering(mutable t: &testing::T) {
    {
        let mutable bs = 1
        while bs <= 12 {
            let decoder = new_decoder(strings::new_reader(bigtest.encoded))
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
    struct Corrupt {
        e: string,
        p: integer,
    }
    let examples: [Corrupt] = [Corrupt { e: "v", p: 0 }, Corrupt { e: "!z!!!!!!!!!", p: 1 }]
    for e in examples {
        let dbuf = ([byte])::with_length(4 * e.e.length())
        let (_, _, err) = decode(dbuf, e.e as [byte], true)
        when err is {
            CorruptInputError as err => {
                test_equal(t, "Corruption in %q at offset %v, want %v", e.e, err as integer, e.p)
            }
            _ => {
                t.common.error("Decoder failed to detect corruption in", e)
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
    let w = new_encoder(encoded)
    let (nn, mutable err) = w.write(raw)
    if nn != n or err != nil {
        t.common.fatalf("Encoder.Write(raw) = %d, %v want %d, nil", nn, err, n)
    }
    err = w.close()
    if err != nil {
        t.common.fatalf("Encoder.Close() = %v want nil", err)
    }
    let mutable decoded: [byte] = nil
    (decoded, err) = io::read_all(new_decoder(encoded))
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

export function test_decoder_internal_whitespace(mutable t: &testing::T) {
    let s = strings::repeat(" ", 2048) + "z"
    let (decoded, err) = io::read_all(new_decoder(strings::new_reader(s)))
    if err != nil {
        t.common.errorf("Decode gave error %v", err)
    }
    {
        let want = "\000\000\000\000" as [byte]
        if not bytes::equal(want, decoded) {
            t.common.errorf("Decode failed: got %v, want %v", decoded, want)
        }
    }
}
