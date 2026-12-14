// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/iter_test.go
module strings_test

import strings as .
import testing

export function benchmark_split_seq_empty_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_seq(bench_input_hard, "") {
        }
    }
}

export function benchmark_split_seq_single_byte_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_seq(bench_input_hard, "/") {
        }
    }
}

export function benchmark_split_seq_multi_byte_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_seq(bench_input_hard, "hello") {
        }
    }
}

export function benchmark_split_after_seq_empty_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_after_seq(bench_input_hard, "") {
        }
    }
}

export function benchmark_split_after_seq_single_byte_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_after_seq(bench_input_hard, "/") {
        }
    }
}

export function benchmark_split_after_seq_multi_byte_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_after_seq(bench_input_hard, "hello") {
        }
    }
}

function find_kv_by_split(s: string, k: string) -> string {
    for kv in split(s, ",") {
        if has_prefix(kv, k) {
            return kv
        }
    }
    return ""
}

function find_kv_by_split_seq(s: string, k: string) -> string {
    for kv in split_seq(s, ",") {
        if has_prefix(kv, k) {
            return kv
        }
    }
    return ""
}

export function benchmark_split_and_split_seq(mutable b: &testing::B) {
    let test_split_string = "k1=v1,k2=v2,k3=v3,k4=v4"
    let test_cases: [struct { name: string, input: string }] = [struct { name: string, input: string } { name: "Key found", input: "k3" }, struct { name: string, input: string } { name: "Key not found", input: "k100" }]
    for test_case in test_cases {
        b.run("bySplit " + test_case.name, function(mutable b: &testing::B) {
            b.reset_timer()
            b.report_allocs()
            while b.loop() {
                find_kv_by_split(test_split_string, test_case.input)
            }
        })
        b.run("bySplitSeq " + test_case.name, function(mutable b: &testing::B) {
            b.reset_timer()
            b.report_allocs()
            while b.loop() {
                find_kv_by_split_seq(test_split_string, test_case.input)
            }
        })
    }
}
