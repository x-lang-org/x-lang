// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/sync/hashtriemap_test.go
module sync_test

import fmt
import internal.sync as isync
import math
import runtime
import strconv
import sync
import testing
import weak

export function test_hash_trie_map(t: &testing::T) {
    test_hash_trie_map_inner(t, function() -> &isync::HashTrieMap<string, integer> {
        let mutable m = isync::HashTrieMap<string, integer> {}
        return &m
    })
}

export function test_hash_trie_map_bad_hash(t: &testing::T) {
    test_hash_trie_map_inner(t, function() -> &isync::HashTrieMap<string, integer> {
        return isync::new_bad_hash_trie_map<string, integer>()
    })
}

export function test_hash_trie_map_trunc_hash(t: &testing::T) {
    test_hash_trie_map_inner(t, function() -> &isync::HashTrieMap<string, integer> {
        return isync::new_trunc_hash_trie_map<string, integer>()
    })
}

function test_hash_trie_map_inner(mutable t: &testing::T, new_map: () -> &isync::HashTrieMap<string, integer>) {
    t.run("LoadEmpty", function(t: &testing::T) {
        let mutable m = new_map()
        for s in test_data {
            expect_missing(t, s, 0)(m.load(s))
        }
    })
    t.run("LoadOrStore", function(t: &testing::T) {
        let mutable m = new_map()
        for (i, s) in test_data {
            expect_missing(t, s, 0)(m.load(s))
            expect_stored(t, s, i)(m.load_or_store(s, i))
            expect_present(t, s, i)(m.load(s))
            expect_loaded(t, s, i)(m.load_or_store(s, 0))
        }
        for (i, s) in test_data {
            expect_present(t, s, i)(m.load(s))
            expect_loaded(t, s, i)(m.load_or_store(s, 0))
        }
    })
    t.run("All", function(t: &testing::T) {
        let m = new_map()
        test_all(t, m, test_data_map(test_data[..]), function(_: string, _: integer) -> boolean {
            return true
        })
    })
    t.run("Clear", function(mutable t: &testing::T) {
        t.run("Simple", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            m.clear()
            for s in test_data {
                expect_missing(t, s, 0)(m.load(s))
            }
        })
        t.run("Concurrent", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
            }
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    for s in test_data {
                        expect_not_deleted(t, s, math::MAX_INT)(m.compare_and_delete(s, math::MAX_INT))
                        m.compare_and_swap(s, i, i + 1)
                    }
                }(i) }
            }
            runtime::gosched()
            m.clear()
            wg.wait()
            for s in test_data {
                expect_missing(t, s, 0)(m.load(s))
            }
        })
    })
    t.run("CompareAndDelete", function(mutable t: &testing::T) {
        t.run("All", function(t: &testing::T) {
            let mutable m = new_map()
            for _ in 0..<3 {
                for (i, s) in test_data {
                    expect_missing(t, s, 0)(m.load(s))
                    expect_stored(t, s, i)(m.load_or_store(s, i))
                    expect_present(t, s, i)(m.load(s))
                    expect_loaded(t, s, i)(m.load_or_store(s, 0))
                }
                for (i, s) in test_data {
                    expect_present(t, s, i)(m.load(s))
                    expect_not_deleted(t, s, math::MAX_INT)(m.compare_and_delete(s, math::MAX_INT))
                    expect_deleted(t, s, i)(m.compare_and_delete(s, i))
                    expect_not_deleted(t, s, i)(m.compare_and_delete(s, i))
                    expect_missing(t, s, 0)(m.load(s))
                }
                for s in test_data {
                    expect_missing(t, s, 0)(m.load(s))
                }
            }
        })
        t.run("One", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            expect_not_deleted(t, test_data[15], math::MAX_INT)(m.compare_and_delete(test_data[15], math::MAX_INT))
            expect_deleted(t, test_data[15], 15)(m.compare_and_delete(test_data[15], 15))
            expect_not_deleted(t, test_data[15], 15)(m.compare_and_delete(test_data[15], 15))
            for (i, s) in test_data {
                if i == 15 {
                    expect_missing(t, s, 0)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("Multiple", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            for i in [1, 105, 6, 85] {
                expect_not_deleted(t, test_data[i], math::MAX_INT)(m.compare_and_delete(test_data[i], math::MAX_INT))
                expect_deleted(t, test_data[i], i)(m.compare_and_delete(test_data[i], i))
                expect_not_deleted(t, test_data[i], i)(m.compare_and_delete(test_data[i], i))
            }
            for (i, s) in test_data {
                if i == 1 or i == 105 or i == 6 or i == 85 {
                    expect_missing(t, s, 0)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("Iterate", function(t: &testing::T) {
            let mutable m = new_map()
            test_all(t, m, test_data_map(test_data[..]), function(s: string, i: integer) -> boolean {
                expect_deleted(t, s, i)(m.compare_and_delete(s, i))
                return true
            })
            for s in test_data {
                expect_missing(t, s, 0)(m.load(s))
            }
        })
        t.run("ConcurrentUnsharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    let make_key = function(s: string) -> string {
                        return s + "-" + strconv::itoa(id)
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                        expect_stored(t, key, id)(m.load_or_store(key, id))
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded(t, key, id)(m.load_or_store(key, 0))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id)(m.load(key))
                        expect_deleted(t, key, id)(m.compare_and_delete(key, id))
                        expect_missing(t, key, 0)(m.load(key))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                    }
                }(i) }
            }
            wg.wait()
        })
        t.run("ConcurrentSharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
            }
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    for (i, s) in test_data {
                        expect_not_deleted(t, s, math::MAX_INT)(m.compare_and_delete(s, math::MAX_INT))
                        m.compare_and_delete(s, i)
                        expect_missing(t, s, 0)(m.load(s))
                    }
                    for s in test_data {
                        expect_missing(t, s, 0)(m.load(s))
                    }
                }(i) }
            }
            wg.wait()
        })
    })
    t.run("CompareAndSwap", function(mutable t: &testing::T) {
        t.run("All", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            for j in 0..<3 {
                for (i, s) in test_data {
                    expect_present(t, s, i + j)(m.load(s))
                    expect_not_swapped(t, s, math::MAX_INT, i + j + 1)(m.compare_and_swap(s, math::MAX_INT, i + j + 1))
                    expect_swapped(t, s, i, i + j + 1)(m.compare_and_swap(s, i + j, i + j + 1))
                    expect_not_swapped(t, s, i + j, i + j + 1)(m.compare_and_swap(s, i + j, i + j + 1))
                    expect_present(t, s, i + j + 1)(m.load(s))
                }
            }
            for (i, s) in test_data {
                expect_present(t, s, i + 3)(m.load(s))
            }
        })
        t.run("One", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            expect_not_swapped(t, test_data[15], math::MAX_INT, 16)(m.compare_and_swap(test_data[15], math::MAX_INT, 16))
            expect_swapped(t, test_data[15], 15, 16)(m.compare_and_swap(test_data[15], 15, 16))
            expect_not_swapped(t, test_data[15], 15, 16)(m.compare_and_swap(test_data[15], 15, 16))
            for (i, s) in test_data {
                if i == 15 {
                    expect_present(t, s, 16)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("Multiple", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            for i in [1, 105, 6, 85] {
                expect_not_swapped(t, test_data[i], math::MAX_INT, i + 1)(m.compare_and_swap(test_data[i], math::MAX_INT, i + 1))
                expect_swapped(t, test_data[i], i, i + 1)(m.compare_and_swap(test_data[i], i, i + 1))
                expect_not_swapped(t, test_data[i], i, i + 1)(m.compare_and_swap(test_data[i], i, i + 1))
            }
            for (i, s) in test_data {
                if i == 1 or i == 105 or i == 6 or i == 85 {
                    expect_present(t, s, i + 1)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("ConcurrentUnsharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    let make_key = function(s: string) -> string {
                        return s + "-" + strconv::itoa(id)
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                        expect_stored(t, key, id)(m.load_or_store(key, id))
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded(t, key, id)(m.load_or_store(key, 0))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id)(m.load(key))
                        expect_swapped(t, key, id, id + 1)(m.compare_and_swap(key, id, id + 1))
                        expect_present(t, key, id + 1)(m.load(key))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id + 1)(m.load(key))
                    }
                }(i) }
            }
            wg.wait()
        })
        t.run("ConcurrentUnsharedKeysWithDelete", function(t: &testing::T) {
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    let make_key = function(s: string) -> string {
                        return s + "-" + strconv::itoa(id)
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                        expect_stored(t, key, id)(m.load_or_store(key, id))
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded(t, key, id)(m.load_or_store(key, 0))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id)(m.load(key))
                        expect_swapped(t, key, id, id + 1)(m.compare_and_swap(key, id, id + 1))
                        expect_present(t, key, id + 1)(m.load(key))
                        expect_deleted(t, key, id + 1)(m.compare_and_delete(key, id + 1))
                        expect_not_swapped(t, key, id + 1, id + 2)(m.compare_and_swap(key, id + 1, id + 2))
                        expect_not_deleted(t, key, id + 1)(m.compare_and_delete(key, id + 1))
                        expect_missing(t, key, 0)(m.load(key))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                    }
                }(i) }
            }
            wg.wait()
        })
        t.run("ConcurrentSharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
            }
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    for (i, s) in test_data {
                        expect_not_swapped(t, s, math::MAX_INT, i + 1)(m.compare_and_swap(s, math::MAX_INT, i + 1))
                        m.compare_and_swap(s, i, i + 1)
                        expect_present(t, s, i + 1)(m.load(s))
                    }
                    for (i, s) in test_data {
                        expect_present(t, s, i + 1)(m.load(s))
                    }
                }(i) }
            }
            wg.wait()
        })
    })
    t.run("Swap", function(mutable t: &testing::T) {
        t.run("All", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_not_loaded_from_swap(t, s, i)(m.swap(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded_from_swap(t, s, i, i)(m.swap(s, i))
            }
            for j in 0..<3 {
                for (i, s) in test_data {
                    expect_present(t, s, i + j)(m.load(s))
                    expect_loaded_from_swap(t, s, i + j, i + j + 1)(m.swap(s, i + j + 1))
                    expect_present(t, s, i + j + 1)(m.load(s))
                }
            }
            for (i, s) in test_data {
                expect_loaded_from_swap(t, s, i + 3, i + 3)(m.swap(s, i + 3))
            }
        })
        t.run("One", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_not_loaded_from_swap(t, s, i)(m.swap(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded_from_swap(t, s, i, i)(m.swap(s, i))
            }
            expect_loaded_from_swap(t, test_data[15], 15, 16)(m.swap(test_data[15], 16))
            for (i, s) in test_data {
                if i == 15 {
                    expect_present(t, s, 16)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("Multiple", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_not_loaded_from_swap(t, s, i)(m.swap(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded_from_swap(t, s, i, i)(m.swap(s, i))
            }
            for i in [1, 105, 6, 85] {
                expect_loaded_from_swap(t, test_data[i], i, i + 1)(m.swap(test_data[i], i + 1))
            }
            for (i, s) in test_data {
                if i == 1 or i == 105 or i == 6 or i == 85 {
                    expect_present(t, s, i + 1)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("ConcurrentUnsharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    let make_key = function(s: string) -> string {
                        return s + "-" + strconv::itoa(id)
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                        expect_not_loaded_from_swap(t, key, id)(m.swap(key, id))
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded_from_swap(t, key, id, id)(m.swap(key, id))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded_from_swap(t, key, id, id + 1)(m.swap(key, id + 1))
                        expect_present(t, key, id + 1)(m.load(key))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id + 1)(m.load(key))
                    }
                }(i) }
            }
            wg.wait()
        })
        t.run("ConcurrentUnsharedKeysWithDelete", function(t: &testing::T) {
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    let make_key = function(s: string) -> string {
                        return s + "-" + strconv::itoa(id)
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                        expect_not_loaded_from_swap(t, key, id)(m.swap(key, id))
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded_from_swap(t, key, id, id)(m.swap(key, id))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded_from_swap(t, key, id, id + 1)(m.swap(key, id + 1))
                        expect_present(t, key, id + 1)(m.load(key))
                        expect_deleted(t, key, id + 1)(m.compare_and_delete(key, id + 1))
                        expect_not_loaded_from_swap(t, key, id + 2)(m.swap(key, id + 2))
                        expect_present(t, key, id + 2)(m.load(key))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id + 2)(m.load(key))
                    }
                }(i) }
            }
            wg.wait()
        })
        t.run("ConcurrentSharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
            }
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    for (i, s) in test_data {
                        m.swap(s, i + 1)
                        expect_present(t, s, i + 1)(m.load(s))
                    }
                    for (i, s) in test_data {
                        expect_present(t, s, i + 1)(m.load(s))
                    }
                }(i) }
            }
            wg.wait()
        })
    })
    t.run("LoadAndDelete", function(mutable t: &testing::T) {
        t.run("All", function(t: &testing::T) {
            let mutable m = new_map()
            for _ in 0..<3 {
                for (i, s) in test_data {
                    expect_missing(t, s, 0)(m.load(s))
                    expect_stored(t, s, i)(m.load_or_store(s, i))
                    expect_present(t, s, i)(m.load(s))
                    expect_loaded(t, s, i)(m.load_or_store(s, 0))
                }
                for (i, s) in test_data {
                    expect_present(t, s, i)(m.load(s))
                    expect_loaded_from_delete(t, s, i)(m.load_and_delete(s))
                    expect_missing(t, s, 0)(m.load(s))
                    expect_not_loaded_from_delete(t, s, 0)(m.load_and_delete(s))
                }
                for s in test_data {
                    expect_missing(t, s, 0)(m.load(s))
                }
            }
        })
        t.run("One", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            expect_present(t, test_data[15], 15)(m.load(test_data[15]))
            expect_loaded_from_delete(t, test_data[15], 15)(m.load_and_delete(test_data[15]))
            expect_missing(t, test_data[15], 0)(m.load(test_data[15]))
            expect_not_loaded_from_delete(t, test_data[15], 0)(m.load_and_delete(test_data[15]))
            for (i, s) in test_data {
                if i == 15 {
                    expect_missing(t, s, 0)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("Multiple", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
                expect_present(t, s, i)(m.load(s))
                expect_loaded(t, s, i)(m.load_or_store(s, 0))
            }
            for i in [1, 105, 6, 85] {
                expect_present(t, test_data[i], i)(m.load(test_data[i]))
                expect_loaded_from_delete(t, test_data[i], i)(m.load_and_delete(test_data[i]))
                expect_missing(t, test_data[i], 0)(m.load(test_data[i]))
                expect_not_loaded_from_delete(t, test_data[i], 0)(m.load_and_delete(test_data[i]))
            }
            for (i, s) in test_data {
                if i == 1 or i == 105 or i == 6 or i == 85 {
                    expect_missing(t, s, 0)(m.load(s))
                } else {
                    expect_present(t, s, i)(m.load(s))
                }
            }
        })
        t.run("Iterate", function(t: &testing::T) {
            let mutable m = new_map()
            test_all(t, m, test_data_map(test_data[..]), function(s: string, i: integer) -> boolean {
                expect_loaded_from_delete(t, s, i)(m.load_and_delete(s))
                return true
            })
            for s in test_data {
                expect_missing(t, s, 0)(m.load(s))
            }
        })
        t.run("ConcurrentUnsharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    let make_key = function(s: string) -> string {
                        return s + "-" + strconv::itoa(id)
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                        expect_stored(t, key, id)(m.load_or_store(key, id))
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded(t, key, id)(m.load_or_store(key, 0))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_present(t, key, id)(m.load(key))
                        expect_loaded_from_delete(t, key, id)(m.load_and_delete(key))
                        expect_missing(t, key, 0)(m.load(key))
                    }
                    for s in test_data {
                        let key = make_key(s)
                        expect_missing(t, key, 0)(m.load(key))
                    }
                }(i) }
            }
            wg.wait()
        })
        t.run("ConcurrentSharedKeys", function(t: &testing::T) {
            let mutable m = new_map()
            for (i, s) in test_data {
                expect_missing(t, s, 0)(m.load(s))
                expect_stored(t, s, i)(m.load_or_store(s, i))
            }
            let gmp = runtime::gomaxprocs(-1)
            let mutable wg = sync::WaitGroup {}
            for i in 0..<gmp {
                wg.add(1)
                concurrently { function(id: integer) {
                    defer wg.done()
                    for s in test_data {
                        m.load_and_delete(s)
                        expect_missing(t, s, 0)(m.load(s))
                    }
                    for s in test_data {
                        expect_missing(t, s, 0)(m.load(s))
                    }
                }(i) }
            }
            wg.wait()
        })
    })
}

