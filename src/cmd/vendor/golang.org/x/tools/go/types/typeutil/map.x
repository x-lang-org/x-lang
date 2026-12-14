// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package typeutil defines various utilities for types, such as [Map],
// a hash table that maps [types.Type] to any value.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/types/typeutil/map.go
module typeutil

import bytes
import fmt
import go.types
import hash.maphash
import "golang.org/x/tools/internal/typeparams"

// Map is a hash-table-based mapping from types (types.Type) to
// arbitrary values.  The concrete types that implement
// the Type interface are pointers.  Since they are not canonicalized,
// == cannot be used to check for equivalence, and thus we cannot
// simply use a Go map.
// Just as with map[K]V, a nil *Map is a valid empty map.
// Read-only map operations (`Map.at`, `Map.len`, and so on) may
// safely be called concurrently.
// TODO(adonovan): deprecate in favor of https://go.dev/issues/69420
// and 69559, if the latter proposals for a generic hash-map type and
// a types.Hash function are accepted.
export struct Map {
    table: {uint32: [Entry]},
    length: integer,
}

// Entry is an entry (key/value association) in a hash bucket.
struct Entry {
    key: types::Type,
    value: any,
}

// Map.set_hasher has no effect.
// It is a relic of an optimization that is no longer profitable. Do
// not use `Hasher`, `make_hasher`, or [SetHasher] in new code.
export function (m: &Map).set_hasher(_: Hasher) {
}

// Map.delete removes the entry with the given key, if any.
// It returns true if the entry was found.
export function (mutable m: &Map).delete(key: types::Type) -> boolean {
    if m != nil and m.table != nil {
        let hash = hash(key)
        let mutable bucket = m.table[hash]
        for (i, e) in bucket {
            if e.key != nil and types::identical(key, e.key) {
                bucket[i] = Entry {}
                m.length -= 1
                return true
            }
        }
    }
    return false
}

// Map.at returns the map entry for the given key.
// The result is nil if the entry is not present.
export function (m: &Map).at(key: types::Type) -> any {
    if m != nil and m.table != nil {
        for e in m.table[hash(key)] {
            if e.key != nil and types::identical(key, e.key) {
                return e.value
            }
        }
    }
    return nil
}

// Map.set sets the map entry for key to val,
// and returns the previous entry, if any.
export function (mutable m: &Map).set(key: types::Type, value: any) -> any {
    let mutable prev: any = nil
    if m.table != nil {
        let hash = hash(key)
        let mutable bucket = m.table[hash]
        let mutable hole: &Entry = nil
        for (i, e) in bucket {
            if e.key == nil {
                hole = &bucket[i]
            } else if types::identical(key, e.key) {
                prev = e.value
                bucket[i].value = value
                return prev
            }
        }
        if hole != nil {
            *hole = Entry { key: key, value: value }
        } else {
            m.table[hash] = bucket.appending(Entry { key: key, value: value })
        }
    } else {
        let hash = hash(key)
        m.table = { hash: [Entry { key: key, value: value }] }
    }
    m.length += 1
    return prev
}

// Map.len returns the number of map entries.
export function (m: &Map).len() -> integer {
    if m != nil {
        return m.length
    }
    return 0
}

// Map.iterate calls function f on each entry in the map in unspecified order.
// If f should mutate the map, Iterate provides the same guarantees as
// Go maps: if f deletes a map entry that Iterate has not yet reached,
// f will not be invoked for it, but if f inserts a map entry that
// Iterate has not yet reached, whether or not f will be invoked for
// it is unspecified.
export function (m: &Map).iterate(f: (types::Type, any) -> unit) {
    if m != nil {
        for bucket in m.table.values() {
            for e in bucket {
                if e.key != nil {
                    f(e.key, e.value)
                }
            }
        }
    }
}

// Map.keys returns a new slice containing the set of map keys.
// The order is unspecified.
export function (mutable m: &Map).keys() -> [types::Type] {
    let mutable keys = ([types::Type])::with_capacity(m.len())
    m.iterate(function(key: types::Type, _: any) {
        keys = keys.appending(key)
    })
    return keys
}

