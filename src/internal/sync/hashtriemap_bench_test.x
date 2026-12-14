// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/sync/hashtriemap_bench_test.go
module sync_test

import internal.sync as isync
import testing

export function benchmark_hash_trie_map_load_small(b: &testing::B) {
    benchmark_hash_trie_map_load_inner(b, test_data_small[..])
}

export function benchmark_hash_trie_map_load(b: &testing::B) {
    benchmark_hash_trie_map_load_inner(b, test_data[..])
}

export function benchmark_hash_trie_map_load_large(b: &testing::B) {
    benchmark_hash_trie_map_load_inner(b, test_data_large[..])
}

function benchmark_hash_trie_map_load_inner(mutable b: &testing::B, data: [string]) {
    b.report_allocs()
    let mutable m = isync::HashTrieMap<string, integer> {}
    for i in 0..<data.length() {
        m.load_or_store(data[i], i)
    }
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0
        while pb.next() {
            (_, _) = m.load(data[i])
            i += 1
            if i >= data.length() {
                i = 0
            }
        }
    })
}

export function benchmark_hash_trie_map_load_or_store(b: &testing::B) {
    benchmark_hash_trie_map_load_or_store_inner(b, test_data[..])
}

export function benchmark_hash_trie_map_load_or_store_large(b: &testing::B) {
    benchmark_hash_trie_map_load_or_store_inner(b, test_data_large[..])
}

function benchmark_hash_trie_map_load_or_store_inner(mutable b: &testing::B, data: [string]) {
    b.report_allocs()
    let mutable m = isync::HashTrieMap<string, integer> {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0
        while pb.next() {
            (_, _) = m.load_or_store(data[i], i)
            i += 1
            if i >= data.length() {
                i = 0
            }
        }
    })
}
