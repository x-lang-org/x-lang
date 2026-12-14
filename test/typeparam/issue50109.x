// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50109.x
module main

import fmt

export interface AnyCacher<T> {
    function get(k: string) -> (T, boolean)
    function set(k: string, x: T)
}

// Item ...
export struct Item<T> {
    export object: T,
}

// AnyCache implements AnyCacher
export struct AnyCache<T> {
    any_cache: &AnyCache_inner<T>,
}

export function (self_recv: AnyCache<T>).get(k: string) -> (T, boolean) {
    return self_recv.any_cache.get(k)
}

export function (self_recv: AnyCache<T>).set(k: string, x: T) {
    self_recv.any_cache.set(k, x)
}

struct AnyCache_inner<T> {
    items: {string: Item<T>},
    janitor: &Janitor<T>,
}

// AnyCache.set adds an item to the cache, replacing any existing item.
export function (mutable c: &AnyCache_inner<T>).set(k: string, x: T) {
    c.items[k] = Item<T> { object: x }
}

// AnyCache.get gets an item from the cache. Returns the item or nil, and a bool indicating
// whether the key was found.
export function (c: &AnyCache_inner<T>).get(k: string) -> (T, boolean) {
    let (item, found) = c.items[k]
    if not found {
        let ret: T = T::zero()
        return (ret, false)
    }
    return (item.object, true)
}

struct Janitor<T> {
    stop: Channel<boolean>,
}

function new_any_cache<T>(m: {string: Item<T>}) -> &AnyCache_inner<T> {
    let c = &AnyCache_inner<T> { items: m }
    return c
}

// NewAny[T any](...) returns a new AnyCache[T].
export function new_any<T>() -> &AnyCache<T> {
    let items = ({string: Item<T>})::new()
    return &AnyCache<T> { any_cache: new_any_cache(items) }
}

// NewAnyCacher[T any](...) returns an AnyCacher[T] interface.
export function new_any_cacher<T>() -> AnyCacher<T> {
    return new_any<T>()
}

export struct MyStruct {
    export name: string,
}

function main() {
    let c = new_any_cacher<any>()
    let my_struct = &MyStruct { name: "MySuperStruct" }
    c.set("MySuperStruct", my_struct)
    let (my_raw_cached_struct, found) = c.get("MySuperStruct")
    if found {
        let my_cached_struct = assert_as<&MyStruct>(my_raw_cached_struct)
        fmt::printf("%s", my_cached_struct.name)
    } else {
        fmt::printf("Error: MySuperStruct not found in cache")
    }
}
