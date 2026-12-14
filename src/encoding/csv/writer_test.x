// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/csv/writer_test.go
module csv

import bytes
import errors
import strings
import testing

let write_tests: [struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: character }] = [
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc"]], output: "abc\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc"]], output: "abc\r\n", use_crlf: true },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["\"abc\""]], output: "\"\"\"abc\"\"\"" + "\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["a\"b"]], output: "\"a\"\"b\"" + "\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["\"a\"b\""]], output: "\"\"\"a\"\"b\"\"\"" + "\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [[" abc"]], output: "\" abc\"" + "\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc,def"]], output: "\"abc,def\"" + "\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc", "def"]], output: "abc,def\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc"], ["def"]], output: "abc\ndef\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc\ndef"]], output: "\"abc\ndef\"\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc\ndef"]], output: "\"abc\r\ndef\"\r\n", use_crlf: true },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc\rdef"]], output: "\"abcdef\"\r\n", use_crlf: true },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["abc\rdef"]], output: "\"abc\rdef\"\n", use_crlf: false },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [[""]], output: "\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["", ""]], output: ",\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["", "", ""]], output: ",,\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["", "", "a"]], output: ",,a\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["", "a", ""]], output: ",a,\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["", "a", "a"]], output: ",a,a\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["a", "", ""]], output: "a,,\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["a", "", "a"]], output: "a,,a\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["a", "a", ""]], output: "a,a,\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["a", "a", "a"]], output: "a,a,a\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["\\."]], output: "\"\\.\"\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["x09\x41\xb4\x1c", "aktau"]], output: "x09\x41\xb4\x1c,aktau\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [[",x09\x41\xb4\x1c", "aktau"]], output: "\",x09\x41\xb4\x1c\",aktau\n" },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["a", "a", ""]], output: "a|a|\n", comma: '|' },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [[",", ",", ""]], output: ",|,|\n", comma: '|' },
    struct { export input: [[string]], export output: string, export error: Error, export use_crlf: boolean, export comma: int32 } { input: [["foo"]], comma: '"', error: err_invalid_delim }
]

export function test_write(mutable t: &testing::T) {
    for (n, tt) in write_tests {
        let mutable b = &strings::Builder {}
        let mutable f = new_writer(b)
        f.use_crlf = tt.use_crlf
        if tt.comma != 0 {
            f.comma = tt.comma
        }
        let err = f.write_all(tt.input)
        if err != tt.error {
            t.common.errorf("Unexpected error:\ngot  %v\nwant %v", err, tt.error)
        }
        let out = b.string()
        if out != tt.output {
            t.common.errorf("#%d: out=%q want %q", n, out, tt.output)
        }
    }
}

struct ErrorWriter {}

export function (e: ErrorWriter).write(b: [byte]) -> (integer, Error) {
    return (0, errors::new("Test"))
}

export function test_error(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable f = new_writer(b)
    f.write(["abc"])
    f.flush()
    let mutable err = f.error()
    if err != nil {
        t.common.errorf("Unexpected error: %s\n", err)
    }
    f = new_writer(ErrorWriter {})
    f.write(["abc"])
    f.flush()
    err = f.error()
    if err == nil {
        t.common.error("Error should not be nil")
    }
}

let benchmark_write_data: [[string]] = [["abc", "def", "12356", "1234567890987654311234432141542132"], ["abc", "def", "12356", "1234567890987654311234432141542132"], ["abc", "def", "12356", "1234567890987654311234432141542132"]]

export function benchmark_write(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable w = new_writer(&bytes::Buffer {})
            let err = w.write_all(benchmark_write_data)
            if err != nil {
                b.common.fatal(err)
            }
            w.flush()
            i += 1
        }
    }
}
