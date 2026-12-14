// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package par implements parallel execution helpers.

// Translated from go1.27.5 src/cmd/internal/par/work.go
module par

import errors
import math.rand
import sync
import sync.atomic

// Work manages a set of work items to be executed in parallel, at most once each.
// The items in the set must all be valid map keys.
export struct Work<T: Comparable> {
    f: (T) -> unit,
    running: integer,
    mu: sync::Mutex,
    added: {T: boolean},
    todo: [T],
    wait: sync::Cond,
    waiting: integer,
}

function (mutable w: &Work<T>).init() {
    if w.added == nil {
        w.added = ({T: boolean})::new()
    }
}

// Work.add adds item to the work set, if it hasn't already been added.
export function (mutable w: &Work<T>).add(item: T) {
    w.mu.lock()
    w.init()
    if not w.added[item] {
        w.added[item] = true
        w.todo = w.todo.appending(item)
        if w.waiting > 0 {
            w.wait.signal()
        }
    }
    w.mu.unlock()
}

// Work.do runs f in parallel on items from the work set,
// with at most n invocations of f running at a time.
// It returns when everything added to the work set has been processed.
// At least one item should have been added to the work set
// before calling Do (or else Do returns immediately),
// but it is allowed for f(item) to add new items to the set.
// Do should only be used once on a given Work.
export function (mutable w: &Work<T>).do(n: integer, f: (T) -> unit) {
    if n < 1 {
        panic("par.Work.Do: n < 1")
    }
    if w.running >= 1 {
        panic("par.Work.Do: already called Do")
    }
    w.running = n
    w.f = f
    w.wait.l = &w.mu
    {
        let mutable i = 0
        while i < n - 1 {
            concurrently { w.runner() }
            i += 1
        }
    }
    w.runner()
}

// Work.runner executes work in w until both nothing is left to do
// and all the runners are waiting for work.
// (Then all the runners return.)
function (mutable w: &Work<T>).runner() {
    loop {
        w.mu.lock()
        while w.todo.length() == 0 {
            w.waiting += 1
            if w.waiting == w.running {
                w.wait.broadcast()
                w.mu.unlock()
                return
            }
            w.wait.wait()
            w.waiting -= 1
        }
        let i = rand::intn(w.todo.length())
        let item = w.todo[i]
        w.todo[i] = w.todo[w.todo.length() - 1]
        w.todo = w.todo[..<w.todo.length() - 1]
        w.mu.unlock()
        w.f(item)
    }
}

// ErrCache is like Cache except that it also stores
// an error value alongside the cached value V.
export struct ErrCache<K: Comparable, V> {
    export cache: Cache<K, ErrValue<V>>,
}

struct ErrValue<V> {
    v: V,
    err: Error,
}

export function (mutable c: &ErrCache<K, V>).do(key: K, f: () -> (V, Error)) -> (V, Error) {
    let v = c.cache.do(key, function() -> ErrValue<V> {
        let (v, err) = f()
        return ErrValue<V> { v: v, err: err }
    })
    return (v.v, v.err)
}

export let err_cache_entry_not_found = errors::new("cache entry not found")

// ErrCache.get returns the cached result associated with key.
// It returns ErrCacheEntryNotFound if there is no such result.
export function (mutable c: &ErrCache<K, V>).get(key: K) -> (V, Error) {
    let (mutable v, ok) = c.cache.get(key)
    if not ok {
        v.err = err_cache_entry_not_found
    }
    return (v.v, v.err)
}

// Cache runs an action once per key and caches the result.
export struct Cache<K: Comparable, V> {
    m: sync::Map,
}

struct CacheEntry<V> {
    done: atomic::Bool,
    mu: sync::Mutex,
    result: V,
}

// Cache.do calls the function f if and only if Do is being called for the first time with this key.
// No call to Do with a given key returns until the one call to f returns.
// Do returns the value returned by the one call to f.
export function (mutable c: &Cache<K, V>).do(key: K, f: () -> V) -> V {
    let (mutable entry_iface, ok) = c.m.load(key)
    if not ok {
        (entry_iface, _) = c.m.load_or_store(key, &CacheEntry<V> {})
    }
    let mutable e = assert_as<&CacheEntry<V>>(entry_iface)
    if not e.done.load() {
        e.mu.lock()
        if not e.done.load() {
            e.result = f()
            e.done.store(true)
        }
        e.mu.unlock()
    }
    return e.result
}

// Cache.get returns the cached result associated with key
// and reports whether there is such a result.
// If the result for key is being computed, Get does not wait for the computation to finish.
export function (mutable c: &Cache<K, V>).get(key: K) -> (V, boolean) {
    let (entry_iface, ok) = c.m.load(key)
    if not ok {
        return (*(&V::zero()), false)
    }
    let mutable e = assert_as<&CacheEntry<V>>(entry_iface)
    if not e.done.load() {
        return (*(&V::zero()), false)
    }
    return (e.result, true)
}
