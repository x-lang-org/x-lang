// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bcache implements a GC-friendly cache (see [Cache]) for BoringCrypto.

// Translated from go1.27.5 src/crypto/internal/boring/bcache/cache.go
module bcache

import sync.atomic
import unsafe

// A Cache is a GC-friendly concurrent map from unsafe.Pointer to
// unsafe.Pointer. It is meant to be used for maintaining shadow
// BoringCrypto state associated with certain allocated structs, in
// particular public and private RSA and ECDSA keys.
// The cache is GC-friendly in the sense that the keys do not
// indefinitely prevent the garbage collector from collecting them.
// Instead, at the start of each GC, the cache is cleared entirely. That
// is, the cache is lossy, and the loss happens at the start of each GC.
// This means that clients need to be able to cope with cache entries
// disappearing, but it also means that clients don't need to worry about
// cache entries keeping the keys from being collected.
export struct Cache<K, V> {
    ptable: atomic::Pointer<CacheTable<K, V>>,
}

type CacheTable<K, V> = [atomic::Pointer<CacheEntry<K, V>>; CACHE_SIZE]

// A cacheEntry is a single entry in the linked list for a given hash table entry.
struct CacheEntry<K, V> {
    k: &K,
    v: atomic::Pointer<V>,
    next: &CacheEntry<K, V>,
}

//go:linkname register_cache crypto/internal/boring/bcache.registerCache
extern function register_cache(_: unsafe::Pointer)

// Cache.register registers the cache with the runtime,
// so that c.ptable can be cleared at the start of each GC.
// Register must be called during package initialization.
export function (mutable c: &Cache<K, V>).register() {
    register_cache((&c.ptable) as unsafe::Pointer)
}

// CACHE_SIZE is the number of entries in the hash table.
// The hash is the pointer value mod cacheSize, a prime.
// Collisions are resolved by maintaining a linked list in each hash slot.
const CACHE_SIZE = 1021

// Cache.table returns a pointer to the current cache hash table,
// coping with the possibility of the GC clearing it out from under us.
function (mutable c: &Cache<K, V>).table() -> &CacheTable<K, V> {
    loop {
        let mutable p = c.ptable.load()
        if p == nil {
            p = &CacheTable<K, V>::zero()
            if not c.ptable.compare_and_swap(nil, p) {
                continue
            }
        }
        return p
    }
}

// Cache.clear clears the cache.
// The runtime does this automatically at each garbage collection;
// this method is exposed only for testing.
export function (mutable c: &Cache<K, V>).clear() {
    c.ptable.store(nil)
}

// Cache.get returns the cached value associated with v,
// which is either the value v corresponding to the most recent call to Put(k, v)
// or nil if that cache entry has been dropped.
export function (mutable c: &Cache<K, V>).get(k: &K) -> &V {
    let mutable head = &c.table()[(k as unsafe::Pointer as uintptr) % CACHE_SIZE]
    let mutable e = head.load()
    while e != nil {
        if e.k == k {
            return e.v.load()
        }
        e = e.next
    }
    return nil
}

// Cache.put sets the cached value associated with k to v.
export function (mutable c: &Cache<K, V>).put(k: &K, v: &V) {
    let mutable head = &c.table()[(k as unsafe::Pointer as uintptr) % CACHE_SIZE]
    let mutable add: &CacheEntry<K, V> = nil
    let mutable no_k: &CacheEntry<K, V> = nil
    let mutable n = 0
    loop {
        let mutable e = head.load()
        let start = e
        while e != nil and e != no_k {
            if e.k == k {
                e.v.store(v)
                return
            }
            n += 1
            e = e.next
        }
        if add == nil {
            add = &CacheEntry<K, V> { k: k }
            add.v.store(v)
        }
        add.next = start
        if n >= 1000 {
            add.next = nil
        }
        if head.compare_and_swap(start, add) {
            return
        }
        no_k = start
    }
}
