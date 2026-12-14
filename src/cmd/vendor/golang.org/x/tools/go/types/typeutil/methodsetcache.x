// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements a cache of method sets.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/types/typeutil/methodsetcache.go
module typeutil

import go.types
import sync

// A MethodSetCache records the method set of each type T for which
// MethodSet(T) is called so that repeat queries are fast.
// The zero value is a ready-to-use cache instance.
export struct MethodSetCache {
    mu: sync::Mutex,
    named: {&types::Named: struct { value: &types::MethodSet, pointer: &types::MethodSet }},
    others: {types::Type: &types::MethodSet},
}

// MethodSetCache.method_set returns the method set of type T.  It is thread-safe.
// If cache is nil, this function is equivalent to types.NewMethodSet(T).
// Utility functions can thus expose an optional *MethodSetCache
// parameter to clients that care about performance.
export function (mutable cache: &MethodSetCache).method_set(t: types::Type) -> &types::MethodSet {
    if cache == nil {
        return types::new_method_set(t)
    }
    cache.mu.lock()
    defer cache.mu.unlock()
    when types::unalias(t) is {
        &types::Named as t => {
            return cache.lookup_named(t).value
        }
        &types::Pointer as t => {
            {
                let (n, ok) = try_as<&types::Named>(types::unalias(t.elem()))
                if ok {
                    return cache.lookup_named(n).pointer
                }
            }
        }
    }
    let mutable mset = cache.others[t]
    if mset == nil {
        mset = types::new_method_set(t)
        if cache.others == nil {
            cache.others = ({types::Type: &types::MethodSet})::new()
        }
        cache.others[t] = mset
    }
    return mset
}

function (mutable cache: &MethodSetCache).lookup_named(named: &types::Named) -> struct { value: &types::MethodSet, pointer: &types::MethodSet } {
    if cache.named == nil {
        cache.named = ({&types::Named: struct { value: &types::MethodSet, pointer: &types::MethodSet }})::new()
    }
    let (mutable msets, ok) = cache.named[named]
    if not ok {
        msets.value = types::new_method_set(named)
        msets.pointer = types::new_method_set(types::new_pointer(named))
        cache.named[named] = msets
    }
    return msets
}
