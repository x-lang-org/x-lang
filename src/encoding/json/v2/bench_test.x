// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/v2/bench_test.x
module json_test

import bytes
import cmp
import fmt
import io
import os
import path
import reflect
import strings
import testing
import testing.iotest
import time
import encoding.json as jsonv1
import encoding.json as jsonv1in2
import encoding.json.internal.jsontest
import encoding.json.jsontext
import encoding.json.v2 as jsonv2

// bench_version is the version to benchmark (either "v1", "v1in2", or "v2").
let bench_version = cmp::or_else(os::getenv("BENCHMARK_VERSION"), "v2")

let json_funcs = function() -> struct { marshal: (any) -> ([byte], Error), unmarshal: ([byte], any) -> Error, encode_value: (io::Writer, [byte]) -> Error, encode_tokens: (io::Writer, [jsontext::Token]) -> Error, decode_value: (io::Reader) -> Error, decode_tokens: (io::Reader) -> Error } {
    let mutable funcs = struct { marshal: (any) -> ([byte], Error), unmarshal: ([byte], any) -> Error, encode_value: (io::Writer, [byte]) -> Error, encode_tokens: (io::Writer, [jsontext::Token]) -> Error, decode_value: (io::Reader) -> Error, decode_tokens: (io::Reader) -> Error } {}
    let ignore_eof = function(mutable err: Error) -> Error {
        if err == io::eof {
            err = nil
        }
        return err
    }
    when bench_version is {
        "v1" => {
            funcs.marshal = jsonv1::marshal
            funcs.unmarshal = jsonv1::unmarshal
            funcs.encode_value = function(w: io::Writer, b: [byte]) -> Error {
                return jsonv1::new_encoder(w).encode(b as jsonv1::RawMessage)
            }
            funcs.decode_value = function(r: io::Reader) -> Error {
                let mutable v: jsonv1::RawMessage = nil
                return jsonv1::new_decoder(r).decode(&v)
            }
            funcs.decode_tokens = function(r: io::Reader) -> Error {
                let mutable d = jsonv1::new_decoder(r)
                loop {
                    {
                        let (_, err) = d.token()
                        if err != nil {
                            return ignore_eof(err)
                        }
                    }
                }
            }
        }
        "v1in2" => {
            funcs.marshal = jsonv1in2::marshal
            funcs.unmarshal = jsonv1in2::unmarshal
            funcs.encode_value = function(w: io::Writer, b: [byte]) -> Error {
                return jsonv1in2::new_encoder(w).encode(b as jsonv1in2::RawMessage)
            }
            funcs.decode_value = function(r: io::Reader) -> Error {
                let mutable v: jsonv1in2::RawMessage = nil
                return jsonv1in2::new_decoder(r).decode(&v)
            }
            funcs.decode_tokens = function(r: io::Reader) -> Error {
                let mutable d = jsonv1in2::new_decoder(r)
                loop {
                    {
                        let (_, err) = d.token()
                        if err != nil {
                            return ignore_eof(err)
                        }
                    }
                }
            }
        }
        "v2" => {
            funcs.marshal = function(v: any) -> ([byte], Error) {
                return jsonv2::marshal(v)
            }
            funcs.unmarshal = function(b: [byte], v: any) -> Error {
                return jsonv2::unmarshal(b, v)
            }
            funcs.encode_value = function(w: io::Writer, b: [byte]) -> Error {
                return jsontext::new_encoder(w).write_value(b)
            }
            funcs.encode_tokens = function(w: io::Writer, toks: [jsontext::Token]) -> Error {
                let mutable e = jsontext::new_encoder(w)
                for tok in toks {
                    {
                        let err = e.write_token(tok)
                        if err != nil {
                            return err
                        }
                    }
                }
                return nil
            }
            funcs.decode_value = function(r: io::Reader) -> Error {
                let (_, err) = jsontext::new_decoder(r).read_value()
                return err
            }
            funcs.decode_tokens = function(r: io::Reader) -> Error {
                let mutable d = jsontext::new_decoder(r)
                loop {
                    {
                        let (_, err) = d.read_token()
                        if err != nil {
                            return ignore_eof(err)
                        }
                    }
                }
            }
        }
        _ => {
            panic("unknown version: " + bench_version)
        }
    }
    return funcs
}()

// BytesBuffer is identical to bytes.Buffer,
// but a different type to avoid any optimizations for bytes.Buffer.
struct BytesBuffer {
    export &bytes::Buffer,
}

export function (self_recv: BytesBuffer).available() -> integer {
    return self_recv.Buffer.available()
}

export function (self_recv: BytesBuffer).available_buffer() -> [byte] {
    return self_recv.Buffer.available_buffer()
}

export function (self_recv: BytesBuffer).bytes() -> [byte] {
    return self_recv.Buffer.bytes()
}

export function (self_recv: BytesBuffer).cap() -> integer {
    return self_recv.Buffer.cap()
}

export function (self_recv: BytesBuffer).grow(n: integer) {
    self_recv.Buffer.grow(n)
}

