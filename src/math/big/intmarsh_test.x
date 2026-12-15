// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/big/intmarsh_test.x
module big

import bytes
import encoding.gob
import encoding.json
import encoding.xml
import testing
import unsafe as _

//x:linkname encoding_tests math/big.encodingTests
let encoding_tests = [
    "0", "1", "2", "10", "1000", "1234567890",
    "298472983472983471903246121093472394872319615612417471234712061"
]

//x:linkname test_int_gob_encoding math/big.TestIntGobEncoding
export function test_int_gob_encoding(mutable t: &testing::T) {
    let mutable medium = bytes::Buffer {}
    let mutable enc = gob::new_encoder(&medium)
    let mutable dec = gob::new_decoder(&medium)
    for test in encoding_tests {
        for sign in (([string]) { "", "+", "-" }) {
            let x = sign + test
            medium.reset()
            let mutable tx = Int {}
            tx.set_string(x, 10)
            {
                let err = enc.encode(&tx)
                if err != nil {
                    t.errorf("encoding of %s failed: %s", &tx, err)
                    continue
                }
            }
            let mutable rx = Int {}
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
}

//x:linkname test_gob_encoding_nil_int_in_slice math/big.TestGobEncodingNilIntInSlice
// Sending a nil Int pointer (inside a slice) on a round trip through gob should yield a zero.
// TODO: top-level nils.
export function test_gob_encoding_nil_int_in_slice(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable enc = gob::new_encoder(buf)
    let mutable dec = gob::new_decoder(buf)
    let mutable in = ([&Int])::with_length(1)
    let mutable err = enc.encode(&in)
    if err != nil {
        t.errorf("gob encode failed: %q", err)
    }
    let mutable out: [&Int] = nil
    err = dec.decode(&out)
    if err != nil {
        t.fatalf("gob decode failed: %q", err)
    }
    if out.length() != 1 {
        t.fatalf("wrong len; want 1 got %d", out.length())
    }
    let mutable zero = Int {}
    if out[0].cmp(&zero) != 0 {
        t.fatalf("transmission of (*Int)(nil) failed: got %s want 0", out)
    }
}

//x:linkname test_int_json_encoding math/big.TestIntJSONEncoding
export function test_int_json_encoding(mutable t: &testing::T) {
    for test in encoding_tests {
        for sign in (([string]) { "", "+", "-" }) {
            let x = sign + test
            let mutable tx = Int {}
            tx.set_string(x, 10)
            let (b, err) = json::marshal(&tx)
            if err != nil {
                t.errorf("marshaling of %s failed: %s", &tx, err)
                continue
            }
            let mutable rx = Int {}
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

//x:linkname test_int_json_encoding_nil math/big.TestIntJSONEncodingNil
export function test_int_json_encoding_nil(mutable t: &testing::T) {
    let mutable x: &Int = nil
    let (b, err) = x.marshal_json()
    if err != nil {
        t.fatalf("marshaling of nil failed: %s", err)
    }
    let got = b as string
    let want = "null"
    if got != want {
        t.fatalf("marshaling of nil failed: got %s want %s", got, want)
    }
}

//x:linkname test_int_xml_encoding math/big.TestIntXMLEncoding
export function test_int_xml_encoding(mutable t: &testing::T) {
    for test in encoding_tests {
        for sign in (([string]) { "", "+", "-" }) {
            let x = sign + test
            let mutable tx = Int {}
            tx.set_string(x, 0)
            let (b, err) = xml::marshal(&tx)
            if err != nil {
                t.errorf("marshaling of %s failed: %s", &tx, err)
                continue
            }
            let mutable rx = Int {}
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

//x:linkname test_int_append_text math/big.TestIntAppendText
export function test_int_append_text(mutable t: &testing::T) {
    for test in encoding_tests {
        for sign in (([string]) { "", "+", "-" }) {
            let x = sign + test
            let mutable tx = Int {}
            tx.set_string(x, 10)
            let buf = ([byte])::with_length_and_capacity(4, 32)
            let (b, err) = tx.append_text(buf)
            if err != nil {
                t.errorf("marshaling of %s failed: %s", &tx, err)
                continue
            }
            let mutable rx = Int {}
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

//x:linkname test_int_append_text_nil math/big.TestIntAppendTextNil
export function test_int_append_text_nil(mutable t: &testing::T) {
    let mutable x: &Int = nil
    let buf = ([byte])::with_length_and_capacity(4, 16)
    let (data, _) = x.append_text(buf)
    if data[4..] as string != "<nil>" {
        t.errorf("got %q, want <nil>", data[4..])
    }
}