function test_all<K: Comparable, V: Comparable>(mutable t: &testing::T, mutable m: &isync::HashTrieMap<K, V>, test_data: {K: V}, yield: (K, V) -> boolean) {
    for (k, v) in test_data {
        expect_stored(t, k, v)(m.load_or_store(k, v))
    }
    let mutable visited = ({K: integer})::new()
    m.all()(function(key: K, got: V) -> boolean {
        let (want, ok) = test_data[key]
        if not ok {
            t.common.errorf("unexpected key %v in map", key)
            return false
        }
        if got != want {
            t.common.errorf("expected key %v to have value %v, got %v", key, want, got)
            return false
        }
        visited[key] += 1
        return yield(key, got)
    })
    for (key, n) in visited {
        if n > 1 {
            t.common.errorf("visited key %v more than once", key)
        }
    }
}

function expect_present<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, want: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(got: V, ok: boolean) {
        t.common.helper()
        if not ok {
            t.common.errorf("expected key %v to be present in map", key)
        }
        if ok and got != want {
            t.common.errorf("expected key %v to have value %v, got %v", key, want, got)
        }
    }
}

function expect_missing<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, want: V) -> (V, boolean) -> unit {
    t.common.helper()
    if want != *(&V::zero()) {
        panic("expectMissing must always have a zero value variable")
    }
    return function(got: V, ok: boolean) {
        t.common.helper()
        if ok {
            t.common.errorf("expected key %v to be missing from map, got value %v", key, got)
        }
        if not ok and got != want {
            t.common.errorf("expected missing key %v to be paired with the zero value; got %v", key, got)
        }
    }
}

