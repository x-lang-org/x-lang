// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/big/floatmarsh_test.x
module big

import bytes
import encoding.gob
import encoding.json
import io
import strings
import testing
import unsafe as _

//x:linkname float_vals math/big.floatVals
let float_vals = [
    "0", "1", "0.1", "2.71828", "1234567890", "3.14e1234", "3.14e-1234",
    "0.738957395793475734757349579759957975985497e100",
    "0.73895739579347546656564656573475734957975995797598589749859834759476745986795497e100",
    "inf", "Inf"
]

//x:linkname test_float_gob_encoding math/big.TestFloatGobEncoding
export function test_float_gob_encoding(mutable t: &testing::T) {
    let mutable medium = bytes::Buffer {}
    let mutable enc = gob::new_encoder(&medium)
    let mutable dec = gob::new_decoder(&medium)
    for test in float_vals {
        for sign in (([string]) { "", "+", "-" }) {
            for prec in (([uint]) { 0, 1, 2, 10, 53, 64, 100, 1000 }) {
                for mode in (([RoundingMode]) { TO_NEAREST_EVEN, TO_NEAREST_AWAY, TO_ZERO, AWAY_FROM_ZERO, TO_NEGATIVE_INF, TO_POSITIVE_INF }) {
                    medium.reset()
                    let x = sign + test
                    let mutable tx = FloatValue {}
                    let (_, _, err) = tx.set_prec(prec).set_mode(mode).parse(x, 0)
                    if err != nil {
                        t.errorf("parsing of %s (%dbits, %v) failed (invalid test case): %v", x, prec, mode, err)
                        continue
                    }
                    if prec == 0 {
                        tx.set_prec(0)
                    }
                    {
                        let err = enc.encode(&tx)
                        if err != nil {
                            t.errorf("encoding of %v (%dbits, %v) failed: %v", &tx, prec, mode, err)
                            continue
                        }
                    }
                    let mutable rx = FloatValue {}
                    {
                        let err = dec.decode(&rx)
                        if err != nil {
                            t.errorf("decoding of %v (%dbits, %v) failed: %v", &tx, prec, mode, err)
                            continue
                        }
                    }
                    if rx.cmp(&tx) != 0 {
                        t.errorf("transmission of %s failed: got %s want %s", x, rx.string(), tx.string())
                        continue
                    }
                    if rx.prec() != prec {
                        t.errorf("transmission of %s's prec failed: got %d want %d", x, rx.prec(), prec)
                    }
                    if rx.mode() != mode {
                        t.errorf("transmission of %s's mode failed: got %s want %s", x, rx.mode(), mode)
                    }
                    if rx.acc() != tx.acc() {
                        t.errorf("transmission of %s's accuracy failed: got %s want %s", x, rx.acc(), tx.acc())
                    }
                }
            }
        }
    }
}

