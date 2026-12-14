// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
// This file is a simple protocol buffer encoder and decoder.
// The format is described at
// https://developers.google.com/protocol-buffers/docs/encoding
//
// A protocol message must implement the message interface:
//   decoder() []decoder
//   encode(*buffer)
//
// The decode method returns a slice indexed by field number that gives the
// function to decode that field.
// The encode method encodes its receiver into the given buffer.
//
// The two methods are simple enough to be implemented by hand rather than
// by using a protocol compiler.
//
// See profile.go for examples of messages implementing this interface.
//
// There is no support for groups, message sets, or "has" bits.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/proto.go
module profile

import errors
import fmt
import slices

struct Buffer {
    field: integer,
    typ: integer,
    u64: uint64,
    data: [byte],
    tmp: [byte; 16],
    tmp_lines: [Line],
}

type Decoder = (&Buffer, Message) -> Error

interface Message {
    private function decoder() -> [Decoder]
    private function encode(_: &Buffer)
}

function marshal(m: Message) -> [byte] {
    let mutable b = Buffer {}
    m.encode(&b)
    return b.data
}

function encode_varint(mutable b: &Buffer, mutable x: uint64) {
    while x >= 128 {
        b.data = b.data.appending((x as byte) | 0x80)
        x >>= 7
    }
    b.data = b.data.appending(x as byte)
}

function encode_length(b: &Buffer, tag: integer, len: integer) {
    encode_varint(b, ((tag as uint64) << 3) | 2)
    encode_varint(b, len as uint64)
}

function encode_uint64(b: &Buffer, tag: integer, x: uint64) {
    encode_varint(b, (tag as uint64) << 3)
    encode_varint(b, x)
}

function encode_uint64s(b: &Buffer, tag: integer, x: [uint64]) {
    if x.length() > 2 {
        let n1 = b.data.length()
        for u in x {
            encode_varint(b, u)
        }
        let n2 = b.data.length()
        encode_length(b, tag, n2 - n1)
        let n3 = b.data.length()
        b.tmp[..].copy_from(b.data[n2..<n3])
        b.data[n1 + n3 - n2..].copy_from(b.data[n1..<n2])
        b.data[n1..].copy_from(b.tmp[..<n3 - n2])
        return
    }
    for u in x {
        encode_uint64(b, tag, u)
    }
}

function encode_uint64_opt(b: &Buffer, tag: integer, x: uint64) {
    if x == 0 {
        return
    }
    encode_uint64(b, tag, x)
}

function encode_int64(b: &Buffer, tag: integer, x: int64) {
    let u = x as uint64
    encode_uint64(b, tag, u)
}

function encode_int64s(b: &Buffer, tag: integer, x: [int64]) {
    if x.length() > 2 {
        let n1 = b.data.length()
        for u in x {
            encode_varint(b, u as uint64)
        }
        let n2 = b.data.length()
        encode_length(b, tag, n2 - n1)
        let n3 = b.data.length()
        b.tmp[..].copy_from(b.data[n2..<n3])
        b.data[n1 + n3 - n2..].copy_from(b.data[n1..<n2])
        b.data[n1..].copy_from(b.tmp[..<n3 - n2])
        return
    }
    for u in x {
        encode_int64(b, tag, u)
    }
}

function encode_int64_opt(b: &Buffer, tag: integer, x: int64) {
    if x == 0 {
        return
    }
    encode_int64(b, tag, x)
}

function encode_string(mutable b: &Buffer, tag: integer, x: string) {
    encode_length(b, tag, x.length())
    b.data = b.data.extend(x)
}

function encode_strings(b: &Buffer, tag: integer, x: [string]) {
    for s in x {
        encode_string(b, tag, s)
    }
}

function encode_bool(b: &Buffer, tag: integer, x: boolean) {
    if x {
        encode_uint64(b, tag, 1)
    } else {
        encode_uint64(b, tag, 0)
    }
}

function encode_bool_opt(b: &Buffer, tag: integer, x: boolean) {
    if x {
        encode_bool(b, tag, x)
    }
}

function encode_message(b: &Buffer, tag: integer, m: Message) {
    let n1 = b.data.length()
    m.encode(b)
    let n2 = b.data.length()
    encode_length(b, tag, n2 - n1)
    let n3 = b.data.length()
    b.tmp[..].copy_from(b.data[n2..<n3])
    b.data[n1 + n3 - n2..].copy_from(b.data[n1..<n2])
    b.data[n1..].copy_from(b.tmp[..<n3 - n2])
}

function unmarshal(data: [byte], m: Message) -> Error {
    let mutable b = Buffer { data: data, typ: 2 }
    return decode_message(&b, m)
}

function le64(p: [byte]) -> uint64 {
    return (p[0] as uint64) | ((p[1] as uint64) << 8) | ((p[2] as uint64) << 16) | ((p[3] as uint64) << 24) | ((p[4] as uint64) << 32) | ((p[5] as uint64) << 40) | ((p[6] as uint64) << 48) | ((p[7] as uint64) << 56)
}

function le32(p: [byte]) -> uint32 {
    return (p[0] as uint32) | ((p[1] as uint32) << 8) | ((p[2] as uint32) << 16) | ((p[3] as uint32) << 24)
}

