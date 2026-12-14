// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/timing_test.go
module gob

import bytes
import io
import os
import reflect
import runtime
import testing

export struct Bench {
    export a: integer,
    export b: float,
    export c: string,
    export d: [byte],
}

function benchmark_end_to_end(mutable b: &testing::B, ctor: () -> any, pipe: () -> (io::Reader, io::Writer, Error)) {
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let (r, w, err) = pipe()
        if err != nil {
            b.common.fatal("can't get pipe:", err)
        }
        let v = ctor()
        let mutable enc = new_encoder(w)
        let mutable dec = new_decoder(r)
        while pb.next() {
            {
                let err = enc.encode(v)
                if err != nil {
                    b.common.fatal("encode error:", err)
                }
            }
            {
                let err = dec.decode(v)
                if err != nil {
                    b.common.fatal("decode error:", err)
                }
            }
        }
    })
}

export function benchmark_end_to_end_pipe(b: &testing::B) {
    benchmark_end_to_end(b, function() -> any {
        return &Bench { a: 7, b: 3.2, c: "now is the time", d: bytes::repeat("for all good men" as [byte], 100) }
    }, function() -> (io::Reader, io::Writer, Error) {
        let mutable r: io::Reader = nil
        let mutable w: io::Writer = nil
        let mutable err: Error = nil
        (r, w, err) = os::pipe()
        return (r, w, err)
    })
}

export function benchmark_end_to_end_byte_buffer(b: &testing::B) {
    benchmark_end_to_end(b, function() -> any {
        return &Bench { a: 7, b: 3.2, c: "now is the time", d: bytes::repeat("for all good men" as [byte], 100) }
    }, function() -> (io::Reader, io::Writer, Error) {
        let mutable buf = bytes::Buffer {}
        return (&buf, &buf, nil)
    })
}

export function benchmark_end_to_end_slice_byte_buffer(b: &testing::B) {
    benchmark_end_to_end(b, function() -> any {
        let v = &Bench { a: 7, b: 3.2, c: "now is the time", d: nil }
        register(v)
        let mutable arr = ([any])::with_length(100)
        for i in 0..<arr.length() {
            arr[i] = v
        }
        return &arr
    }, function() -> (io::Reader, io::Writer, Error) {
        let mutable buf = bytes::Buffer {}
        return (&buf, &buf, nil)
    })
}

export function test_count_encode_mallocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.skip("skipping; GOMAXPROCS>1")
    }
    const N = 1000
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    let bench = &Bench { a: 7, b: 3.2, c: "now is the time", d: "for all good men" as [byte] }
    let allocs = testing::allocs_per_run(N, function() {
        let err = enc.encode(bench)
        if err != nil {
            t.common.fatal("encode:", err)
        }
    })
    if allocs != 0 {
        t.common.fatalf("mallocs per encode of type Bench: %v; wanted 0\n", allocs)
    }
}

export function test_count_decode_mallocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.skip("skipping; GOMAXPROCS>1")
    }
    const N = 1000
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    let mutable bench = &Bench { a: 7, b: 3.2, c: "now is the time", d: "for all good men" as [byte] }
    testing::allocs_per_run(N, function() {
        let err = enc.encode(bench)
        if err != nil {
            t.common.fatal("encode:", err)
        }
    })
    let mutable dec = new_decoder(&buf)
    let allocs = testing::allocs_per_run(N, function() {
        *bench = Bench {}
        let err = dec.decode(&bench)
        if err != nil {
            t.common.fatal("decode:", err)
        }
    })
    if allocs != 3 {
        t.common.fatalf("mallocs per decode of type Bench: %v; wanted 3\n", allocs)
    }
}

function benchmark_encode_slice(mutable b: &testing::B, a: any) {
    b.reset_timer()
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable buf = bytes::Buffer {}
        let mutable enc = new_encoder(&buf)
        while pb.next() {
            buf.reset()
            let err = enc.encode(a)
            if err != nil {
                b.common.fatal(err)
            }
        }
    })
}

