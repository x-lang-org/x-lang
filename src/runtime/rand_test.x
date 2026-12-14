// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/rand_test.go
module runtime_test

import runtime as .
import strconv
import testing
import unsafe as _

//go:linkname test_read_random runtime.TestReadRandom
export function test_read_random(mutable t: &testing::T) {
    if *read_random_failed {
        when GOOS is {
            "plan9" => {
            }
            _ => {
                t.fatalf("readRandom failed at startup")
            }
        }
    }
}

//go:linkname benchmark_cheaprand runtime.BenchmarkCheaprand
export function benchmark_cheaprand(mutable b: &testing::B) {
    while b.loop() {
        cheaprand()
    }
}

//go:linkname benchmark_cheaprand64 runtime.BenchmarkCheaprand64
export function benchmark_cheaprand64(mutable b: &testing::B) {
    while b.loop() {
        cheaprand64()
    }
}

//go:linkname benchmark_fastrand runtime.BenchmarkFastrand
export function benchmark_fastrand(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            fastrand()
        }
    })
}

//go:linkname benchmark_fastrand64 runtime.BenchmarkFastrand64
export function benchmark_fastrand64(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            fastrand64()
        }
    })
}

//go:linkname benchmark_fastrand_hashiter runtime.BenchmarkFastrandHashiter
export function benchmark_fastrand_hashiter(mutable b: &testing::B) {
    let mutable m = ({integer: integer})::with_capacity(10)
    {
        let mutable i = 0
        while i < 10 {
            m[i] = i
            i += 1
        }
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            for _ in m.keys() {
                break
            }
        }
    })
}

let mutable sink32: uint32

//go:linkname benchmark_fastrandn runtime.BenchmarkFastrandn
export function benchmark_fastrandn(mutable b: &testing::B) {
    {
        let mutable n = 2 as uint32
        while n <= 5 {
            b.run(strconv::itoa(n as integer), function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        sink32 = fastrandn(n)
                        i += 1
                    }
                }
            })
            n += 1
        }
    }
}

//go:linkname fastrand runtime.fastrand
extern function fastrand() -> uint32

//go:linkname fastrandn runtime.fastrandn
extern function fastrandn(_: uint32) -> uint32

//go:linkname fastrand64 runtime.fastrand64
extern function fastrand64() -> uint64

//go:linkname test_legacy_fastrand runtime.TestLegacyFastrand
export function test_legacy_fastrand(mutable t: &testing::T) {
    {
        let x = fastrand()
        let y = fastrand()
        let z = fastrand()
        if x == y and y == z {
            t.fatalf("fastrand three times = %#x, %#x, %#x, want different numbers", x, y, z)
        }
    }
    {
        let x = fastrandn(1e9)
        let y = fastrandn(1e9)
        let z = fastrandn(1e9)
        if x == y and y == z {
            t.fatalf("fastrandn three times = %#x, %#x, %#x, want different numbers", x, y, z)
        }
    }
    {
        let x = fastrand64()
        let y = fastrand64()
        let z = fastrand64()
        if x == y and y == z {
            t.fatalf("fastrand64 three times = %#x, %#x, %#x, want different numbers", x, y, z)
        }
    }
}