function (mutable m: &Map).to_string(values: boolean) -> string {
    if m == nil {
        return "{}"
    }
    let mutable buf = bytes::Buffer {}
    fmt::fprint(&buf, "{")
    let mutable sep = ""
    m.iterate(function(key: types::Type, value: any) {
        fmt::fprint(&buf, sep)
        sep = ", "
        fmt::fprint(&buf, key)
        if values {
            fmt::fprintf(&buf, ": %q", value)
        }
    })
    fmt::fprint(&buf, "}")
    return buf.string()
}

// Map.string returns a string representation of the map's entries.
// Values are printed using fmt.Sprintf("%v", v).
// Order is unspecified.
export function (mutable m: &Map).string() -> string {
    return m.to_string(true)
}

// Map.keys_string returns a string representation of the map's key set.
// Order is unspecified.
export function (mutable m: &Map).keys_string() -> string {
    return m.to_string(false)
}

// hash returns the hash of type t.
// TODO(adonovan): replace by types.Hash when Go proposal #69420 is accepted.
function hash(t: types::Type) -> uint32 {
    return the_hasher.hash(t)
}

// A Hasher provides a `Hasher.hash` method to map a type to its hash value.
// Hashers are stateless, and all are equivalent.
export struct Hasher {}

let mutable the_hasher = Hasher {}

// make_hasher returns Hasher{}.
// Hashers are stateless; all are equivalent.
export function make_hasher() -> Hasher {
    return the_hasher
}

// Hasher.hash computes a hash value for the given type t such that
// Identical(t, t') => Hash(t) == Hash(t').
export function (h: Hasher).hash(t: types::Type) -> uint32 {
    return Hasher_inner { in_generic_sig: false }.hash(t)
}

// Hasher_inner holds the state of a single Hash traversal: whether we are
// inside the signature of a generic function; this is used to
// optimize `Hasher.hash_type_param`.
struct Hasher_inner {
    in_generic_sig: boolean,
}

// hash_string computes the Fowler–Noll–Vo hash of s.
function hash_string(s: string) -> uint32 {
    let mutable h: uint32 = 0
    {
        let mutable i = 0
        while i < s.length() {
            h ^= s[i] as uint32
            h *= 16777619
            i += 1
        }
    }
    return h
}

// Hasher.hash computes the hash of t.
function (mutable h: Hasher_inner).hash(t: types::Type) -> uint32 {
    when t is {
        &types::Basic as t => {
            return t.kind() as uint32
        }
        &types::Alias as t => {
            return h.hash(types::unalias(t))
        }
        &types::Array as t => {
            return 9043 + 2 * (t.len() as uint32) + 3 * h.hash(t.elem())
        }
        &types::Slice as t => {
            return 9049 + 2 * h.hash(t.elem())
        }
        &types::Struct as t => {
            let mutable hash: uint32 = 9059
            {
                let mutable i = 0
                let n = t.num_fields()
                while i < n {
                    let mutable f = t.field(i)
                    if f.anonymous() {
                        hash += 8861
                    }
                    hash += hash_string(t.tag(i))
                    hash += hash_string(f.object.name())
                    hash += h.hash(f.object.type())
                    i += 1
                }
            }
            return hash
        }
        &types::Pointer as t => {
            return 9067 + 2 * h.hash(t.elem())
        }
        &types::Signature as t => {
            let mutable hash: uint32 = 9091
            if t.variadic() {
                hash *= 8863
            }
            let mutable tparams = t.type_params()
            {
                let n = tparams.len()
                if n > 0 {
                    h.in_generic_sig = true
                    for i in 0..<n {
                        let mutable tparam = tparams.at(i)
                        hash += 7 * h.hash(tparam.constraint())
                    }
                }
            }
            return hash + 3 * h.hash_tuple(t.params()) + 5 * h.hash_tuple(t.results())
        }
        &types::Union as t => {
            return h.hash_union(t)
        }
        &types::Interface as t => {
            let mutable hash: uint32 = 9103
            {
                let mutable i = 0
                let n = t.num_methods()
                while i < n {
                    let mutable m = t.method(i)
                    hash += 3 * hash_string(m.object.name()) + 5 * h.shallow_hash(m.object.type())
                    i += 1
                }
            }
            let (terms, err) = typeparams::interface_term_set(t)
            if err == nil {
                hash += h.hash_term_set(terms)
            }
            return hash
        }
        &types::Map as t => {
            return 9109 + 2 * h.hash(t.key()) + 3 * h.hash(t.elem())
        }
        &types::Chan as t => {
            return 9127 + 2 * (t.dir() as uint32) + 3 * h.hash(t.elem())
        }
        &types::Named as t => {
            let mutable hash = h.hash_type_name(t.obj())
            let mutable targs = t.type_args()
            for targ in targs.types() {
                hash += 2 * h.hash(targ)
            }
            return hash
        }
        &types::TypeParam as t => {
            return h.hash_type_param(t)
        }
        &types::Tuple as t => {
            return h.hash_tuple(t)
        }
    }
    panic(fmt::sprintf("%T: %v", t, t))
}