//x:linkname test_float_corrupt_gob math/big.TestFloatCorruptGob
export function test_float_corrupt_gob(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let tx = new_float(4 / 3).set_prec(1000).set_mode(TO_POSITIVE_INF)
    {
        let err = gob::new_encoder(&buf).encode(tx)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable b = buf.bytes()
    let mutable rx = FloatValue {}
    {
        let err = gob::new_decoder(bytes::new_reader(b)).decode(&rx)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = gob::new_decoder(bytes::new_reader(b[..<10])).decode(&rx)
        if err != io::err_unexpected_eof {
            t.errorf("got %v want EOF", err)
        }
    }
    b[1] = 0
    {
        let err = gob::new_decoder(bytes::new_reader(b)).decode(&rx)
        if err == nil {
            t.fatal("got nil want version error")
        }
    }
}

//x:linkname test_float_json_encoding math/big.TestFloatJSONEncoding
export function test_float_json_encoding(mutable t: &testing::T) {
    for test in float_vals {
        for sign in (([string]) { "", "+", "-" }) {
            for prec in (([uint]) { 0, 1, 2, 10, 53, 64, 100, 1000 }) {
                if prec > 53 and testing::short() {
                    continue
                }
                let x = sign + test
                let mutable tx = FloatValue {}
                let (_, _, mutable err) = tx.set_prec(prec).parse(x, 0)
                if err != nil {
                    t.errorf("parsing of %s (prec = %d) failed (invalid test case): %v", x, prec, err)
                    continue
                }
                let (b, _re_0_1) = json::marshal(&tx)
                err = _re_0_1
                if err != nil {
                    t.errorf("marshaling of %v (prec = %d) failed: %v", &tx, prec, err)
                    continue
                }
                let mutable rx = FloatValue {}
                rx.set_prec(prec)
                {
                    let err = json::unmarshal(b, &rx)
                    if err != nil {
                        t.errorf("unmarshaling of %v (prec = %d) failed: %v", &tx, prec, err)
                        continue
                    }
                }
                if rx.cmp(&tx) != 0 {
                    t.errorf("JSON encoding of %v (prec = %d) failed: got %v want %v", &tx, prec, &rx, &tx)
                }
            }
        }
    }
}

//x:linkname test_float_gob_decode_short_buffer math/big.TestFloatGobDecodeShortBuffer
export function test_float_gob_decode_short_buffer(mutable t: &testing::T) {
    for tc in (([[byte]]) { [0x1, 0x0, 0x0, 0x0], [0x1, 0xfa, 0x0, 0x0, 0x0, 0x0] }) {
        let err = new_float(0).gob_decode(tc)
        if err == nil {
            t.error("expected GobDecode to return error for malformed input")
        }
    }
}

//x:linkname test_float_gob_decode_invalid math/big.TestFloatGobDecodeInvalid
export function test_float_gob_decode_invalid(mutable t: &testing::T) {
    for tc in (([struct { buf: [byte], msg: string }]) { struct { buf: [byte], msg: string } { buf: [
        0x1, 0x2a, 0x20, 0x20, 0x20, 0x20, 0x0, 0x20, 0x20, 0x20, 0x0, 0x20, 0x20, 0x20, 0x20, 0x0,
        0x0, 0x0, 0x0, 0xc
    ], msg: "Float.GobDecode: msb not set in last word" }, struct { buf: [byte], msg: string } { buf: [1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0], msg: "Float.GobDecode: nonzero finite number with empty mantissa" } }) {
        let err = new_float(0).gob_decode(tc.buf)
        if err == nil or not strings::has_prefix(err.error(), tc.msg) {
            t.errorf("expected GobDecode error prefix: %s, got: %v", tc.msg, err)
        }
    }
}

//x:linkname test_float_append_text math/big.TestFloatAppendText
export function test_float_append_text(mutable t: &testing::T) {
    for test in float_vals {
        for sign in (([string]) { "", "+", "-" }) {
            for prec in (([uint]) { 0, 1, 2, 10, 53, 64, 100, 1000 }) {
                if prec > 53 and testing::short() {
                    continue
                }
                let x = sign + test
                let mutable tx = FloatValue {}
                let (_, _, mutable err) = tx.set_prec(prec).parse(x, 0)
                if err != nil {
                    t.errorf("parsing of %s (prec = %d) failed (invalid test case): %v", x, prec, err)
                    continue
                }
                let buf = ([byte])::with_length_and_capacity(4, 32)
                let (b, _re_1_1) = tx.append_text(buf)
                err = _re_1_1
                if err != nil {
                    t.errorf("marshaling of %v (prec = %d) failed: %v", &tx, prec, err)
                    continue
                }
                let mutable rx = FloatValue {}
                rx.set_prec(prec)
                {
                    let err = rx.unmarshal_text(b[4..])
                    if err != nil {
                        t.errorf("unmarshaling of %v (prec = %d) failed: %v", &tx, prec, err)
                        continue
                    }
                }
                if rx.cmp(&tx) != 0 {
                    t.errorf("AppendText of %v (prec = %d) failed: got %v want %v", &tx, prec, &rx, &tx)
                }
            }
        }
    }
}

//x:linkname test_float_append_text_nil math/big.TestFloatAppendTextNil
export function test_float_append_text_nil(mutable t: &testing::T) {
    let mutable x: &FloatValue = nil
    let buf = ([byte])::with_length_and_capacity(4, 16)
    let (data, _) = x.append_text(buf)
    if data[4..] as string != "<nil>" {
        t.errorf("got %q, want <nil>", data[4..])
    }
}
