// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/handle.go
module unique

import internal.abi
import internal.sync as isync
import unsafe
import weak

let mutable zero: uintptr = 0

// Handle is a globally unique identity for some value of type T.
// Two handles compare equal exactly if the two values used to create the handles
// would have also compared equal. The comparison of two handles is trivial and
// typically much more efficient than comparing the values used to create them.
export struct Handle<T: Comparable> {
    value_field: &T,
}

// Handle.value returns a shallow copy of the T value that produced the Handle.
// Value is safe for concurrent use by multiple tasks.
export function (h: Handle<T>).value() -> T {
    return *h.value
}

// make returns a globally unique handle for a value of type T. Handles
// are equal if and only if the values used to produce them are equal.
// Make is safe for concurrent use by multiple tasks.
export function make<T: Comparable>(value: T) -> Handle<T> {
    let mutable typ = abi::type_for<T>()
    if typ.size() == 0 {
        return Handle<T> { value: (&zero) as unsafe::Pointer as &T }
    }
    let (mutable ma, ok) = unique_maps.load(typ)
    if not ok {
        let m = &UniqueMap<T> { canon_map: new_canon_map<T>(), clone_seq: make_clone_seq(typ) }
        (ma, _) = unique_maps.load_or_store(typ, m)
    }
    let mutable m = assert_as<&UniqueMap<T>>(ma)
    let mutable ptr = m.canon_map.load(value)
    if ptr == nil {
        ptr = m.canon_map.load_or_store(clone(value, &m.clone_seq))
    }
    return Handle<T> { value: ptr }
}

// unique_maps is an index of type-specific concurrent maps used for unique.Make.
// The two-level map might seem odd at first since the HashTrieMap could have "any"
// as its key type, but the issue is escape analysis. We do not want to force lookups
// to escape the argument, and using a type-specific map allows us to avoid that where
// possible (for example, for strings and plain-ol'-data structs). We also get the
// benefit of not cramming every different type into a single map, but that's certainly
// not enough to outweigh the cost of two map lookups. What is worth it though, is saving
// on those allocations.
let mutable unique_maps = isync::HashTrieMap<&abi::Type, any> {}

struct UniqueMap<T: Comparable> {
    canon_map: &CanonMap<T>,
    clone_seq: CloneSeq,
}

export function (self_recv: UniqueMap<T>).load<T: Comparable>(key: T) -> &T {
    return self_recv.canon_map.load(key)
}

export function (self_recv: UniqueMap<T>).load_or_store<T: Comparable>(key: T) -> &T {
    return self_recv.canon_map.load_or_store(key)
}

function (self_recv: UniqueMap<T>).cleanup<T: Comparable>(hash: uintptr, wp: weak::Pointer<T>) {
    self_recv.canon_map.cleanup(hash, wp)
}

function (self_recv: UniqueMap<T>).expand<T: Comparable>(old_entry: &Entry<T>, new_entry: &Entry<T>, new_hash: uintptr, hash_shift: uint, parent: &Indirect<T>) -> &Node<T> {
    return self_recv.canon_map.expand(old_entry, new_entry, new_hash, hash_shift, parent)
}