export function benchmark_encode_complex128_slice(b: &testing::B) {
    let mutable a = ([complex64])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = 1.2 + 3.4i
    }
    benchmark_encode_slice(b, a)
}

export function benchmark_encode_float64_slice(b: &testing::B) {
    let mutable a = ([float])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = 1.23e4
    }
    benchmark_encode_slice(b, a)
}

export function benchmark_encode_int32_slice(b: &testing::B) {
    let mutable a = ([int32])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = (i * 100) as int32
    }
    benchmark_encode_slice(b, a)
}

export function benchmark_encode_string_slice(b: &testing::B) {
    let mutable a = ([string])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = "now is the time"
    }
    benchmark_encode_slice(b, a)
}

export function benchmark_encode_interface_slice(b: &testing::B) {
    let mutable a = ([any])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = "now is the time"
    }
    benchmark_encode_slice(b, a)
}

// BenchmarkBuf is a read buffer we can reset
struct BenchmarkBuf {
    offset: integer,
    data: [byte],
}

export function (mutable b: &BenchmarkBuf).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    n = p.copy_from(b.data[b.offset..])
    if n == 0 {
        return (0, io::eof)
    }
    b.offset += n
    return (n, err)
}

export function (mutable b: &BenchmarkBuf).read_byte() -> (byte, Error) {
    let mutable c: byte = 0
    let err: Error = nil
    if b.offset >= b.data.length() {
        return (0, io::eof)
    }
    c = b.data[b.offset]
    b.offset += 1
    return (c, err)
}

function (mutable b: &BenchmarkBuf).reset() {
    b.offset = 0
}

function benchmark_decode_slice(mutable b: &testing::B, a: any) {
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    let err = enc.encode(a)
    if err != nil {
        b.common.fatal(err)
    }
    let ra = reflect::value_of(a)
    let rt = ra.type()
    b.reset_timer()
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let rp = reflect::new(rt)
        rp.elem().set(reflect::make_slice(rt, ra.len(), ra.cap()))
        let p = rp.interface()
        let mutable bbuf = BenchmarkBuf { data: buf.bytes() }
        while pb.next() {
            bbuf.reset()
            let mutable dec = new_decoder(&bbuf)
            let err = dec.decode(p)
            if err != nil {
                b.common.fatal(err)
            }
        }
    })
}

export function benchmark_decode_complex128_slice(b: &testing::B) {
    let mutable a = ([complex64])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = 1.2 + 3.4i
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_float64_slice(b: &testing::B) {
    let mutable a = ([float])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = 1.23e4
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_int32_slice(b: &testing::B) {
    let mutable a = ([int32])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = 1234
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_string_slice(b: &testing::B) {
    let mutable a = ([string])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = "now is the time"
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_strings_slice(b: &testing::B) {
    let mutable a = ([[string]])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = ["now is the time"]
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_bytes_slice(b: &testing::B) {
    let mutable a = ([[byte]])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = "now is the time" as [byte]
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_interface_slice(b: &testing::B) {
    let mutable a = ([any])::with_length(1000)
    for i in 0..<a.length() {
        a[i] = "now is the time"
    }
    benchmark_decode_slice(b, a)
}

export function benchmark_decode_map(mutable b: &testing::B) {
    let count = 1000
    let mutable m = ({integer: integer})::with_capacity(count)
    {
        let mutable i = 0
        while i < count {
            m[i] = i
            i += 1
        }
    }
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    let err = enc.encode(m)
    if err != nil {
        b.common.fatal(err)
    }
    let mutable bbuf = BenchmarkBuf { data: buf.bytes() }
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let mutable rm: {integer: integer} = nil
            bbuf.reset()
            let mutable dec = new_decoder(&bbuf)
            let err = dec.decode(&rm)
            if err != nil {
                b.common.fatal(i, err)
            }
            i += 1
        }
    }
}
