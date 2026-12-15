// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/fuzz/mutator_test.x
module fuzz

import bytes
import fmt
import os
import strconv
import testing

export function benchmark_mutator_bytes(mutable b: &testing::B) {
    let orig_env = os::getenv("GODEBUG")
    defer function() {
        os::setenv("GODEBUG", orig_env)
    }()
    os::setenv("GODEBUG", fmt::sprintf("%s,fuzzseed=123", orig_env))
    let mutable m = new_mutator()
    for size in (([integer]) { 1, 10, 100, 1000, 10000, 100000 }) {
        b.run(strconv::itoa(size), function(mutable b: &testing::B) {
            let mutable buf = ([byte])::with_length(size)
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    buf = buf[0..<size]
                    m.r = new_pcg_rand()
                    m.mutate([buf], WORKER_SHARED_MEM_SIZE)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_mutator_string(mutable b: &testing::B) {
    let orig_env = os::getenv("GODEBUG")
    defer function() {
        os::setenv("GODEBUG", orig_env)
    }()
    os::setenv("GODEBUG", fmt::sprintf("%s,fuzzseed=123", orig_env))
    let mutable m = new_mutator()
    for size in (([integer]) { 1, 10, 100, 1000, 10000, 100000 }) {
        b.run(strconv::itoa(size), function(mutable b: &testing::B) {
            let mutable buf = ([byte])::with_length(size)
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    buf = buf[0..<size]
                    m.r = new_pcg_rand()
                    m.mutate([buf as string], WORKER_SHARED_MEM_SIZE)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_mutator_all_basic_types(mutable b: &testing::B) {
    let orig_env = os::getenv("GODEBUG")
    defer function() {
        os::setenv("GODEBUG", orig_env)
    }()
    os::setenv("GODEBUG", fmt::sprintf("%s,fuzzseed=123", orig_env))
    let mutable m = new_mutator()
    let types: [any] = [
        "" as [byte], "" as string, false, 0 as float32, 0 as float, 0 as integer, 0 as int8,
        0 as int16, 0 as int32, 0 as int64, 0 as uint8, 0 as uint16, 0 as uint32, 0 as uint64
    ]
    for t in types {
        b.run(fmt::sprintf("%T", t), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    m.r = new_pcg_rand()
                    m.mutate([t], WORKER_SHARED_MEM_SIZE)
                    i += 1
                }
            }
        })
    }
}

export function test_string_immutability(mutable t: &testing::T) {
    let v: [any] = ["hello"]
    let mutable m = new_mutator()
    m.mutate(v, 1024)
    let original = assert_as<string>(v[0])
    let original_copy = ([byte])::with_length(original.length())
    original_copy.copy_from(original as [byte])
    {
        let mutable i = 0
        while i < 25 {
            m.mutate(v, 1024)
            i += 1
        }
    }
    if not bytes::equal(original as [byte], original_copy) {
        t.fatalf("string was mutated: got %x, want %x", original as [byte], original_copy)
    }
}
