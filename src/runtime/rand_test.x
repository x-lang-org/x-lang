// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/rand_test.x
module runtime_test

import runtime as .
import strconv
import testing
import unsafe as _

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

export function benchmark_cheaprand(mutable b: &testing::B) {
    while b.loop() {
        cheaprand()
    }
}

export function benchmark_cheaprand64(mutable b: &testing::B) {
    while b.loop() {
        cheaprand64()
    }
}

export function benchmark_fastrand(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            fastrand()
        }
    })
}

export function benchmark_fastrand64(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            fastrand64()
        }
    })
}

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

export function benchmark_fastrandn(mutable b: &testing::B) {
    {
        let mutable n_iter_0 = 2 as uint32
        while n_iter_0 <= 5 {
            let mutable n = n_iter_0
            b.run(strconv::itoa(n as integer), function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        sink32 = fastrandn(n)
                        i += 1
                    }
                }
            })
            n_iter_0 += 1
        }
    }
}

//x:linkname fastrand_local runtime.fastrand
extern function fastrand_local() -> uint32

//x:linkname fastrandn_local runtime.fastrandn
extern function fastrandn_local(_: uint32) -> uint32

//x:linkname fastrand64_local runtime.fastrand64
extern function fastrand64_local() -> uint64

export function test_legacy_fastrand(mutable t: &testing::T) {
    {
        let x = fastrand_local()
        let y = fastrand_local()
        let z = fastrand_local()
        if x == y and y == z {
            t.fatalf("fastrand three times = %#x, %#x, %#x, want different numbers", x, y, z)
        }
    }
    {
        let x = fastrandn_local(1e9)
        let y = fastrandn_local(1e9)
        let z = fastrandn_local(1e9)
        if x == y and y == z {
            t.fatalf("fastrandn three times = %#x, %#x, %#x, want different numbers", x, y, z)
        }
    }
    {
        let x = fastrand64_local()
        let y = fastrand64_local()
        let z = fastrand64_local()
        if x == y and y == z {
            t.fatalf("fastrand64 three times = %#x, %#x, %#x, want different numbers", x, y, z)
        }
    }
}