function expect_loaded<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, want: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(got: V, loaded: boolean) {
        t.common.helper()
        if not loaded {
            t.common.errorf("expected key %v to have been loaded, not stored", key)
        }
        if got != want {
            t.common.errorf("expected key %v to have value %v, got %v", key, want, got)
        }
    }
}

function expect_stored<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, want: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(got: V, loaded: boolean) {
        t.common.helper()
        if loaded {
            t.common.errorf("expected inserted key %v to have been stored, not loaded", key)
        }
        if got != want {
            t.common.errorf("expected inserted key %v to have value %v, got %v", key, want, got)
        }
    }
}

function expect_deleted<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, old: V) -> (boolean) -> unit {
    t.common.helper()
    return function(deleted: boolean) {
        t.common.helper()
        if not deleted {
            t.common.errorf("expected key %v with value %v to be in map and deleted", key, old)
        }
    }
}

function expect_not_deleted<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, old: V) -> (boolean) -> unit {
    t.common.helper()
    return function(deleted: boolean) {
        t.common.helper()
        if deleted {
            t.common.errorf("expected key %v with value %v to not be in map and thus not deleted", key, old)
        }
    }
}

function expect_swapped<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, old: V, new: V) -> (boolean) -> unit {
    t.common.helper()
    return function(swapped: boolean) {
        t.common.helper()
        if not swapped {
            t.common.errorf("expected key %v with value %v to be in map and swapped for %v", key, old, new)
        }
    }
}

