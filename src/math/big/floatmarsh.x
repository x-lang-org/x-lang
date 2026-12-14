// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements encoding/decoding of Floats.

// Translated from go1.27.5 src/math/big/floatmarsh.go
module big

import errors
import fmt
import internal.byteorder

// Gob codec version. Permits backward-compatible changes to the encoding.
const FLOAT_GOB_VERSION: byte = 1

// FloatValue.gob_encode implements the [encoding/gob.GobEncoder] interface.
// The `FloatValue` value and all its attributes (precision,
// rounding mode, accuracy) are marshaled.
export function (x: &FloatValue).gob_encode() -> ([byte], Error) {
    if x == nil {
        return (nil, nil)
    }
    let mutable sz = 1 + 1 + 4
    let mutable n = 0
    if x.form == FINITE {
        n = ((x.prec_field + W - 1) / W) as integer
        if x.mant.length() < n {
            n = x.mant.length()
        }
        sz += 4 + n * S
    }
    let mutable buf = ([byte])::with_length(sz)
    buf[0] = FLOAT_GOB_VERSION
    let mutable b = (((x.mode_field & 7) as byte) << 5) | ((((x.acc_field + 1) & 3) as byte) << 3) | (((x.form & 3) as byte) << 1)
    if x.neg_field {
        b |= 1
    }
    buf[1] = b
    byteorder::be_put_uint32(buf[2..], x.prec_field)
    if x.form == FINITE {
        byteorder::be_put_uint32(buf[6..], x.exp as uint32)
        x.mant[x.mant.length() - n..].bytes(buf[10..])
    }
    return (buf, nil)
}

// FloatValue.gob_decode implements the [encoding/gob.GobDecoder] interface.
// The result is rounded per the precision and rounding mode of
// z unless z's precision is 0, in which case z is set exactly
// to the decoded value.
export function (mutable z: &FloatValue).gob_decode(buf: [byte]) -> Error {
    if buf.length() == 0 {
        *z = FloatValue {}
        return nil
    }
    if buf.length() < 6 {
        return errors::new("Float.GobDecode: buffer too small")
    }
    if buf[0] != FLOAT_GOB_VERSION {
        return fmt::errorf("Float.GobDecode: encoding version %d not supported", buf[0])
    }
    let old_prec = z.prec_field
    let old_mode = z.mode_field
    let b = buf[1]
    z.mode_field = ((b >> 5) & 7) as RoundingMode
    z.acc_field = (((b >> 3) & 3) as Accuracy) - 1
    z.form = ((b >> 1) & 3) as Form
    z.neg_field = b & 1 != 0
    z.prec_field = byteorder::be_uint32(buf[2..])
    if z.form == FINITE {
        if buf.length() < 10 {
            return errors::new("Float.GobDecode: buffer too small for finite form float")
        }
        z.exp = byteorder::be_uint32(buf[6..]) as int32
        z.mant = z.mant.set_bytes(buf[10..])
    }
    if old_prec != 0 {
        z.mode_field = old_mode
        z.set_prec(old_prec as uint)
    }
    {
        let msg = z.validate0()
        if msg != "" {
            return errors::new("Float.GobDecode: " + msg)
        }
    }
    return nil
}

// FloatValue.append_text implements the [encoding.TextAppender] interface.
// Only the `FloatValue` value is marshaled (in full precision), other
// attributes such as precision or accuracy are ignored.
export function (mutable x: &FloatValue).append_text(b: [byte]) -> ([byte], Error) {
    if x == nil {
        return (b.extend("<nil>"), nil)
    }
    return (x.append(b, 'g', -1), nil)
}

// FloatValue.marshal_text implements the [encoding.TextMarshaler] interface.
// Only the `FloatValue` value is marshaled (in full precision), other
// attributes such as precision or accuracy are ignored.
export function (mutable x: &FloatValue).marshal_text() -> ([byte], Error) {
    return x.append_text(nil)
}

// FloatValue.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
// The result is rounded per the precision and rounding mode of z.
// If z's precision is 0, it is changed to 64 before rounding takes
// effect.
export function (mutable z: &FloatValue).unmarshal_text(text: [byte]) -> Error {
    let (_, _, mutable err) = z.parse(text as string, 0)
    if err != nil {
        err = fmt::errorf("math/big: cannot unmarshal %q into a *big.Float (%v)", text, err)
    }
    return err
}