function peek_num_varints(mutable data: [byte]) -> integer {
    let mutable num_varints: integer = 0
    while data.length() > 0 {
        let mutable err: Error = nil
        {
            (_, data, err) = decode_varint(data)
            if err != nil {
                break
            }
        }
        num_varints += 1
    }
    return num_varints
}

function decode_varint(data: [byte]) -> (uint64, [byte], Error) {
    let mutable u: uint64 = 0
    {
        let mutable i = 0
        loop {
            if i >= 10 or i >= data.length() {
                return (0, nil, errors::new("bad varint"))
            }
            u |= ((data[i] & 0x7F) as uint64) << ((7 * i) as uint)
            if data[i] & 0x80 == 0 {
                return (u, data[i + 1..], nil)
            }
            i += 1
        }
    }
}

function decode_field(mutable b: &Buffer, mutable data: [byte]) -> ([byte], Error) {
    let mutable x: uint64 = 0
    let mutable err: Error = nil
    (x, data, err) = decode_varint(data)
    if err != nil {
        return (nil, err)
    }
    b.field = (x >> 3) as integer
    b.typ = (x & 7) as integer
    b.data = nil
    b.u64 = 0
    when b.typ is {
        0 => {
            (b.u64, data, err) = decode_varint(data)
            if err != nil {
                return (nil, err)
            }
        }
        1 => {
            if data.length() < 8 {
                return (nil, errors::new("not enough data"))
            }
            b.u64 = le64(data[..<8])
            data = data[8..]
        }
        2 => {
            let mutable n: uint64 = 0
            (n, data, err) = decode_varint(data)
            if err != nil {
                return (nil, err)
            }
            if n > data.length() as uint64 {
                return (nil, errors::new("too much data"))
            }
            b.data = data[..<n]
            data = data[n..]
        }
        5 => {
            if data.length() < 4 {
                return (nil, errors::new("not enough data"))
            }
            b.u64 = le32(data[..<4]) as uint64
            data = data[4..]
        }
        _ => {
            return (nil, fmt::errorf("unknown wire type: %d", b.typ))
        }
    }
    return (data, nil)
}

function check_type(b: &Buffer, typ: integer) -> Error {
    if b.typ != typ {
        return errors::new("type mismatch")
    }
    return nil
}

function decode_message(b: &Buffer, m: Message) -> Error {
    {
        let err = check_type(b, 2)
        if err != nil {
            return err
        }
    }
    let dec = m.decoder()
    let mutable data = b.data
    while data.length() > 0 {
        let mutable err: Error = nil
        (data, err) = decode_field(b, data)
        if err != nil {
            return err
        }
        if b.field >= dec.length() or dec[b.field] == nil {
            continue
        }
        {
            let err = dec[b.field](b, m)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function decode_int64(b: &Buffer, mutable x: &int64) -> Error {
    {
        let err = check_type(b, 0)
        if err != nil {
            return err
        }
    }
    *x = b.u64 as int64
    return nil
}

function decode_int64s(b: &Buffer, mutable x: &[int64]) -> Error {
    if b.typ == 2 {
        let data_len = peek_num_varints(b.data)
        *x = slices::grow(*x, data_len)
        let mutable data = b.data
        while data.length() > 0 {
            let mutable u: uint64 = 0
            let mutable err: Error = nil
            {
                (u, data, err) = decode_varint(data)
                if err != nil {
                    return err
                }
            }
            *x = (*x).appending(u as int64)
        }
        return nil
    }
    let mutable i: int64 = 0
    {
        let err = decode_int64(b, &i)
        if err != nil {
            return err
        }
    }
    *x = (*x).appending(i)
    return nil
}

function decode_uint64(b: &Buffer, mutable x: &uint64) -> Error {
    {
        let err = check_type(b, 0)
        if err != nil {
            return err
        }
    }
    *x = b.u64
    return nil
}

function decode_uint64s(b: &Buffer, mutable x: &[uint64]) -> Error {
    if b.typ == 2 {
        let data_len = peek_num_varints(b.data)
        *x = slices::grow(*x, data_len)
        let mutable data = b.data
        while data.length() > 0 {
            let mutable u: uint64 = 0
            let mutable err: Error = nil
            {
                (u, data, err) = decode_varint(data)
                if err != nil {
                    return err
                }
            }
            *x = (*x).appending(u)
        }
        return nil
    }
    let mutable u: uint64 = 0
    {
        let err = decode_uint64(b, &u)
        if err != nil {
            return err
        }
    }
    *x = (*x).appending(u)
    return nil
}

function decode_string(b: &Buffer, mutable x: &string) -> Error {
    {
        let err = check_type(b, 2)
        if err != nil {
            return err
        }
    }
    *x = b.data as string
    return nil
}

function decode_strings(b: &Buffer, mutable x: &[string]) -> Error {
    let mutable s: string = ""
    {
        let err = decode_string(b, &s)
        if err != nil {
            return err
        }
    }
    *x = (*x).appending(s)
    return nil
}

function decode_bool(b: &Buffer, mutable x: &boolean) -> Error {
    {
        let err = check_type(b, 0)
        if err != nil {
            return err
        }
    }
    if b.u64 as int64 == 0 {
        *x = false
    } else {
        *x = true
    }
    return nil
}
