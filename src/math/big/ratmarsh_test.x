// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/ratmarsh_test.go
module big

import bytes
import encoding.gob
import encoding.json
import encoding.xml
import testing
import unsafe as _

//go:linkname test_rat_gob_encoding math/big.TestRatGobEncoding
export function test_rat_gob_encoding(mutable t: &testing::T) {
    let mutable medium = bytes::Buffer {}
    let mutable enc = gob::new_encoder(&medium)
    let mutable dec = gob::new_decoder(&medium)
    for test in encoding_tests {
        medium.reset()
        let mutable tx = Rat {}
        tx.set_string(test + ".14159265")
        {
            let err = enc.encode(&tx)
            if err != nil {
                t.errorf("encoding of %s failed: %s", &tx, err)
                continue
            }
        }
        let mutable rx = Rat {}
        {
            let err = dec.decode(&rx)
            if err != nil {
                t.errorf("decoding of %s failed: %s", &tx, err)
                continue
            }
        }
        if rx.cmp(&tx) != 0 {
            t.errorf("transmission of %s failed: got %s want %s", &tx, &rx, &tx)
        }
    }
}

//go:linkname test_gob_encoding_nil_rat_in_slice math/big.TestGobEncodingNilRatInSlice
// Sending a nil Rat pointer (inside a slice) on a round trip through gob should yield a zero.
// TODO: top-level nils.
export function test_gob_encoding_nil_rat_in_slice(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable enc = gob::new_encoder(buf)
    let mutable dec = gob::new_decoder(buf)
    let mutable in = ([&Rat])::with_length(1)
    let mutable err = enc.encode(&in)
    if err != nil {
        t.errorf("gob encode failed: %q", err)
    }
    let mutable out: [&Rat] = nil
    err = dec.decode(&out)
    if err != nil {
        t.fatalf("gob decode failed: %q", err)
    }
    if out.length() != 1 {
        t.fatalf("wrong len; want 1 got %d", out.length())
    }
    let mutable zero = Rat {}
    if out[0].cmp(&zero) != 0 {
        t.fatalf("transmission of (*Int)(nil) failed: got %s want 0", out)
    }
}

//go:linkname rat_nums math/big.ratNums
let rat_nums = [
    "-141592653589793238462643383279502884197169399375105820974944592307816406286",
    "-1415926535897932384626433832795028841971", "-141592653589793", "-1", "0", "1",
    "141592653589793", "1415926535897932384626433832795028841971",
    "141592653589793238462643383279502884197169399375105820974944592307816406286"
]

//go:linkname rat_denoms math/big.ratDenoms
let rat_denoms = ["1", "718281828459045", "7182818284590452353602874713526624977572", "718281828459045235360287471352662497757247093699959574966967627724076630353"]

//go:linkname test_rat_json_encoding math/big.TestRatJSONEncoding
export function test_rat_json_encoding(mutable t: &testing::T) {
    for num in rat_nums {
        for denom in rat_denoms {
            let mutable tx = Rat {}
            tx.set_string(num + "/" + denom)
            let (b, err) = json::marshal(&tx)
            if err != nil {
                t.errorf("marshaling of %s failed: %s", &tx, err)
                continue
            }
            let mutable rx = Rat {}
            {
                let err = json::unmarshal(b, &rx)
                if err != nil {
                    t.errorf("unmarshaling of %s failed: %s", &tx, err)
                    continue
                }
            }
            if rx.cmp(&tx) != 0 {
                t.errorf("JSON encoding of %s failed: got %s want %s", &tx, &rx, &tx)
            }
        }
    }
}

//go:linkname test_rat_xml_encoding math/big.TestRatXMLEncoding
export function test_rat_xml_encoding(mutable t: &testing::T) {
    for num in rat_nums {
        for denom in rat_denoms {
            let mutable tx = Rat {}
            tx.set_string(num + "/" + denom)
            let (b, err) = xml::marshal(&tx)
            if err != nil {
                t.errorf("marshaling of %s failed: %s", &tx, err)
                continue
            }
            let mutable rx = Rat {}
            {
                let err = xml::unmarshal(b, &rx)
                if err != nil {
                    t.errorf("unmarshaling of %s failed: %s", &tx, err)
                    continue
                }
            }
            if rx.cmp(&tx) != 0 {
                t.errorf("XML encoding of %s failed: got %s want %s", &tx, &rx, &tx)
            }
        }
    }
}

//go:linkname test_rat_gob_decode_short_buffer math/big.TestRatGobDecodeShortBuffer
export function test_rat_gob_decode_short_buffer(mutable t: &testing::T) {
    for tc in [[0x2], [0x2, 0x0, 0x0, 0x0, 0xff], [0x2, 0xff, 0xff, 0xff, 0xff]] {
        let err = new_rat(1, 2).gob_decode(tc)
        if err == nil {
            t.error("expected GobDecode to return error for malformed input")
        }
    }
}

//go:linkname test_rat_append_text math/big.TestRatAppendText
export function test_rat_append_text(mutable t: &testing::T) {
    for num in rat_nums {
        for denom in rat_denoms {
            let mutable tx = Rat {}
            tx.set_string(num + "/" + denom)
            let buf = ([byte])::with_length_and_capacity(4, 32)
            let (b, err) = tx.append_text(buf)
            if err != nil {
                t.errorf("marshaling of %s failed: %s", &tx, err)
                continue
            }
            let mutable rx = Rat {}
            {
                let err = rx.unmarshal_text(b[4..])
                if err != nil {
                    t.errorf("unmarshaling of %s failed: %s", &tx, err)
                    continue
                }
            }
            if rx.cmp(&tx) != 0 {
                t.errorf("AppendText of %s failed: got %s want %s", &tx, &rx, &tx)
            }
        }
    }
}
