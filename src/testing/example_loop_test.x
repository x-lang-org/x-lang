// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/example_loop_test.go
module testing_test

import math.rand.v2 as rand
import testing

// ex_benchmark shows how to use b.Loop in a benchmark.
// (If this were a real benchmark, not an example, this would be named
// BenchmarkSomething.)
export function ex_benchmark(mutable b: &testing::B) {
    let mutable input = ([integer])::with_length(128 << 10)
    for i in 0..<input.length() {
        input[i] = rand::int_val()
    }
    while b.loop() {
        sum(input)
    }
}

function sum(data: [integer]) -> integer {
    let mutable total = 0
    for value in data {
        total += value
    }
    return total
}

export function example_b_loop() {
    testing::benchmark(ex_benchmark)
}
