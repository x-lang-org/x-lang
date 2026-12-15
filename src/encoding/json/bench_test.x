// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Large data benchmark.
// The JSON data is a summary of agl's changes in the
// go, webkit, and chromium open source projects.
// We benchmark converting between the JSON form
// and in-memory data structures.
//x:build !goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/bench_test.x
module json

import bytes
import crypto.sha256
import fmt
import internal.testenv
import internal.zstd
import io
import os
import reflect
import regexp
import runtime
import strings
import sync
import testing

struct CodeResponse {
    export tree: &CodeNode `json:"tree"`,
    export username: string `json:"username"`,
}

struct CodeNode {
    export name: string `json:"name"`,
    export kids: [&CodeNode] `json:"kids"`,
    export cl_weight: float `json:"cl_weight"`,
    export touches: integer `json:"touches"`,
    export min_t: int64 `json:"min_t"`,
    export max_t: int64 `json:"max_t"`,
    export mean_t: int64 `json:"mean_t"`,
}

let mutable code_json: [byte]

let mutable code_struct: CodeResponse

function code_init() {
    let (mutable f, mutable err) = os::open("internal/jsontest/testdata/golang_source.json.zst")
    if err != nil {
        panic(err)
    }
    defer f.close()
    let gz = zstd::new_reader(f)
    let (mutable data, _re_0_1) = io::read_all(gz)
    err = _re_0_1
    if err != nil {
        panic(err)
    }
    code_json = data
    {
        let err = unmarshal(code_json, &code_struct)
        if err != nil {
            panic("unmarshal code.json: " + err.error())
        }
    }
    {
        (data, err) = marshal(&code_struct)
        if err != nil {
            panic("marshal code.json: " + err.error())
        }
    }
    if not bytes::equal(data, code_json) {
        println("different lengths", data.length(), code_json.length())
        {
            let mutable i = 0
            while i < data.length() and i < code_json.length() {
                if data[i] != code_json[i] {
                    println("re-marshal: changed at byte", i)
                    println("orig: ", code_json[i - 10..<i + 10] as string)
                    println("new: ", data[i - 10..<i + 10] as string)
                    break
                }
                i += 1
            }
        }
        panic("re-marshal code.json: different result")
    }
}

