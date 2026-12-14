// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/map.go
module sync

import internal.sync as isync

// Map is like a Go map[any]any but is safe for concurrent use
// by multiple tasks without additional locking or coordination.
// Loads, stores, and deletes run in amortized constant time.
// The Map type is specialized. Most code should use a plain Go map instead,
// with separate locking or coordination, for better type safety and to make it
// easier to maintain other invariants along with the map content.
// The Map type is optimized for two common use cases: (1) when the entry for a given
// key is only ever written once but read many times, as in caches that only grow,
// or (2) when multiple tasks read, write, and overwrite entries for disjoint
// sets of keys. In these two cases, use of a Map may significantly reduce lock
// contention compared to a Go map paired with a separate `Mutex` or `RWMutex`.
// The zero Map is empty and ready for use. A Map must not be copied after first use.
// In the terminology of [the Go memory model], Map arranges that a write operation
// “synchronizes before” any read operation that observes the effect of the write, where
// read and write operations are defined as follows.
// `Map.load`, `Map.load_and_delete`, `Map.load_or_store`, `Map.swap`, `Map.compare_and_swap`,
// and `Map.compare_and_delete` are read operations;
// `Map.delete`, `Map.load_and_delete`, `Map.store`, and `Map.swap` are write operations;
// `Map.load_or_store` is a write operation when it returns loaded set to false;
// `Map.compare_and_swap` is a write operation when it returns swapped set to true;
// and `Map.compare_and_delete` is a write operation when it returns deleted set to true.
// [the Go memory model]: https://go.dev/ref/mem
export struct Map {
    _no_copy: NoCopy,
    m: isync::HashTrieMap<any, any>,
}

// Map.load returns the value stored in the map for a key, or nil if no
// value is present.
// The ok result indicates whether value was found in the map.
export function (mutable m: &Map).load(key: any) -> (any, boolean) {
    return m.m.load(key)
}

// Map.store sets the value for a key.
export function (mutable m: &Map).store(key: any, value: any) {
    m.m.store(key, value)
}

// Map.clear deletes all the entries, resulting in an empty Map.
export function (mutable m: &Map).clear() {
    m.m.clear()
}

// Map.load_or_store returns the existing value for the key if present.
// Otherwise, it stores and returns the given value.
// The loaded result is true if the value was loaded, false if stored.
export function (mutable m: &Map).load_or_store(key: any, value: any) -> (any, boolean) {
    return m.m.load_or_store(key, value)
}

// Map.load_and_delete deletes the value for a key, returning the previous value if any.
// The loaded result reports whether the key was present.
export function (mutable m: &Map).load_and_delete(key: any) -> (any, boolean) {
    return m.m.load_and_delete(key)
}

// Map.delete deletes the value for a key.
// If the key is not in the map, Delete does nothing.
export function (mutable m: &Map).delete(key: any) {
    m.m.delete(key)
}

// Map.swap swaps the value for a key and returns the previous value if any.
// The loaded result reports whether the key was present.
export function (mutable m: &Map).swap(key: any, value: any) -> (any, boolean) {
    return m.m.swap(key, value)
}

// Map.compare_and_swap swaps the old and new values for key
// if the value stored in the map is equal to old.
// The old value must be of a comparable type.
export function (mutable m: &Map).compare_and_swap(key: any, old: any, new: any) -> boolean {
    return m.m.compare_and_swap(key, old, new)
}

// Map.compare_and_delete deletes the entry for key if its value is equal to old.
// The old value must be of a comparable type.
// If there is no current value for key in the map, CompareAndDelete
// returns false (even if the old value is the nil interface value).
export function (mutable m: &Map).compare_and_delete(key: any, old: any) -> boolean {
    return m.m.compare_and_delete(key, old)
}

// Map.range calls f sequentially for each key and value present in the map.
// If f returns false, range stops the iteration.
// Range does not necessarily correspond to any consistent snapshot of the Map's
// contents: no key will be visited more than once, but if the value for any key
// is stored or deleted concurrently (including by f), Range may reflect any
// mapping for that key from any point during the Range call. Range does not
// block other methods on the receiver; even f itself may call any method on m.
// Range may be O(N) with the number of elements in the map even if f returns
// false after a constant number of calls.
export function (mutable m: &Map).range(f: (any, any) -> boolean) {
    m.m.range(f)
}
