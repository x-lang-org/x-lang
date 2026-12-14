// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strconv/strconv_test.go
module strconv_test

import runtime
import strconv as .
import strings
import testing

let mutable global_buf: [byte; 64] = ([byte; 64])::zero()

let next_to_one = "1.00000000000000011102230246251565404236316680908203125" + strings::repeat("0", 10000) + "1"

let malloc_test: [struct { count: integer, desc: string, fn: () -> unit }] = [struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "AppendInt(localBuf[:0], 123, 10)", fn: function() {
    let local_buf: [byte; 64] = ([byte; 64])::zero()
    append_int(local_buf[..<0], 123, 10)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "AppendInt(globalBuf[:0], 123, 10)", fn: function() {
    append_int(global_buf[..<0], 123, 10)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "AppendFloat(localBuf[:0], 1.23, 'g', 5, 64)", fn: function() {
    let local_buf: [byte; 64] = ([byte; 64])::zero()
    append_float(local_buf[..<0], 1.23, 'g', 5, 64)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "AppendFloat(globalBuf[:0], 1.23, 'g', 5, 64)", fn: function() {
    append_float(global_buf[..<0], 1.23, 'g', 5, 64)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 10, desc: "AppendQuoteToASCII(nil, oneMB)", fn: function() {
    append_quote_to_ascii(nil, one_mb as string)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "ParseFloat(\"123.45\", 64)", fn: function() {
    parse_float("123.45", 64)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "ParseFloat(\"123.456789123456789\", 64)", fn: function() {
    parse_float("123.456789123456789", 64)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "ParseFloat(\"1.000000000000000111022302462515654042363166809082031251\", 64)", fn: function() {
    parse_float("1.000000000000000111022302462515654042363166809082031251", 64)
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "ParseFloat(\"1.0000000000000001110223024625156540423631668090820312500...001\", 64)", fn: function() {
    parse_float(next_to_one, 64)
} }]

let mutable one_mb: [byte] = nil

export function test_count_mallocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.skip("skipping; GOMAXPROCS>1")
    }
    one_mb = ([byte])::with_length(1e6)
    for i in 0..<one_mb.length() {
        one_mb[i] = i as byte
    }
    for mt in malloc_test {
        let allocs = testing::allocs_per_run(100, mt.fn)
        {
            let max = mt.count as float
            if allocs > max {
                t.common.errorf("%s: %v allocs, want <=%v", mt.desc, allocs, max)
            }
        }
    }
}

// sink makes sure the compiler cannot optimize away the benchmarks.
export let mutable sink = struct { export bool: boolean, export int: integer, export int64: int64, export uint64: uint64, export float64: float, export complex128: complex64, export error: Error, export bytes: [byte] } {}

export function test_allocations_from_bytes(mutable t: &testing::T) {
    const RUNS_PER_TEST = 100
    let bytes = struct { export bool: [byte], export number: [byte], export string: [byte], export buffer: [byte] } {
        bool: "false" as [byte],
        number: "123456789" as [byte],
        string: "hello, world!" as [byte],
        buffer: ([byte])::with_length(1024),
    }
    let check_no_allocs = function(f: () -> unit) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            t.common.helper()
            {
                let allocs = testing::allocs_per_run(RUNS_PER_TEST, f)
                if allocs != 0 {
                    t.common.errorf("got %v allocs, want 0 allocs", allocs)
                }
            }
        }
    }
    t.run("Atoi", check_no_allocs(function() {
        (sink.int, sink.error) = atoi(bytes.number as string)
    }))
    t.run("ParseBool", check_no_allocs(function() {
        (sink.bool, sink.error) = parse_bool(bytes.bool as string)
    }))
    t.run("ParseInt", check_no_allocs(function() {
        (sink.int64, sink.error) = parse_int(bytes.number as string, 10, 64)
    }))
    t.run("ParseUint", check_no_allocs(function() {
        (sink.uint64, sink.error) = parse_uint(bytes.number as string, 10, 64)
    }))
    t.run("ParseFloat", check_no_allocs(function() {
        (sink.float64, sink.error) = parse_float(bytes.number as string, 64)
    }))
    t.run("ParseComplex", check_no_allocs(function() {
        (sink.complex128, sink.error) = parse_complex(bytes.number as string, 128)
    }))
    t.run("CanBackquote", check_no_allocs(function() {
        sink.bool = can_backquote(bytes.string as string)
    }))
    t.run("AppendQuote", check_no_allocs(function() {
        sink.bytes = append_quote(bytes.buffer[..<0], bytes.string as string)
    }))
    t.run("AppendQuoteToASCII", check_no_allocs(function() {
        sink.bytes = append_quote_to_ascii(bytes.buffer[..<0], bytes.string as string)
    }))
    t.run("AppendQuoteToGraphic", check_no_allocs(function() {
        sink.bytes = append_quote_to_graphic(bytes.buffer[..<0], bytes.string as string)
    }))
}

export function test_error_prefixes(mutable t: &testing::T) {
    let (_, err_int) = atoi("INVALID")
    let (_, err_bool) = parse_bool("INVALID")
    let (_, err_float) = parse_float("INVALID", 64)
    let (_, err_int64) = parse_int("INVALID", 10, 64)
    let (_, err_uint64) = parse_uint("INVALID", 10, 64)
    let vectors: [struct { err: Error, want: string }] = [
        struct { err: Error, want: string } { err: err_int, want: "Atoi" },
        struct { err: Error, want: string } { err: err_bool, want: "ParseBool" },
        struct { err: Error, want: string } { err: err_float, want: "ParseFloat" },
        struct { err: Error, want: string } { err: err_int64, want: "ParseInt" },
        struct { err: Error, want: string } { err: err_uint64, want: "ParseUint" }
    ]
    for v in vectors {
        let (nerr, ok) = try_as<&NumError>(v.err)
        if not ok {
            t.common.errorf("test %s, error was not a *NumError", v.want)
            continue
        }
        {
            let got = nerr.func
            if got != v.want {
                t.common.errorf("mismatching Func: got %s, want %s", got, v.want)
            }
        }
    }
}