export function benchmark_code_encoder(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let enc = new_encoder(io::discard)
        while pb.next() {
            {
                let err = enc.encode(&code_struct)
                if err != nil {
                    b.fatalf("Encode error: %v", err)
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

export function benchmark_code_encoder_error(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    // Trigger an error in Marshal with cyclic data.
    struct Dummy {
        export name: string `json:"Name"`,
        export next: &Dummy `json:"Next"`,
    }
    let mutable dummy = Dummy { name: "Dummy" }
    dummy.next = &dummy
    b.run_parallel(function(mutable pb: &testing::PB) {
        let enc = new_encoder(io::discard)
        while pb.next() {
            {
                let err = enc.encode(&code_struct)
                if err != nil {
                    b.fatalf("Encode error: %v", err)
                }
            }
            {
                let (_, err) = marshal(dummy)
                if err == nil {
                    b.fatal("Marshal error: got nil, want non-nil")
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

export function benchmark_code_marshal(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let (_, err) = marshal(&code_struct)
                if err != nil {
                    b.fatalf("Marshal error: %v", err)
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

export function benchmark_code_marshal_error(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    // Trigger an error in Marshal with cyclic data.
    struct Dummy {
        export name: string `json:"Name"`,
        export next: &Dummy `json:"Next"`,
    }
    let mutable dummy = Dummy { name: "Dummy" }
    dummy.next = &dummy
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let (_, err) = marshal(&code_struct)
                if err != nil {
                    b.fatalf("Marshal error: %v", err)
                }
            }
            {
                let (_, err) = marshal(dummy)
                if err == nil {
                    b.fatal("Marshal error: got nil, want non-nil")
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

function bench_marshal_bytes(n: integer) -> (&testing::B) -> unit {
    let sample = "hello world" as [byte]
    let v = &struct { export bytes: [byte] `json:"Bytes"` } { bytes: bytes::repeat(sample, n / sample.length() + 1)[..<n] }
    return function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (_, err) = marshal(v)
                    if err != nil {
                        b.fatalf("Marshal error: %v", err)
                    }
                }
                i += 1
            }
        }
    }
}

function bench_marshal_bytes_error(n: integer) -> (&testing::B) -> unit {
    let sample = "hello world" as [byte]
    let v = &struct { export bytes: [byte] `json:"Bytes"` } { bytes: bytes::repeat(sample, n / sample.length() + 1)[..<n] }
    // Trigger an error in Marshal with cyclic data.
    struct Dummy {
        export name: string `json:"Name"`,
        export next: &Dummy `json:"Next"`,
    }
    let mutable dummy = Dummy { name: "Dummy" }
    dummy.next = &dummy
    return function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (_, err) = marshal(v)
                    if err != nil {
                        b.fatalf("Marshal error: %v", err)
                    }
                }
                {
                    let (_, err) = marshal(dummy)
                    if err == nil {
                        b.fatal("Marshal error: got nil, want non-nil")
                    }
                }
                i += 1
            }
        }
    }
}

export function benchmark_marshal_bytes(mutable b: &testing::B) {
    b.report_allocs()
    b.run("32", bench_marshal_bytes(32))
    b.run("256", bench_marshal_bytes(256))
    b.run("4096", bench_marshal_bytes(4096))
}

export function benchmark_marshal_bytes_error(mutable b: &testing::B) {
    b.report_allocs()
    b.run("32", bench_marshal_bytes_error(32))
    b.run("256", bench_marshal_bytes_error(256))
    b.run("4096", bench_marshal_bytes_error(4096))
}

export function benchmark_marshal_map(mutable b: &testing::B) {
    b.report_allocs()
    let m: {string: integer} = { "key3": 3, "key2": 2, "key1": 1 }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let (_, err) = marshal(m)
                if err != nil {
                    b.fatal("Marshal:", err)
                }
            }
        }
    })
}

export function benchmark_code_decoder(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable buf = bytes::Buffer {}
        let dec = new_decoder(&buf)
        let mutable r = CodeResponse {}
        while pb.next() {
            buf.write(code_json)
            buf.write_byte('\n')
            buf.write_byte('\n')
            buf.write_byte('\n')
            {
                let err = dec.decode(&r)
                if err != nil {
                    b.fatalf("Decode error: %v", err)
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

export function benchmark_unicode_decoder(mutable b: &testing::B) {
    b.report_allocs()
    let j = "\"\\uD83D\\uDE01\"" as [byte]
    b.set_bytes(j.length() as int64)
    let mutable r = bytes::new_reader(j)
    let dec = new_decoder(r)
    let mutable out: string = ""
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            {
                let err = dec.decode(&out)
                if err != nil {
                    b.fatalf("Decode error: %v", err)
                }
            }
            r.seek(0, 0)
            i += 1
        }
    }
}

export function benchmark_decoder_stream(mutable b: &testing::B) {
    b.report_allocs()
    b.stop_timer()
    let mutable buf = bytes::Buffer {}
    let dec = new_decoder(&buf)
    buf.write_string("\"" + strings::repeat("x", 1000000) + "\"" + "\n\n\n")
    let mutable x: any = nil
    {
        let err = dec.decode(&x)
        if err != nil {
            b.fatalf("Decode error: %v", err)
        }
    }
    let ones = strings::repeat(" 1\n", 300000) + "\n\n\n"
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if i % 300000 == 0 {
                buf.write_string(ones)
            }
            x = nil
            {
                let err = dec.decode(&x)
                when {
                    err != nil => {
                        b.fatalf("Decode error: %v", err)
                    }
                    x != 1.0 => {
                        b.fatalf("Decode: got %v want 1.0", i)
                    }
                }
            }
            i += 1
        }
    }
}

export function benchmark_code_unmarshal(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let mutable r = CodeResponse {}
            {
                let err = unmarshal(code_json, &r)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

export function benchmark_code_unmarshal_reuse(mutable b: &testing::B) {
    b.report_allocs()
    if code_json == nil {
        b.stop_timer()
        code_init()
        b.start_timer()
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable r = CodeResponse {}
        while pb.next() {
            {
                let err = unmarshal(code_json, &r)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
    b.set_bytes(code_json.length() as int64)
}

export function benchmark_unmarshal_string(mutable b: &testing::B) {
    b.report_allocs()
    let data = "\"hello, world\"" as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable s: string = ""
        while pb.next() {
            {
                let err = unmarshal(data, &s)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_unmarshal_float64(mutable b: &testing::B) {
    b.report_allocs()
    let data = "3.14" as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable f: float = 0.0
        while pb.next() {
            {
                let err = unmarshal(data, &f)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_unmarshal_int64(mutable b: &testing::B) {
    b.report_allocs()
    let data = "3" as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable x: int64 = 0
        while pb.next() {
            {
                let err = unmarshal(data, &x)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_unmarshal_map(mutable b: &testing::B) {
    b.report_allocs()
    let data = "{\"key1\":\"value1\",\"key2\":\"value2\",\"key3\":\"value3\"}" as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable x = ({string: string})::with_capacity(3)
        while pb.next() {
            {
                let err = unmarshal(data, &x)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_issue10335(mutable b: &testing::B) {
    b.report_allocs()
    let j = "{\"a\":{ }}" as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable s = struct {}
        while pb.next() {
            {
                let err = unmarshal(j, &s)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_issue34127(mutable b: &testing::B) {
    b.report_allocs()
    let mutable j = struct { export bar: string `json:"bar,string"` } { bar: "foobar" }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let (_, err) = marshal(&j)
                if err != nil {
                    b.fatalf("Marshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_unmapped(mutable b: &testing::B) {
    b.report_allocs()
    let j = "{\"s\": \"hello\", \"y\": 2, \"o\": {\"x\": 0}, \"a\": [1, 99, {\"x\": 1}]}" as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable s = struct {}
        while pb.next() {
            {
                let err = unmarshal(j, &s)
                if err != nil {
                    b.fatalf("Unmarshal error: %v", err)
                }
            }
        }
    })
}

export function benchmark_type_fields_cache(mutable b: &testing::B) {
    b.report_allocs()
    let mutable max_types: integer = 1e6
    if testenv::builder() != "" {
        max_types = 1e3
    }
    let mutable types = ([reflect::Type])::with_length(max_types)
    let mutable fs: [reflect::StructField] = [reflect::StructField { type: reflect::type_for<string>(), index: [0] }]
    for i in 0..<types.length() {
        fs[0].name = fmt::sprintf("TypeFieldsCache%d", i)
        types[i] = reflect::struct_of(fs)
    }
    let clear_cache = function() {
        field_cache = sync::Map {}
    }
    {
        let mutable nt = 1
        while nt <= max_types {
            let ts = types[..<nt]
            b.run(fmt::sprintf("MissTypes%d", nt), function(b: &testing::B) {
                let nc = runtime::gomaxprocs(0)
                {
                    let mutable i = 0
                    while i < b.n {
                        clear_cache()
                        let mutable wg = sync::WaitGroup {}
                        {
                            let mutable j = 0
                            while j < nc {
                                wg.add(1)
                                concurrently { function(j: integer) {
                                    for t in ts[j * ts.length() / nc..<(j + 1) * ts.length() / nc] {
                                        cached_type_fields(t)
                                    }
                                    wg.done()
                                }(j) }
                                j += 1
                            }
                        }
                        wg.wait()
                        i += 1
                    }
                }
            })
            nt *= 10
        }
    }
    {
        let mutable nt = 1
        while nt <= max_types {
            clear_cache()
            for t in types[..<nt] {
                cached_type_fields(t)
            }
            b.run(fmt::sprintf("HitTypes%d", nt), function(mutable b: &testing::B) {
                b.run_parallel(function(mutable pb: &testing::PB) {
                    while pb.next() {
                        cached_type_fields(types[0])
                    }
                })
            })
            nt *= 10
        }
    }
}

export function benchmark_encode_marshaler(mutable b: &testing::B) {
    b.report_allocs()
    let mutable m = struct { export a: integer `json:"A"`, export b: RawMessage `json:"B"` } {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        let enc = new_encoder(io::discard)
        while pb.next() {
            {
                let err = enc.encode(&m)
                if err != nil {
                    b.fatalf("Encode error: %v", err)
                }
            }
        }
    })
}

export function benchmark_encoder_encode(mutable b: &testing::B) {
    b.report_allocs()
    struct T {
        export x: string `json:"X"`,
        export y: string `json:"Y"`,
    }
    let v = &T { x: "foo", y: "bar" }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let err = new_encoder(io::discard).encode(v)
                if err != nil {
                    b.fatalf("Encode error: %v", err)
                }
            }
        }
    })
}

export function benchmark_number_is_valid(b: &testing::B) {
    let s = "-61657.61667E+61673"
    {
        let mutable i = 0
        while i < b.n {
            is_valid_number(s)
            i += 1
        }
    }
}

export function benchmark_number_is_valid_regexp(b: &testing::B) {
    let mutable json_number_regexp = regexp::must_compile("^-?(?:0|[1-9]\\d*)(?:\\.\\d+)?(?:[eE][+-]?\\d+)?$")
    let s = "-61657.61667E+61673"
    {
        let mutable i = 0
        while i < b.n {
            json_number_regexp.match_string(s)
            i += 1
        }
    }
}

export function benchmark_unmarshal_number(mutable b: &testing::B) {
    b.report_allocs()
    let data = "\"-61657.61667E+61673\"" as [byte]
    let mutable number: Number = any::zero()
    {
        let mutable i = 0
        while i < b.n {
            {
                let err = unmarshal(data, &number)
                if err != nil {
                    b.fatal("Unmarshal:", err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_new_encoder_encode(mutable b: &testing::B) {
    let mutable m = ({string: string})::new()
    for i in 0..<100_000 {
        let k = fmt::sprintf("key%d", i)
        let v = fmt::sprintf("%x", sha256::sum256(k as [byte]))
        m[k] = v
    }
    b.reset_timer()
    b.report_allocs()
    while b.loop() {
        {
            let err = new_encoder(io::discard).encode(m)
            if err != nil {
                b.fatalf("Encode error: %v", err)
            }
        }
    }
}
