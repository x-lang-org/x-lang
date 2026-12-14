// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements encoding/decoding of Rats.

// Translated from go1.27.5 src/math/big/ratmarsh.go
module big

import errors
import fmt
import internal.byteorder
import math

// Gob codec version. Permits backward-compatible changes to the encoding.
const RAT_GOB_VERSION: byte = 1

// Rat.gob_encode implements the [encoding/gob.GobEncoder] interface.
export function (x: &Rat).gob_encode() -> ([byte], Error) {
    if x == nil {
        return (nil, nil)
    }
    let mutable buf = ([byte])::with_length(1 + 4 + (x.a.abs_field.length() + x.b.abs_field.length()) * S)
    let i = x.b.abs_field.bytes(buf)
    let mutable j = x.a.abs_field.bytes(buf[..<i])
    let n = i - j
    if n as uint32 as integer != n {
        return (nil, errors::new("Rat.GobEncode: numerator too large"))
    }
    byteorder::be_put_uint32(buf[j - 4..<j], n as uint32)
    j -= 1 + 4
    let mutable b = RAT_GOB_VERSION << 1
    if x.a.neg_field {
        b |= 1
    }
    buf[j] = b
    return (buf[j..], nil)
}

// Rat.gob_decode implements the [encoding/gob.GobDecoder] interface.
export function (mutable z: &Rat).gob_decode(buf: [byte]) -> Error {
    if buf.length() == 0 {
        *z = Rat {}
        return nil
    }
    if buf.length() < 5 {
        return errors::new("Rat.GobDecode: buffer too small")
    }
    let b = buf[0]
    if b >> 1 != RAT_GOB_VERSION {
        return fmt::errorf("Rat.GobDecode: encoding version %d not supported", b >> 1)
    }
    const J = 1 + 4
    let ln = byteorder::be_uint32(buf[J - 4..<J])
    if ln as uint64 > math::MAX_INT - J {
        return errors::new("Rat.GobDecode: invalid length")
    }
    let i = J + (ln as integer)
    if buf.length() < i {
        return errors::new("Rat.GobDecode: buffer too small")
    }
    z.a.neg_field = b & 1 != 0
    z.a.abs_field = z.a.abs_field.set_bytes(buf[J..<i])
    z.b.abs_field = z.b.abs_field.set_bytes(buf[i..])
    return nil
}

// Rat.append_text implements the [encoding.TextAppender] interface.
export function (mutable x: &Rat).append_text(b: [byte]) -> ([byte], Error) {
    if x.is_int() {
        return x.a.append_text(b)
    }
    return (x.marshal(b), nil)
}

// Rat.marshal_text implements the [encoding.TextMarshaler] interface.
export function (mutable x: &Rat).marshal_text() -> ([byte], Error) {
    return x.append_text(nil)
}

// Rat.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
export function (mutable z: &Rat).unmarshal_text(text: [byte]) -> Error {
    {
        let (_, ok) = z.set_string(text as string)
        if not ok {
            return fmt::errorf("math/big: cannot unmarshal %q into a *big.Rat", text)
        }
    }
    return nil
}