function expect_not_swapped<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, old: V, new: V) -> (boolean) -> unit {
    t.common.helper()
    return function(swapped: boolean) {
        t.common.helper()
        if swapped {
            t.common.errorf("expected key %v with value %v to not be in map or not swapped for %v", key, old, new)
        }
    }
}

function expect_loaded_from_swap<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, want: V, new: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(got: V, loaded: boolean) {
        t.common.helper()
        if not loaded {
            t.common.errorf("expected key %v to be in map and for %v to have been swapped for %v", key, want, new)
        } else if want != got {
            t.common.errorf("key %v had its value %v swapped for %v, but expected it to have value %v", key, got, new, want)
        }
    }
}

function expect_not_loaded_from_swap<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, new: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(old: V, loaded: boolean) {
        t.common.helper()
        if loaded {
            t.common.errorf("expected key %v to not be in map, but found value %v for it", key, old)
        }
    }
}

function expect_loaded_from_delete<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, want: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(got: V, loaded: boolean) {
        t.common.helper()
        if not loaded {
            t.common.errorf("expected key %v to be in map to be deleted", key)
        } else if want != got {
            t.common.errorf("key %v was deleted with value %v, but expected it to have value %v", key, got, want)
        }
    }
}

function expect_not_loaded_from_delete<K: Comparable, V: Comparable>(mutable t: &testing::T, key: K, _: V) -> (V, boolean) -> unit {
    t.common.helper()
    return function(old: V, loaded: boolean) {
        t.common.helper()
        if loaded {
            t.common.errorf("expected key %v to not be in map, but found value %v for it", key, old)
        }
    }
}

