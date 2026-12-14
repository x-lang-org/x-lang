// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements encoding/decoding of Ints.

// Translated from go1.27.5 src/math/big/intmarsh.go
module big

import bytes
import fmt

// Gob codec version. Permits backward-compatible changes to the encoding.
const INT_GOB_VERSION: byte = 1

// Int.gob_encode implements the [encoding/gob.GobEncoder] interface.
export function (x: &Int).gob_encode() -> ([byte], Error) {
    if x == nil {
        return (nil, nil)
    }
    let mutable buf = ([byte])::with_length(1 + x.abs_field.length() * S)
    let i = x.abs_field.bytes(buf) - 1
    let mutable b = INT_GOB_VERSION << 1
    if x.neg_field {
        b |= 1
    }
    buf[i] = b
    return (buf[i..], nil)
}

// Int.gob_decode implements the [encoding/gob.GobDecoder] interface.
export function (mutable z: &Int).gob_decode(buf: [byte]) -> Error {
    if buf.length() == 0 {
        *z = Int {}
        return nil
    }
    let b = buf[0]
    if b >> 1 != INT_GOB_VERSION {
        return fmt::errorf("Int.GobDecode: encoding version %d not supported", b >> 1)
    }
    z.neg_field = b & 1 != 0
    z.abs_field = z.abs_field.set_bytes(buf[1..])
    return nil
}

// Int.append_text implements the [encoding.TextAppender] interface.
export function (mutable x: &Int).append_text(b: [byte]) -> ([byte], Error) {
    return (x.append(b, 10), nil)
}

// Int.marshal_text implements the [encoding.TextMarshaler] interface.
export function (mutable x: &Int).marshal_text() -> ([byte], Error) {
    return x.append_text(nil)
}

// Int.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
export function (mutable z: &Int).unmarshal_text(text: [byte]) -> Error {
    {
        let (_, ok) = z.set_from_scanner(bytes::new_reader(text), 0)
        if not ok {
            return fmt::errorf("math/big: cannot unmarshal %q into a *big.Int", text)
        }
    }
    return nil
}

// Int.marshal_json implements the [encoding/json.Marshaler] interface.
export function (x: &Int).marshal_json() -> ([byte], Error) {
    if x == nil {
        return ("null" as [byte], nil)
    }
    return (x.abs_field.itoa(x.neg_field, 10), nil)
}

// Int.unmarshal_json implements the [encoding/json.Unmarshaler] interface.
export function (mutable z: &Int).unmarshal_json(text: [byte]) -> Error {
    if text as string == "null" {
        return nil
    }
    return z.unmarshal_text(text)
}
