// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/fold_test.go
module json

import fmt
import reflect
import testing
import unicode

let equal_fold_testdata: [struct { in1: string, in2: string, want: boolean }] = [
    struct { in1: string, in2: string, want: boolean } { in1: "", in2: "", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "abc", in2: "abc", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "ABcd", in2: "ABcd", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "123abc", in2: "123ABC", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "_1_2_-_3__--a-_-b-c-", in2: "123ABC", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "αβδ", in2: "ΑΒΔ", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "abc", in2: "xyz", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "abc", in2: "XYZ", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "abcdefghijk", in2: "abcdefghijX", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "abcdefghijk", in2: "abcdefghij\u212A", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "abcdefghijK", in2: "abcdefghij\u212A", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "abcdefghijkz", in2: "abcdefghij\u212Ay", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "abcdefghijKz", in2: "abcdefghij\u212Ay", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "1", in2: "2", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "utf-8", in2: "US-ASCII", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "hello, world!", in2: "hello, world!", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "hello, world!", in2: "Hello, World!", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "hello, world!", in2: "HELLO, WORLD!", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "hello, world!", in2: "jello, world!", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "γειά, κόσμε!", in2: "γειά, κόσμε!", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "γειά, κόσμε!", in2: "Γειά, Κόσμε!", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "γειά, κόσμε!", in2: "ΓΕΙΆ, ΚΌΣΜΕ!", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "γειά, κόσμε!", in2: "ΛΕΙΆ, ΚΌΣΜΕ!", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "AESKey", in2: "aesKey", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "γειά, κόσμε!", in2: "Γ\xce_\xb5ιά, Κόσμε!", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "aeskey", in2: "AESKEY", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "AESKEY", in2: "aes_key", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "aes_key", in2: "AES_KEY", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "AES_KEY", in2: "aes-key", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "aes-key", in2: "AES-KEY", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "AES-KEY", in2: "aesKey", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "aesKey", in2: "AesKey", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "AesKey", in2: "AESKey", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "AESKey", in2: "aeskey", want: true },
    struct { in1: string, in2: string, want: boolean } { in1: "DESKey", in2: "aeskey", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "AES Key", in2: "aeskey", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "aes﹏key", in2: "aeskey", want: false },
    struct { in1: string, in2: string, want: boolean } { in1: "aes〰key", in2: "aeskey", want: false }
]

export function test_equal_fold(mutable t: &testing::T) {
    for tt in equal_fold_testdata {
        let got = equal_fold(tt.in1 as [byte], tt.in2 as [byte])
        if got != tt.want {
            t.common.errorf("equalFold(%q, %q) = %v, want %v", tt.in1, tt.in2, got, tt.want)
        }
    }
}

function equal_fold(x: [byte], y: [byte]) -> boolean {
    return fold_name(x) as string == fold_name(y) as string
}

export function test_fold_rune(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip()
    }
    let mutable fold_set: [character] = nil
    {
        let mutable r: int32 = 0
        while r < (unicode::MAX_RUNE + 1) as character {
            fold_set = fold_set[..<0]
            {
                let r0 = r
                while r != r0 or fold_set.length() == 0 {
                    fold_set = fold_set.appending(r)
                    r = unicode::simple_fold(r)
                }
            }
            let mutable within_set: boolean = false
            let rr0 = fold_rune(fold_set[0])
            for r in fold_set {
                within_set = within_set or rr0 == r
                let rr = fold_rune(r)
                if rr0 != rr {
                    t.common.errorf("foldRune(%q) = %q, want %q", r, rr, rr0)
                }
            }
            if not within_set {
                t.common.errorf("foldRune(%q) = %q not in fold set %q", fold_set[0], rr0, fold_set as string)
            }
            r += 1
        }
    }
}

// test_benchmark_unmarshal_unknown unmarshals an unknown field into a struct with
// varying number of fields. Since the unknown field does not directly match
// any known field by name, it must fall back on case-insensitive matching.
export function test_benchmark_unmarshal_unknown(mutable t: &testing::T) {
    let in = "{\"NameUnknown\":null}" as [byte]
    for n in [1, 2, 5, 10, 20, 50, 100] {
        let unmarshal = unmarshal
        let mutable fields: [reflect::StructField] = nil
        for i in 0..<n {
            fields = fields.appending(reflect::StructField { name: fmt::sprintf("Name%d", i), type: t<integer>(), tag: "json:\",case:ignore\"" })
        }
        let out = reflect::new(reflect::struct_of(fields)).interface()
        t.run(fmt::sprintf("N%d", n), function(mutable t: &testing::T) {
            {
                let err = unmarshal(in, out)
                if err != nil {
                    t.common.fatalf("Unmarshal error: %v", err)
                }
            }
        })
    }
}