function test_data_map(data: [string]) -> {string: integer} {
    let mutable m = ({string: integer})::new()
    for (i, s) in data {
        m[s] = i
    }
    return m
}

let mutable test_data_small: [string; 8] = ([string; 8])::zero()

let mutable test_data: [string; 128] = ([string; 128])::zero()

let mutable test_data_large: [string; 131072] = ([string; 131072])::zero()

function init() {
    for i in 0..<test_data_small.length() {
        test_data_small[i] = fmt::sprintf("%b", i)
    }
    for i in 0..<test_data.length() {
        test_data[i] = fmt::sprintf("%b", i)
    }
    for i in 0..<test_data_large.length() {
        test_data_large[i] = fmt::sprintf("%b", i)
    }
}

// test_concurrent_cache tests HashTrieMap in a scenario where it is used as
// the basis of a memory-efficient concurrent cache. We're specifically
// looking to make sure that CompareAndSwap and CompareAndDelete are
// atomic with respect to one another. When competing for the same
// key-value pair, they must not both succeed.
// This test is a regression test for issue #70970.
export function test_concurrent_cache(mutable t: &testing::T) {
    type Dummy = [byte; 32]
    let mutable m = isync::HashTrieMap<integer, weak::Pointer<Dummy>> {}
    struct CleanupArg {
        key: integer,
        value: weak::Pointer<Dummy>,
    }
    let cleanup = function(arg: CleanupArg) {
        m.compare_and_delete(arg.key, arg.value)
    }
    let get = function(mutable m: &isync::HashTrieMap<integer, weak::Pointer<Dummy>>, key: integer) -> &Dummy {
        let nv = &Dummy::zero()
        let nw = weak::make(nv)
        loop {
            let (w, loaded) = m.load_or_store(key, nw)
            if not loaded {
                runtime::add_cleanup(nv, cleanup, CleanupArg { key: key, value: nw })
                return nv
            }
            {
                let v = w.value()
                if v != nil {
                    return v
                }
            }
            if m.compare_and_swap(key, w, nw) {
                runtime::add_cleanup(nv, cleanup, CleanupArg { key: key, value: nw })
                return nv
            }
        }
    }
    const N = 100_000
    const P = 5_000
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    for i in 0..<N {
        concurrently { function() {
            defer wg.done()
            let a = get(&m, i % P)
            let b = get(&m, i % P)
            if a != b {
                t.common.errorf("consecutive cache reads returned different values: a != b (%p vs %p)\n", a, b)
            }
        }() }
    }
    wg.wait()
}