export function (self_recv: BytesBuffer).len() -> integer {
    return self_recv.Buffer.len()
}

export function (self_recv: BytesBuffer).next(n: integer) -> [byte] {
    return self_recv.Buffer.next(n)
}

export function (self_recv: BytesBuffer).peek(n: integer) -> ([byte], Error) {
    return self_recv.Buffer.peek(n)
}

export function (self_recv: BytesBuffer).read(p: [byte]) -> (integer, Error) {
    return self_recv.Buffer.read(p)
}

export function (self_recv: BytesBuffer).read_byte() -> (byte, Error) {
    return self_recv.Buffer.read_byte()
}

export function (self_recv: BytesBuffer).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.Buffer.read_bytes(delim)
}

export function (self_recv: BytesBuffer).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.Buffer.read_from(r)
}

export function (self_recv: BytesBuffer).read_rune() -> (int32, integer, Error) {
    return self_recv.Buffer.read_rune()
}

export function (self_recv: BytesBuffer).read_string(delim: byte) -> (string, Error) {
    return self_recv.Buffer.read_string(delim)
}

export function (self_recv: BytesBuffer).reset() {
    self_recv.Buffer.reset()
}

export function (self_recv: BytesBuffer).string() -> string {
    return self_recv.Buffer.string()
}

export function (self_recv: BytesBuffer).truncate(n: integer) {
    self_recv.Buffer.truncate(n)
}

export function (self_recv: BytesBuffer).unread_byte() -> Error {
    return self_recv.Buffer.unread_byte()
}

export function (self_recv: BytesBuffer).unread_rune() -> Error {
    return self_recv.Buffer.unread_rune()
}

export function (self_recv: BytesBuffer).write(p: [byte]) -> (integer, Error) {
    return self_recv.Buffer.write(p)
}

export function (self_recv: BytesBuffer).write_byte(c: byte) -> Error {
    return self_recv.Buffer.write_byte(c)
}

export function (self_recv: BytesBuffer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.Buffer.write_rune(r)
}

export function (self_recv: BytesBuffer).write_string(s: string) -> (integer, Error) {
    return self_recv.Buffer.write_string(s)
}

export function (self_recv: BytesBuffer).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.Buffer.write_to(w)
}

function addr<T>(mutable v: T) -> &T {
    return &v
}

function len64<Bytes: [byte] | string>(in: Bytes) -> int64 {
    return in.length() as int64
}

