// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/canonmap_test.go
module unique

import internal.abi
import runtime
import strconv
import sync
import testing
import unsafe

export function test_canon_map(t: &testing::T) {
    test_canon_map_inner(t, function() -> &CanonMap<string> {
        return new_canon_map<string>()
    })
}

export function test_canon_map_bad_hash(t: &testing::T) {
    test_canon_map_inner(t, function() -> &CanonMap<string> {
        return new_bad_canon_map<string>()
    })
}

export function test_canon_map_trunc_hash(t: &testing::T) {
    test_canon_map_inner(t, function() -> &CanonMap<string> {
        return new_trunc_canon_map<string>()
    })
}

function test_canon_map_inner(mutable t: &testing::T, new_map: () -> &CanonMap<string>) {
    t.run("LoadEmpty", function(t: &testing::T) {
        let mutable m = new_map()
        for s in test_data {
            expect_missing(t, s)(m.load(s))
        }
    })
    t.run("LoadOrStore", function(mutable t: &testing::T) {
        t.run("Sequential", function(t: &testing::T) {
            let mutable m = new_map()
            let mutable refs: [&string] = nil
            for s in test_data {
                expect_missing(t, s)(m.load(s))
                refs = refs.appending(expect_present(t, s)(m.load_or_store(s)))
                expect_present(t, s)(m.load(s))
                expect_present(t, s)(m.load_or_store(s))
            }
            drain_cleanup_queue(t)
            for s in test_data {
                expect_present(t, s)(m.load(s))
                expect_present(t, s)(m.load_or_store(s))
            }
            runtime::keep_alive(refs)
            refs = nil
            drain_cleanup_queue(t)
            for s in test_data {
                expect_missing(t, s)(m.load(s))
                expect_present(t, s)(m.load_or_store(s))
            }
        })
        t.run("ConcurrentUnsharedKeys", function(mutable t: &testing::T) {
            let make_key = function(s: string, id: integer) -> string {
                return s + "-" + strconv::itoa(id)
            }
            let mutable m = new_map()
            let gmp = runtime::gomaxprocs(-1)
            for try in 0..<3 {
                let mutable wg = sync::WaitGroup {}
                for i in 0..<gmp {
                    wg.add(1)
                    concurrently { function(id: integer) {
                        defer wg.done()
                        let mutable refs: [&string] = nil
                        for s in test_data {
                            let key = make_key(s, id)
                            if try == 0 {
                                expect_missing(t, key)(m.load(key))
                            }
                            refs = refs.appending(expect_present(t, key)(m.load_or_store(key)))
                            expect_present(t, key)(m.load(key))
                            expect_present(t, key)(m.load_or_store(key))
                        }
                        for (i, s) in test_data {
                            let key = make_key(s, id)
                            expect_present(t, key)(m.load(key))
                            {
                                let got = expect_present(t, key)(m.load_or_store(key))
                                let want = refs[i]
                                if got != want {
                                    t.common.errorf("canonical entry %p did not match ref %p", got, want)
                                }
                            }
                        }
                    }(i) }
                }
                wg.wait()
            }
            runtime::gc()
            drain_cleanup_queue(t)
            for id in 0..<gmp {
                let make_key = function(s: string) -> string {
                    return s + "-" + strconv::itoa(id)
                }
                for s in test_data {
                    let key = make_key(s)
                    expect_missing(t, key)(m.load(key))
                }
            }
        })
    })
}

function expect_missing<T: Comparable>(mutable t: &testing::T, key: T) -> (&T) -> unit {
    t.common.helper()
    return function(got: &T) {
        t.common.helper()
        if got != nil {
            t.common.errorf("expected key %v to be missing from map, got %p", key, got)
        }
    }
}

function expect_present<T: Comparable>(mutable t: &testing::T, key: T) -> (&T) -> &T {
    t.common.helper()
    return function(got: &T) -> &T {
        t.common.helper()
        if got == nil {
            t.common.errorf("expected key %v to be present in map, got %p", key, got)
        }
        if got != nil and *got != key {
            t.common.errorf("key %v is present in map, but canonical version has the wrong value: got %v, want %v", key, *got, key)
        }
        return got
    }
}

// new_bad_canon_map creates a new canonMap for the provided key type
// but with an intentionally bad hash function.
function new_bad_canon_map<T: Comparable>() -> &CanonMap<T> {
    let mutable m = new_canon_map<T>()
    m.hash = function(_: unsafe::Pointer, _: uintptr) -> uintptr {
        return 0
    }
    return m
}

// new_trunc_canon_map creates a new canonMap for the provided key type
// but with an intentionally bad hash function.
function new_trunc_canon_map<T: Comparable>() -> &CanonMap<T> {
    let mutable m = new_canon_map<T>()
    let mx: {string: integer} = nil
    let map_type = abi::type_of(mx).map_type()
    let hasher = map_type.hasher
    m.hash = function(p: unsafe::Pointer, n: uintptr) -> uintptr {
        return hasher(p, n) & (((1 as uintptr) << 4) - 1)
    }
    return m
}
