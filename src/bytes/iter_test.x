// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/iter_test.go
module bytes_test

import bytes as .
import testing

export function benchmark_split_seq_empty_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_seq(bench_input_hard, nil) {
        }
    }
}

export function benchmark_split_seq_single_byte_separator(b: &testing::B) {
    let sep = "/" as [byte]
    for _ in 0..<b.n {
        for _ in split_seq(bench_input_hard, sep) {
        }
    }
}

export function benchmark_split_seq_multi_byte_separator(b: &testing::B) {
    let sep = "hello" as [byte]
    for _ in 0..<b.n {
        for _ in split_seq(bench_input_hard, sep) {
        }
    }
}

export function benchmark_split_after_seq_empty_separator(b: &testing::B) {
    for _ in 0..<b.n {
        for _ in split_after_seq(bench_input_hard, nil) {
        }
    }
}

export function benchmark_split_after_seq_single_byte_separator(b: &testing::B) {
    let sep = "/" as [byte]
    for _ in 0..<b.n {
        for _ in split_after_seq(bench_input_hard, sep) {
        }
    }
}

export function benchmark_split_after_seq_multi_byte_separator(b: &testing::B) {
    let sep = "hello" as [byte]
    for _ in 0..<b.n {
        for _ in split_after_seq(bench_input_hard, sep) {
        }
    }
}