let arshal_testdata: [struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean }] = [struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Bool",
    raw: "true" as [byte],
    val: addr(true),
    new: function() -> any {
        return &boolean::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "String",
    raw: "\"hello, world!\"" as [byte],
    val: addr("hello, world!"),
    new: function() -> any {
        return &string::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Int",
    raw: "-1234" as [byte],
    val: addr((-1234) as int64),
    new: function() -> any {
        return &int64::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Uint",
    raw: "1234" as [byte],
    val: addr(1234 as uint64),
    new: function() -> any {
        return &uint64::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Float",
    raw: "12.34" as [byte],
    val: addr(12.34 as float),
    new: function() -> any {
        return &float::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Map/ManyEmpty",
    raw: "[{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}]" as [byte],
    val: addr(function() -> [{string: string}] {
        let mutable out: [{string: string}] = nil
        for _ in 0..<100 {
            out = out.appending(({string: string})::new())
        }
        return out
    }()),
    new: function() -> any {
        return &([{string: string}])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Map/OneLarge",
    raw: "{\"A\":\"A\",\"B\":\"B\",\"C\":\"C\",\"D\":\"D\",\"E\":\"E\",\"F\":\"F\",\"G\":\"G\",\"H\":\"H\",\"I\":\"I\",\"J\":\"J\",\"K\":\"K\",\"L\":\"L\",\"M\":\"M\",\"N\":\"N\",\"O\":\"O\",\"P\":\"P\",\"Q\":\"Q\",\"R\":\"R\",\"S\":\"S\",\"T\":\"T\",\"U\":\"U\",\"V\":\"V\",\"W\":\"W\",\"X\":\"X\",\"Y\":\"Y\",\"Z\":\"Z\"}" as [byte],
    val: addr(({string: string}) {
        "A": "A",
        "B": "B",
        "C": "C",
        "D": "D",
        "E": "E",
        "F": "F",
        "G": "G",
        "H": "H",
        "I": "I",
        "J": "J",
        "K": "K",
        "L": "L",
        "M": "M",
        "N": "N",
        "O": "O",
        "P": "P",
        "Q": "Q",
        "R": "R",
        "S": "S",
        "T": "T",
        "U": "U",
        "V": "V",
        "W": "W",
        "X": "X",
        "Y": "Y",
        "Z": "Z",
    }),
    new: function() -> any {
        return &({string: string})::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Map/ManySmall",
    raw: "{\"A\":{\"K\":\"V\"},\"B\":{\"K\":\"V\"},\"C\":{\"K\":\"V\"},\"D\":{\"K\":\"V\"},\"E\":{\"K\":\"V\"},\"F\":{\"K\":\"V\"},\"G\":{\"K\":\"V\"},\"H\":{\"K\":\"V\"},\"I\":{\"K\":\"V\"},\"J\":{\"K\":\"V\"},\"K\":{\"K\":\"V\"},\"L\":{\"K\":\"V\"},\"M\":{\"K\":\"V\"},\"N\":{\"K\":\"V\"},\"O\":{\"K\":\"V\"},\"P\":{\"K\":\"V\"},\"Q\":{\"K\":\"V\"},\"R\":{\"K\":\"V\"},\"S\":{\"K\":\"V\"},\"T\":{\"K\":\"V\"},\"U\":{\"K\":\"V\"},\"V\":{\"K\":\"V\"},\"W\":{\"K\":\"V\"},\"X\":{\"K\":\"V\"},\"Y\":{\"K\":\"V\"},\"Z\":{\"K\":\"V\"}}" as [byte],
    val: addr(({string: {string: string}}) {
        "A": { "K": "V" },
        "B": { "K": "V" },
        "C": { "K": "V" },
        "D": { "K": "V" },
        "E": { "K": "V" },
        "F": { "K": "V" },
        "G": { "K": "V" },
        "H": { "K": "V" },
        "I": { "K": "V" },
        "J": { "K": "V" },
        "K": { "K": "V" },
        "L": { "K": "V" },
        "M": { "K": "V" },
        "N": { "K": "V" },
        "O": { "K": "V" },
        "P": { "K": "V" },
        "Q": { "K": "V" },
        "R": { "K": "V" },
        "S": { "K": "V" },
        "T": { "K": "V" },
        "U": { "K": "V" },
        "V": { "K": "V" },
        "W": { "K": "V" },
        "X": { "K": "V" },
        "Y": { "K": "V" },
        "Z": { "K": "V" },
    }),
    new: function() -> any {
        return &({string: {string: string}})::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Struct/ManyEmpty",
    raw: "[{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{}]" as [byte],
    val: addr(([struct {}])::with_length(100)),
    new: function() -> any {
        return &([struct {}])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Struct/OneLarge",
    raw: "{\"A\":\"A\",\"B\":\"B\",\"C\":\"C\",\"D\":\"D\",\"E\":\"E\",\"F\":\"F\",\"G\":\"G\",\"H\":\"H\",\"I\":\"I\",\"J\":\"J\",\"K\":\"K\",\"L\":\"L\",\"M\":\"M\",\"N\":\"N\",\"O\":\"O\",\"P\":\"P\",\"Q\":\"Q\",\"R\":\"R\",\"S\":\"S\",\"T\":\"T\",\"U\":\"U\",\"V\":\"V\",\"W\":\"W\",\"X\":\"X\",\"Y\":\"Y\",\"Z\":\"Z\"}" as [byte],
    val: addr(struct { export a: string `json:"A"`, export b: string `json:"B"`, export c: string `json:"C"`, export d: string `json:"D"`, export e: string `json:"E"`, export f: string `json:"F"`, export g: string `json:"G"`, export h: string `json:"H"`, export i: string `json:"I"`, export j: string `json:"J"`, export k: string `json:"K"`, export l: string `json:"L"`, export m: string `json:"M"`, export n: string `json:"N"`, export o: string `json:"O"`, export p: string `json:"P"`, export q: string `json:"Q"`, export r: string `json:"R"`, export s: string `json:"S"`, export t: string `json:"T"`, export u: string `json:"U"`, export v: string `json:"V"`, export w: string `json:"W"`, export x: string `json:"X"`, export y: string `json:"Y"`, export z: string `json:"Z"` } {
        a: "A",
        b: "B",
        c: "C",
        d: "D",
        e: "E",
        f: "F",
        g: "G",
        h: "H",
        i: "I",
        j: "J",
        k: "K",
        l: "L",
        m: "M",
        n: "N",
        o: "O",
        p: "P",
        q: "Q",
        r: "R",
        s: "S",
        t: "T",
        u: "U",
        v: "V",
        w: "W",
        x: "X",
        y: "Y",
        z: "Z",
    }),
    new: function() -> any {
        return &struct { export a: string `json:"A"`, export b: string `json:"B"`, export c: string `json:"C"`, export d: string `json:"D"`, export e: string `json:"E"`, export f: string `json:"F"`, export g: string `json:"G"`, export h: string `json:"H"`, export i: string `json:"I"`, export j: string `json:"J"`, export k: string `json:"K"`, export l: string `json:"L"`, export m: string `json:"M"`, export n: string `json:"N"`, export o: string `json:"O"`, export p: string `json:"P"`, export q: string `json:"Q"`, export r: string `json:"R"`, export s: string `json:"S"`, export t: string `json:"T"`, export u: string `json:"U"`, export v: string `json:"V"`, export w: string `json:"W"`, export x: string `json:"X"`, export y: string `json:"Y"`, export z: string `json:"Z"` } {}
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Struct/ManySmall",
    raw: "{\"A\":{\"K\":\"V\"},\"B\":{\"K\":\"V\"},\"C\":{\"K\":\"V\"},\"D\":{\"K\":\"V\"},\"E\":{\"K\":\"V\"},\"F\":{\"K\":\"V\"},\"G\":{\"K\":\"V\"},\"H\":{\"K\":\"V\"},\"I\":{\"K\":\"V\"},\"J\":{\"K\":\"V\"},\"K\":{\"K\":\"V\"},\"L\":{\"K\":\"V\"},\"M\":{\"K\":\"V\"},\"N\":{\"K\":\"V\"},\"O\":{\"K\":\"V\"},\"P\":{\"K\":\"V\"},\"Q\":{\"K\":\"V\"},\"R\":{\"K\":\"V\"},\"S\":{\"K\":\"V\"},\"T\":{\"K\":\"V\"},\"U\":{\"K\":\"V\"},\"V\":{\"K\":\"V\"},\"W\":{\"K\":\"V\"},\"X\":{\"K\":\"V\"},\"Y\":{\"K\":\"V\"},\"Z\":{\"K\":\"V\"}}" as [byte],
    val: function() -> any {
        let v = struct { export k: string `json:"K"` } { k: "V" }
        return addr(struct { export a: struct { export k: string `json:"K"` } `json:"A"`, export b: struct { export k: string `json:"K"` } `json:"B"`, export c: struct { export k: string `json:"K"` } `json:"C"`, export d: struct { export k: string `json:"K"` } `json:"D"`, export e: struct { export k: string `json:"K"` } `json:"E"`, export f: struct { export k: string `json:"K"` } `json:"F"`, export g: struct { export k: string `json:"K"` } `json:"G"`, export h: struct { export k: string `json:"K"` } `json:"H"`, export i: struct { export k: string `json:"K"` } `json:"I"`, export j: struct { export k: string `json:"K"` } `json:"J"`, export k: struct { export k: string `json:"K"` } `json:"K"`, export l: struct { export k: string `json:"K"` } `json:"L"`, export m: struct { export k: string `json:"K"` } `json:"M"`, export n: struct { export k: string `json:"K"` } `json:"N"`, export o: struct { export k: string `json:"K"` } `json:"O"`, export p: struct { export k: string `json:"K"` } `json:"P"`, export q: struct { export k: string `json:"K"` } `json:"Q"`, export r: struct { export k: string `json:"K"` } `json:"R"`, export s: struct { export k: string `json:"K"` } `json:"S"`, export t: struct { export k: string `json:"K"` } `json:"T"`, export u: struct { export k: string `json:"K"` } `json:"U"`, export v: struct { export k: string `json:"K"` } `json:"V"`, export w: struct { export k: string `json:"K"` } `json:"W"`, export x: struct { export k: string `json:"K"` } `json:"X"`, export y: struct { export k: string `json:"K"` } `json:"Y"`, export z: struct { export k: string `json:"K"` } `json:"Z"` } {
            a: v,
            b: v,
            c: v,
            d: v,
            e: v,
            f: v,
            g: v,
            h: v,
            i: v,
            j: v,
            k: v,
            l: v,
            m: v,
            n: v,
            o: v,
            p: v,
            q: v,
            r: v,
            s: v,
            t: v,
            u: v,
            v: v,
            w: v,
            x: v,
            y: v,
            z: v,
        })
    }(),
    new: function() -> any {
        return &struct { export a: struct { export k: string `json:"K"` } `json:"A"`, export b: struct { export k: string `json:"K"` } `json:"B"`, export c: struct { export k: string `json:"K"` } `json:"C"`, export d: struct { export k: string `json:"K"` } `json:"D"`, export e: struct { export k: string `json:"K"` } `json:"E"`, export f: struct { export k: string `json:"K"` } `json:"F"`, export g: struct { export k: string `json:"K"` } `json:"G"`, export h: struct { export k: string `json:"K"` } `json:"H"`, export i: struct { export k: string `json:"K"` } `json:"I"`, export j: struct { export k: string `json:"K"` } `json:"J"`, export k: struct { export k: string `json:"K"` } `json:"K"`, export l: struct { export k: string `json:"K"` } `json:"L"`, export m: struct { export k: string `json:"K"` } `json:"M"`, export n: struct { export k: string `json:"K"` } `json:"N"`, export o: struct { export k: string `json:"K"` } `json:"O"`, export p: struct { export k: string `json:"K"` } `json:"P"`, export q: struct { export k: string `json:"K"` } `json:"Q"`, export r: struct { export k: string `json:"K"` } `json:"R"`, export s: struct { export k: string `json:"K"` } `json:"S"`, export t: struct { export k: string `json:"K"` } `json:"T"`, export u: struct { export k: string `json:"K"` } `json:"U"`, export v: struct { export k: string `json:"K"` } `json:"V"`, export w: struct { export k: string `json:"K"` } `json:"W"`, export x: struct { export k: string `json:"K"` } `json:"X"`, export y: struct { export k: string `json:"K"` } `json:"Y"`, export z: struct { export k: string `json:"K"` } `json:"Z"` } {}
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Slice/ManyEmpty",
    raw: "[[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[]]" as [byte],
    val: addr(function() -> [[string]] {
        let mutable out: [[string]] = nil
        for _ in 0..<100 {
            out = out.appending(([string])::with_length(0))
        }
        return out
    }()),
    new: function() -> any {
        return &([[string]])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Slice/OneLarge",
    raw: "[\"A\",\"B\",\"C\",\"D\",\"E\",\"F\",\"G\",\"H\",\"I\",\"J\",\"K\",\"L\",\"M\",\"N\",\"O\",\"P\",\"Q\",\"R\",\"S\",\"T\",\"U\",\"V\",\"W\",\"X\",\"Y\",\"Z\"]" as [byte],
    val: addr(([string]) { "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z" }),
    new: function() -> any {
        return &([string])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Slice/ManySmall",
    raw: "[[\"A\"],[\"B\"],[\"C\"],[\"D\"],[\"E\"],[\"F\"],[\"G\"],[\"H\"],[\"I\"],[\"J\"],[\"K\"],[\"L\"],[\"M\"],[\"N\"],[\"O\"],[\"P\"],[\"Q\"],[\"R\"],[\"S\"],[\"T\"],[\"U\"],[\"V\"],[\"W\"],[\"X\"],[\"Y\"],[\"Z\"]]" as [byte],
    val: addr(([[string]]) { ["A"], ["B"], ["C"], ["D"], ["E"], ["F"], ["G"], ["H"], ["I"], ["J"], ["K"], ["L"], ["M"], ["N"], ["O"], ["P"], ["Q"], ["R"], ["S"], ["T"], ["U"], ["V"], ["W"], ["X"], ["Y"], ["Z"] }),
    new: function() -> any {
        return &([[string]])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Array/OneLarge",
    raw: "[\"A\",\"B\",\"C\",\"D\",\"E\",\"F\",\"G\",\"H\",\"I\",\"J\",\"K\",\"L\",\"M\",\"N\",\"O\",\"P\",\"Q\",\"R\",\"S\",\"T\",\"U\",\"V\",\"W\",\"X\",\"Y\",\"Z\"]" as [byte],
    val: addr(([string; 26]) { "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z" }),
    new: function() -> any {
        return &([string; 26])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Array/ManySmall",
    raw: "[[\"A\"],[\"B\"],[\"C\"],[\"D\"],[\"E\"],[\"F\"],[\"G\"],[\"H\"],[\"I\"],[\"J\"],[\"K\"],[\"L\"],[\"M\"],[\"N\"],[\"O\"],[\"P\"],[\"Q\"],[\"R\"],[\"S\"],[\"T\"],[\"U\"],[\"V\"],[\"W\"],[\"X\"],[\"Y\"],[\"Z\"]]" as [byte],
    val: addr(([[string; 1]; 26]) { ([string; 1]) { "A" }, ([string; 1]) { "B" }, ([string; 1]) { "C" }, ([string; 1]) { "D" }, ([string; 1]) { "E" }, ([string; 1]) { "F" }, ([string; 1]) { "G" }, ([string; 1]) { "H" }, ([string; 1]) { "I" }, ([string; 1]) { "J" }, ([string; 1]) { "K" }, ([string; 1]) { "L" }, ([string; 1]) { "M" }, ([string; 1]) { "N" }, ([string; 1]) { "O" }, ([string; 1]) { "P" }, ([string; 1]) { "Q" }, ([string; 1]) { "R" }, ([string; 1]) { "S" }, ([string; 1]) { "T" }, ([string; 1]) { "U" }, ([string; 1]) { "V" }, ([string; 1]) { "W" }, ([string; 1]) { "X" }, ([string; 1]) { "Y" }, ([string; 1]) { "Z" } }),
    new: function() -> any {
        return &([[string; 1]; 26])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Bytes/Slice",
    raw: "\"47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=\"" as [byte],
    val: addr(([byte]) { 0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14, 0x9a, 0xfb, 0xf4, 0xc8, 0x99, 0x6f, 0xb9, 0x24, 0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c, 0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55 }),
    new: function() -> any {
        return &([byte])::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Bytes/Array",
    raw: "\"47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=\"" as [byte],
    val: addr(([byte; 32]) { 0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14, 0x9a, 0xfb, 0xf4, 0xc8, 0x99, 0x6f, 0xb9, 0x24, 0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c, 0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55 }),
    new: function() -> any {
        return &([byte; 32])::zero()
    },
    skip_v1: true,
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Pointer",
    raw: "true" as [byte],
    val: addr(addr(addr(addr(addr(addr(addr(addr(addr(addr(addr(true))))))))))),
    new: function() -> any {
        return &(&&&&&&&&&&boolean)::zero()
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "TextArshal",
    raw: "\"method\"" as [byte],
    val: &TextArshaler {},
    new: function() -> any {
        return &TextArshaler {}
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "JSONArshalV1",
    raw: "\"method\"" as [byte],
    val: &JsonArshalerV1 {},
    new: function() -> any {
        return &JsonArshalerV1 {}
    },
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "JSONArshalV2",
    raw: "\"method\"" as [byte],
    val: &JsonArshalerV2 {},
    new: function() -> any {
        return &JsonArshalerV2 {}
    },
    skip_v1: true,
}, struct { name: string, raw: [byte], val: any, new: () -> any, skip_v1: boolean } {
    name: "Time",
    raw: "\"2006-01-02T22:04:05Z\"" as [byte],
    val: addr(time::unix(1136239445, 0).utc()),
    new: function() -> any {
        return &time::Time {}
    },
}]

struct TextArshaler {
    _: [integer; 4],
}

export function (TextArshaler).marshal_text() -> ([byte], Error) {
    return ("method" as [byte], nil)
}

export function (&TextArshaler).unmarshal_text(b: [byte]) -> Error {
    if b as string != "method" {
        return fmt::errorf("UnmarshalText: got %q, want %q", b, "method")
    }
    return nil
}

struct JsonArshalerV1 {
    _: [integer; 4],
}

export function (JsonArshalerV1).marshal_json() -> ([byte], Error) {
    return ("\"method\"" as [byte], nil)
}

export function (&JsonArshalerV1).unmarshal_json(b: [byte]) -> Error {
    if b as string != "\"method\"" {
        return fmt::errorf("UnmarshalJSON: got %q, want %q", b, "\"method\"")
    }
    return nil
}

struct JsonArshalerV2 {
    _: [integer; 4],
}

export function (JsonArshalerV2).marshal_json_to(mutable enc: &jsontext::Encoder) -> Error {
    return enc.write_token(jsontext::string_val("method"))
}

export function (&JsonArshalerV2).unmarshal_json_from(mutable dec: &jsontext::Decoder) -> Error {
    let (b, err) = dec.read_value()
    if b as string != "\"method\"" {
        return fmt::errorf("UnmarshalJSONFrom: got %q, want %q", b, "\"method\"")
    }
    return err
}

export function test_benchmark_unmarshal(t: &testing::T) {
    run_unmarshal(t)
}

export function benchmark_unmarshal(b: &testing::B) {
    run_unmarshal(b)
}

function run_unmarshal(tb: testing::TB) {
    for tt in arshal_testdata {
        if tt.skip_v1 and strings::has_prefix(bench_version, "v1") {
            run_test_or_bench(tb, tt.name, 0, function(tb: testing::TB) {
                tb.skip("not supported in v1")
            })
            return
        }
        let mutable val: any = nil
        let mutable run = function(tb: testing::TB) {
            val = tt.new()
            {
                let err = json_funcs.unmarshal(tt.raw, val)
                if err != nil {
                    tb.fatalf("Unmarshal error: %v", err)
                }
            }
        }
        {
            let (_, ok) = try_as<&testing::T>(tb)
            if ok {
                let run0 = run
                run = function(tb: testing::TB) {
                    run0(tb)
                    if not reflect::deep_equal(val, tt.val) {
                        tb.fatalf("Unmarshal output mismatch:\ngot  %v\nwant %v", val, tt.val)
                    }
                }
            }
        }
        run_test_or_bench(tb, tt.name, len64(tt.raw), run)
    }
}

export function test_benchmark_marshal(t: &testing::T) {
    run_marshal(t)
}

export function benchmark_marshal(b: &testing::B) {
    run_marshal(b)
}

function run_marshal(tb: testing::TB) {
    for tt in arshal_testdata {
        if tt.skip_v1 and strings::has_prefix(bench_version, "v1") {
            run_test_or_bench(tb, tt.name, 0, function(tb: testing::TB) {
                tb.skip("not supported in v1")
            })
            return
        }
        let mutable raw: [byte] = nil
        let mutable run = function(tb: testing::TB) {
            let mutable err: Error = nil
            (raw, err) = json_funcs.marshal(tt.val)
            if err != nil {
                tb.fatalf("Marshal error: %v", err)
            }
        }
        {
            let (_, ok) = try_as<&testing::T>(tb)
            if ok {
                let run0 = run
                run = function(tb: testing::TB) {
                    run0(tb)
                    if not bytes::equal(raw, tt.raw) {
                        let byte_histogram = function(b: [byte]) -> [integer; 256] {
                            let mutable h: [integer; 256] = ([integer; 256])::zero()
                            for c in b {
                                h[c] += 1
                            }
                            return h
                        }
                        if not (strings::has_prefix(tt.name, "Map/") and byte_histogram(raw) == byte_histogram(tt.raw)) {
                            tb.fatalf("Marshal output mismatch:\ngot  %s\nwant %s", raw, tt.raw)
                        }
                    }
                }
            }
        }
        run_test_or_bench(tb, tt.name, len64(tt.raw), run)
    }
}

export function test_benchmark_testdata(t: &testing::T) {
    run_all_testdata(t)
}

export function benchmark_testdata(b: &testing::B) {
    run_all_testdata(b)
}

function run_all_testdata(tb: testing::TB) {
    for td in jsontest::data {
        for arshal_name in (([string]) { "Marshal", "Unmarshal" }) {
            for type_name in (([string]) { "Concrete", "Interface" }) {
                let mutable new_value = function() -> any {
                    return &any::zero()
                }
                if type_name == "Concrete" {
                    if td.new == nil {
                        continue
                    }
                    new_value = td.new
                }
                let value = must_unmarshal_value(tb, td.data(), new_value)
                let name = path::join(td.name, arshal_name, type_name)
                run_test_or_bench(tb, name, td.data().length() as int64, function(tb: testing::TB) {
                    run_arshal(tb, arshal_name, new_value, td.data(), value)
                })
            }
        }
        let tokens = must_decode_tokens(tb, td.data())
        let buffer = ([byte])::with_capacity(2 * td.data().length())
        for code_name in (([string]) { "Encode", "Decode" }) {
            for type_name in (([string]) { "Token", "Value" }) {
                for mode_name in (([string]) { "Streaming", "Buffered" }) {
                    let name = path::join(td.name, code_name, type_name, mode_name)
                    run_test_or_bench(tb, name, td.data().length() as int64, function(tb: testing::TB) {
                        run_code(tb, code_name, type_name, mode_name, buffer, td.data(), tokens)
                    })
                }
            }
        }
    }
}

function must_unmarshal_value(t: testing::TB, data: [byte], new_value: () -> any) -> any {
    let mutable value: any = nil
    value = new_value()
    {
        let err = jsonv2::unmarshal(data, value)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    return value
}

function run_arshal(t: testing::TB, arshal_name: string, new_value: () -> any, data: [byte], value: any) {
    when arshal_name is {
        "Marshal" => {
            {
                let (_, err) = json_funcs.marshal(value)
                if err != nil {
                    t.fatalf("Marshal error: %v", err)
                }
            }
        }
        "Unmarshal" => {
            {
                let err = json_funcs.unmarshal(data, new_value())
                if err != nil {
                    t.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    }
}

function must_decode_tokens(t: testing::TB, data: [byte]) -> [jsontext::Token] {
    let mutable tokens: [jsontext::Token] = nil
    let mutable dec = jsontext::new_decoder(bytes::new_reader(data))
    loop {
        let (tok, err) = dec.read_token()
        if err != nil {
            if err == io::eof {
                break
            }
            t.fatalf("Decoder.ReadToken error: %v", err)
        }
        when tok.kind() is {
            '"' => {
                tokens = tokens.appending(jsontext::string_val(tok.string()))
            }
            '0' => {
                let (f, _) = tok.float()
                tokens = tokens.appending(jsontext::float_val(f))
            }
            _ => {
                tokens = tokens.appending(tok.clone())
            }
        }
    }
    return tokens
}

function run_code(t: testing::TB, code_name: string, type_name: string, mode_name: string, buffer: [byte], data: [byte], tokens: [jsontext::Token]) {
    when code_name is {
        "Encode" => {
            run_encode(t, type_name, mode_name, buffer, data, tokens)
        }
        "Decode" => {
            run_decode(t, type_name, mode_name, buffer, data, tokens)
        }
    }
}

function run_encode(t: testing::TB, type_name: string, mode_name: string, buffer: [byte], data: [byte], tokens: [jsontext::Token]) {
    if strings::has_prefix(bench_version, "v1") {
        when {
            mode_name == "Buffered" => {
                t.skip("no support for direct buffered output in v1; see https://go.dev/issue/7872")
            }
            type_name == "Token" => {
                t.skip("no support for encoding tokens in v1; see https://go.dev/issue/40127")
            }
        }
    }
    let mutable w: io::Writer = nil
    when mode_name is {
        "Streaming" => {
            w = BytesBuffer { Buffer: bytes::new_buffer(buffer[..<0]) }
        }
        "Buffered" => {
            w = bytes::new_buffer(buffer[..<0])
        }
    }
    when type_name is {
        "Token" => {
            {
                let err = json_funcs.encode_tokens(w, tokens)
                if err != nil {
                    t.fatalf("Encoder.WriteToken error: %v", err)
                }
            }
        }
        "Value" => {
            {
                let err = json_funcs.encode_value(w, data)
                if err != nil {
                    t.fatalf("Encoder.WriteValue error: %v", err)
                }
            }
        }
    }
}

function run_decode(t: testing::TB, type_name: string, mode_name: string, buffer: [byte], data: [byte], tokens: [jsontext::Token]) {
    if strings::has_prefix(bench_version, "v1") and mode_name == "Buffered" {
        t.skip("no support for direct buffered input in v1; see https://go.dev/issue/11046")
    }
    let mutable r: io::Reader = nil
    when mode_name is {
        "Streaming" => {
            r = BytesBuffer { Buffer: bytes::new_buffer(data) }
        }
        "Buffered" => {
            r = bytes::new_buffer(data)
        }
    }
    when type_name is {
        "Token" => {
            {
                let err = json_funcs.decode_tokens(r)
                if err != nil {
                    t.fatalf("Decoder.ReadToken error: %v", err)
                }
            }
        }
        "Value" => {
            {
                let err = json_funcs.decode_value(r)
                if err != nil {
                    t.fatalf("Decoder.ReadValue error: %v", err)
                }
            }
        }
    }
}

let ws = strings::repeat(" ", 4 << 10)

let slow_streaming_decode_testdata: [struct { name: string, data: [byte] }] = [
    struct { name: string, data: [byte] } { name: "LargeString", data: ("\"" + strings::repeat(" ", 4 << 10) + "\"") as [byte] },
    struct { name: string, data: [byte] } { name: "LargeNumber", data: ("0." + strings::repeat("0", 4 << 10)) as [byte] },
    struct { name: string, data: [byte] } { name: "LargeWhitespace/Null", data: (ws + "null" + ws) as [byte] },
    struct { name: string, data: [byte] } { name: "LargeWhitespace/Object", data: (ws + "{" + ws + "\"name1\"" + ws + ":" + ws + "\"value\"" + ws + "," + ws + "\"name2\"" + ws + ":" + ws + "\"value\"" + ws + "}" + ws) as [byte] },
    struct { name: string, data: [byte] } { name: "LargeWhitespace/Array", data: (ws + "[" + ws + "\"value\"" + ws + "," + ws + "\"value\"" + ws + "]" + ws) as [byte] }
]

export function test_benchmark_slow_streaming_decode(t: &testing::T) {
    run_all_slow_streaming_decode(t)
}

export function benchmark_slow_streaming_decode(b: &testing::B) {
    run_all_slow_streaming_decode(b)
}

function run_all_slow_streaming_decode(tb: testing::TB) {
    for td in slow_streaming_decode_testdata {
        for type_name in (([string]) { "Token", "Value" }) {
            let name = path::join(td.name, type_name)
            run_test_or_bench(tb, name, len64(td.data), function(tb: testing::TB) {
                run_slow_streaming_decode(tb, type_name, td.data)
            })
        }
    }
}

// run_slow_streaming_decode tests a streaming Decoder operating on
// a slow io.Reader that only returns 1 byte at a time,
// which tends to exercise pathological behavior.
function run_slow_streaming_decode(t: testing::TB, type_name: string, data: [byte]) {
    let r = iotest::one_byte_reader(bytes::new_reader(data))
    when type_name is {
        "Token" => {
            {
                let err = json_funcs.decode_tokens(r)
                if err != nil {
                    t.fatalf("Decoder.ReadToken error: %v", err)
                }
            }
        }
        "Value" => {
            {
                let err = json_funcs.decode_value(r)
                if err != nil {
                    t.fatalf("Decoder.ReadValue error: %v", err)
                }
            }
        }
    }
}

export function test_benchmark_text_value(t: &testing::T) {
    run_value(t)
}

export function benchmark_text_value(b: &testing::B) {
    run_value(b)
}

function run_value(tb: testing::TB) {
    if testing::short() {
        tb.skip()
    }
    let mutable data: [byte] = nil
    for ts in jsontest::data {
        if ts.name == "CitmCatalog" {
            data = ts.data()
        }
    }
    run_test_or_bench(tb, "IsValid", len64(data), function(tb: testing::TB) {
        (data as jsontext::Value).is_valid()
    })
    let methods: [struct { name: string, format: (&jsontext::Value, [jsontext::Options]...) -> Error }] = [struct { name: string, format: (&jsontext::Value, [jsontext::Options]...) -> Error } { name: "Compact", format: (&jsontext::Value)::compact }, struct { name: string, format: (&jsontext::Value, [jsontext::Options]...) -> Error } { name: "Indent", format: (&jsontext::Value)::indent }, struct { name: string, format: (&jsontext::Value, [jsontext::Options]...) -> Error } { name: "Canonicalize", format: (&jsontext::Value)::canonicalize }]
    let mutable v: jsontext::Value = nil
    for method in methods {
        run_test_or_bench(tb, method.name, len64(data), function(tb: testing::TB) {
            v = v[..<0].extend(data)
            {
                let err = method.format(&v)
                if err != nil {
                    tb.errorf("jsontext.Value.%v error: %v", method.name, err)
                }
            }
        })
        v = v[..<0].extend(data)
        method.format(&v)
        run_test_or_bench(tb, method.name + "/Noop", len64(data), function(tb: testing::TB) {
            {
                let err = method.format(&v)
                if err != nil {
                    tb.errorf("jsontext.Value.%v error: %v", method.name, err)
                }
            }
        })
    }
}

function run_test_or_bench(tb: testing::TB, name: string, num_bytes: int64, run: (testing::TB) -> unit) {
    when tb is {
        &testing::T as tb => {
            tb.run(name, function(t: &testing::T) {
                run(t)
            })
        }
        &testing::B as tb => {
            tb.run(name, function(mutable b: &testing::B) {
                b.reset_timer()
                b.report_allocs()
                b.set_bytes(num_bytes)
                for _ in 0..<b.n {
                    run(b)
                }
            })
        }
    }
}