function (h: Hasher_inner).hash_tuple(mutable tuple: &types::Tuple) -> uint32 {
    let n = tuple.len()
    let mutable hash = 9137 + 2 * (n as uint32)
    for i in 0..<n {
        hash += 3 * h.hash(tuple.at(i).object.type())
    }
    return hash
}

function (h: Hasher_inner).hash_union(t: &types::Union) -> uint32 {
    let (terms, err) = typeparams::union_term_set(t)
    if err != nil {
        return 9151
    }
    return h.hash_term_set(terms)
}

function (h: Hasher_inner).hash_term_set(terms: [&types::Term]) -> uint32 {
    let mutable hash = 9157 + 2 * (terms.length() as uint32)
    for term in terms {
        let mutable term_hash = h.hash(term.type())
        if term.tilde() {
            term_hash *= 9161
        }
        hash += 3 * term_hash
    }
    return hash
}

// Hasher.hash_type_param returns the hash of a type parameter.
function (h: Hasher_inner).hash_type_param(mutable t: &types::TypeParam) -> uint32 {
    if not h.in_generic_sig {
        return h.hash_type_name(t.obj())
    }
    return 9173 + 3 * (t.index() as uint32)
}

let the_seed = maphash::make_seed()

// Hasher.hash_type_name hashes the pointer of tname.
function (Hasher_inner).hash_type_name(tname: &types::TypeName) -> uint32 {
    let hash = maphash::comparable(the_seed, tname)
    return (hash ^ (hash >> 32)) as uint32
}

// Hasher.shallow_hash computes a hash of t without looking at any of its
// element Types, to avoid potential anonymous cycles in the types of
// interface methods.
// When an unnamed non-empty interface type appears anywhere among the
// arguments or results of an interface method, there is a potential
// for endless recursion. Consider:
// type X interface { m() []*interface { X } }
// The problem is that the Methods of the interface in m's result type
// include m itself; there is no mention of the named type X that
// might help us break the cycle.
// (See comment in go/types.identical, case *Interface, for more.)
function (h: Hasher_inner).shallow_hash(t: types::Type) -> uint32 {
    when t is {
        &types::Alias as t => {
            return h.shallow_hash(types::unalias(t))
        }
        &types::Signature as t => {
            let mutable hash: uint32 = 604171
            if t.variadic() {
                hash *= 971767
            }
            return hash + 1062599 * h.shallow_hash(t.params()) + 1282529 * h.shallow_hash(t.results())
        }
        &types::Tuple as t => {
            let n = t.len()
            let mutable hash = 9137 + 2 * (n as uint32)
            for i in 0..<n {
                hash += 53471161 * h.shallow_hash(t.at(i).object.type())
            }
            return hash
        }
        &types::Basic as t => {
            return 45212177 * (t.kind() as uint32)
        }
        &types::Array as t => {
            return 1524181 + 2 * (t.len() as uint32)
        }
        &types::Slice => {
            return 2690201
        }
        &types::Struct => {
            return 3326489
        }
        &types::Pointer => {
            return 4393139
        }
        &types::Union => {
            return 562448657
        }
        &types::Interface => {
            return 2124679
        }
        &types::Map => {
            return 9109
        }
        &types::Chan => {
            return 9127
        }
        &types::Named as t => {
            return h.hash_type_name(t.obj())
        }
        &types::TypeParam as t => {
            return h.hash_type_param(t)
        }
    }
    panic(fmt::sprintf("shallowHash: %T: %v", t, t))
}
