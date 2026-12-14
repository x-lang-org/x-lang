// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/sync/hashtriemap.go
module sync

import internal.abi
import internal.goarch
import sync.atomic
import unsafe

// HashTrieMap is an implementation of a concurrent hash-trie. The implementation
// is designed around frequent loads, but offers decent performance for stores
// and deletes as well, especially if the map is larger. Its primary use-case is
// the unique package, but can be used elsewhere as well.
// The zero HashTrieMap is empty and ready to use.
// It must not be copied after first use.
export struct HashTrieMap<K: Comparable, V> {
    inited: atomic::Uint32,
    init_mu: Mutex,
    root: atomic::Pointer<Indirect<K, V>>,
    key_hash: HashFunc,
    val_equal: EqualFunc,
    seed: uintptr,
}

function (mutable ht: &HashTrieMap<K, V>).init() {
    if ht.inited.load() == 0 {
        ht.init_slow()
    }
}

//go:noinline
function (mutable ht: &HashTrieMap<K, V>).init_slow() {
    ht.init_mu.lock()
    defer ht.init_mu.unlock()
    if ht.inited.load() != 0 {
        return
    }
    let m: {K: V} = nil
    let map_type = abi::type_of(m).map_type()
    ht.root.store(new_indirect_node<K, V>(nil))
    ht.key_hash = map_type.hasher
    ht.val_equal = map_type.elem.equal
    ht.seed = runtime_rand() as uintptr
    ht.inited.store(1)
}

type HashFunc = (unsafe::Pointer, uintptr) -> uintptr

type EqualFunc = (unsafe::Pointer, unsafe::Pointer) -> boolean

// HashTrieMap.load returns the value stored in the map for a key, or nil if no
// value is present.
// The ok result indicates whether value was found in the map.
export function (mutable ht: &HashTrieMap<K, V>).load(mutable key: K) -> (V, boolean) {
    ht.init()
    let hash = ht.key_hash(abi::no_escape((&key) as unsafe::Pointer), ht.seed)
    let mutable i = ht.root.load()
    let mutable hash_shift = 8 * goarch::PTR_SIZE
    while hash_shift != 0 {
        hash_shift -= N_CHILDREN_LOG2
        let mutable n = i.children[(hash >> hash_shift) & N_CHILDREN_MASK].load()
        if n == nil {
            return (*(&V::zero()), false)
        }
        if n.is_entry {
            return n.entry().lookup(key)
        }
        i = n.indirect()
    }
    panic("internal/sync.HashTrieMap: ran out of hash bits while iterating")
}

// HashTrieMap.load_or_store returns the existing value for the key if present.
// Otherwise, it stores and returns the given value.
// The loaded result is true if the value was loaded, false if stored.
export function (mutable ht: &HashTrieMap<K, V>).load_or_store(mutable key: K, value: V) -> (V, boolean) {
    ht.init()
    let hash = ht.key_hash(abi::no_escape((&key) as unsafe::Pointer), ht.seed)
    let mutable i: &Indirect<K, V> = nil
    let mutable hash_shift: uint = 0
    let mutable slot: &atomic::Pointer<Node<K, V>> = nil
    let mutable n: &Node<K, V> = nil
    loop {
        i = ht.root.load()
        hash_shift = 8 * goarch::PTR_SIZE
        let mutable have_insert_point = false
        while hash_shift != 0 {
            hash_shift -= N_CHILDREN_LOG2
            slot = &i.children[(hash >> hash_shift) & N_CHILDREN_MASK]
            n = slot.load()
            if n == nil {
                have_insert_point = true
                break
            }
            if n.is_entry {
                {
                    let (v, ok) = n.entry().lookup(key)
                    if ok {
                        return (v, true)
                    }
                }
                have_insert_point = true
                break
            }
            i = n.indirect()
        }
        if not have_insert_point {
            panic("internal/sync.HashTrieMap: ran out of hash bits while iterating")
        }
        i.mu.lock()
        n = slot.load()
        if (n == nil or n.is_entry) and not i.dead.load() {
            break
        }
        i.mu.unlock()
    }
    defer i.mu.unlock()
    let mutable old_entry: &Entry<K, V> = nil
    if n != nil {
        old_entry = n.entry()
        {
            let (v, ok) = old_entry.lookup(key)
            if ok {
                return (v, true)
            }
        }
    }
    let mutable new_entry = new_entry_node(key, value)
    if old_entry == nil {
        slot.store(&new_entry.node)
    } else {
        slot.store(ht.expand(old_entry, new_entry, hash, hash_shift, i))
    }
    return (value, false)
}

// HashTrieMap.expand takes oldEntry and newEntry whose hashes conflict from bit 64 down to hashShift and
// produces a subtree of indirect nodes to hold the two new entries.
function (ht: &HashTrieMap<K, V>).expand(mutable old_entry: &Entry<K, V>, mutable new_entry: &Entry<K, V>, new_hash: uintptr, mutable hash_shift: uint, parent: &Indirect<K, V>) -> &Node<K, V> {
    let old_hash = ht.key_hash((&old_entry.key) as unsafe::Pointer, ht.seed)
    if old_hash == new_hash {
        new_entry.overflow.store(old_entry)
        return &new_entry.node
    }
    let mutable new_indirect = new_indirect_node(parent)
    let mutable top = new_indirect
    loop {
        if hash_shift == 0 {
            panic("internal/sync.HashTrieMap: ran out of hash bits while inserting (incorrect use of unsafe or cgo, or data race?)")
        }
        hash_shift -= N_CHILDREN_LOG2
        let oi = (old_hash >> hash_shift) & N_CHILDREN_MASK
        let ni = (new_hash >> hash_shift) & N_CHILDREN_MASK
        if oi != ni {
            new_indirect.children[oi].store(&old_entry.node)
            new_indirect.children[ni].store(&new_entry.node)
            break
        }
        let mutable next_indirect = new_indirect_node(new_indirect)
        new_indirect.children[oi].store(&next_indirect.node)
        new_indirect = next_indirect
    }
    return &top.node
}

// HashTrieMap.store sets the value for a key.
export function (mutable ht: &HashTrieMap<K, V>).store(key: K, new: V) {
    (_, _) = ht.swap(key, new)
}

// HashTrieMap.swap swaps the value for a key and returns the previous value if any.
// The loaded result reports whether the key was present.
export function (mutable ht: &HashTrieMap<K, V>).swap(mutable key: K, new: V) -> (V, boolean) {
    ht.init()
    let hash = ht.key_hash(abi::no_escape((&key) as unsafe::Pointer), ht.seed)
    let mutable i: &Indirect<K, V> = nil
    let mutable hash_shift: uint = 0
    let mutable slot: &atomic::Pointer<Node<K, V>> = nil
    let mutable n: &Node<K, V> = nil
    loop {
        i = ht.root.load()
        hash_shift = 8 * goarch::PTR_SIZE
        let mutable have_insert_point = false
        while hash_shift != 0 {
            hash_shift -= N_CHILDREN_LOG2
            slot = &i.children[(hash >> hash_shift) & N_CHILDREN_MASK]
            n = slot.load()
            if n == nil or n.is_entry {
                have_insert_point = true
                break
            }
            i = n.indirect()
        }
        if not have_insert_point {
            panic("internal/sync.HashTrieMap: ran out of hash bits while iterating")
        }
        i.mu.lock()
        n = slot.load()
        if (n == nil or n.is_entry) and not i.dead.load() {
            break
        }
        i.mu.unlock()
    }
    defer i.mu.unlock()
    let zero: V = V::zero()
    let mutable old_entry: &Entry<K, V> = nil
    if n != nil {
        old_entry = n.entry()
        let (mutable new_entry, old, swapped) = old_entry.swap(key, new)
        if swapped {
            slot.store(&new_entry.node)
            return (old, true)
        }
    }
    let mutable new_entry = new_entry_node(key, new)
    if old_entry == nil {
        slot.store(&new_entry.node)
    } else {
        slot.store(ht.expand(old_entry, new_entry, hash, hash_shift, i))
    }
    return (zero, false)
}

// HashTrieMap.compare_and_swap swaps the old and new values for key
// if the value stored in the map is equal to old.
// The value type must be of a comparable type, otherwise CompareAndSwap will panic.
export function (mutable ht: &HashTrieMap<K, V>).compare_and_swap(mutable key: K, old: V, new: V) -> boolean {
    let mutable swapped: boolean = false
    ht.init()
    if ht.val_equal == nil {
        panic("called CompareAndSwap when value is not of comparable type")
    }
    let hash = ht.key_hash(abi::no_escape((&key) as unsafe::Pointer), ht.seed)
    let (mutable i, _, mutable slot, mutable n) = ht.find(key, hash, ht.val_equal, old)
    if i != nil {
        defer i.mu.unlock()
    }
    if n == nil {
        return false
    }
    let mutable e: &Entry<K, V> = nil
    (e, swapped) = n.entry().compare_and_swap(key, old, new, ht.val_equal)
    if not swapped {
        return false
    }
    slot.store(&e.node)
    return true
}

// HashTrieMap.load_and_delete deletes the value for a key, returning the previous value if any.
// The loaded result reports whether the key was present.
export function (mutable ht: &HashTrieMap<K, V>).load_and_delete(mutable key: K) -> (V, boolean) {
    let mutable loaded: boolean = false
    ht.init()
    let hash = ht.key_hash(abi::no_escape((&key) as unsafe::Pointer), ht.seed)
    let (mutable i, mutable hash_shift, mutable slot, mutable n) = ht.find(key, hash, nil, *(&V::zero()))
    if n == nil {
        if i != nil {
            i.mu.unlock()
        }
        return (*(&V::zero()), false)
    }
    let mutable v: V = V::zero()
    let mutable e: &Entry<K, V> = nil
    (v, e, loaded) = n.entry().load_and_delete(key)
    if not loaded {
        i.mu.unlock()
        return (*(&V::zero()), false)
    }
    if e != nil {
        slot.store(&e.node)
        i.mu.unlock()
        return (v, true)
    }
    slot.store(nil)
    while i.parent != nil and i.empty() {
        if hash_shift == 8 * goarch::PTR_SIZE {
            panic("internal/sync.HashTrieMap: ran out of hash bits while iterating")
        }
        hash_shift += N_CHILDREN_LOG2
        let mutable parent = i.parent
        parent.mu.lock()
        i.dead.store(true)
        parent.children[(hash >> hash_shift) & N_CHILDREN_MASK].store(nil)
        i.mu.unlock()
        i = parent
    }
    i.mu.unlock()
    return (v, true)
}

// HashTrieMap.delete deletes the value for a key.
export function (mutable ht: &HashTrieMap<K, V>).delete(key: K) {
    (_, _) = ht.load_and_delete(key)
}

// HashTrieMap.compare_and_delete deletes the entry for key if its value is equal to old.
// The value type must be comparable, otherwise this CompareAndDelete will panic.
// If there is no current value for key in the map, CompareAndDelete returns false
// (even if the old value is the nil interface value).
export function (mutable ht: &HashTrieMap<K, V>).compare_and_delete(mutable key: K, old: V) -> boolean {
    let mutable deleted: boolean = false
    ht.init()
    if ht.val_equal == nil {
        panic("called CompareAndDelete when value is not of comparable type")
    }
    let hash = ht.key_hash(abi::no_escape((&key) as unsafe::Pointer), ht.seed)
    let (mutable i, mutable hash_shift, mutable slot, mutable n) = ht.find(key, hash, nil, *(&V::zero()))
    if n == nil {
        if i != nil {
            i.mu.unlock()
        }
        return false
    }
    let mutable e: &Entry<K, V> = nil
    (e, deleted) = n.entry().compare_and_delete(key, old, ht.val_equal)
    if not deleted {
        i.mu.unlock()
        return false
    }
    if e != nil {
        slot.store(&e.node)
        i.mu.unlock()
        return true
    }
    slot.store(nil)
    while i.parent != nil and i.empty() {
        if hash_shift == 8 * goarch::PTR_SIZE {
            panic("internal/sync.HashTrieMap: ran out of hash bits while iterating")
        }
        hash_shift += N_CHILDREN_LOG2
        let mutable parent = i.parent
        parent.mu.lock()
        i.dead.store(true)
        parent.children[(hash >> hash_shift) & N_CHILDREN_MASK].store(nil)
        i.mu.unlock()
        i = parent
    }
    i.mu.unlock()
    return true
}

// HashTrieMap.find searches the tree for a node that contains key (hash must be the hash of key).
// If valEqual != nil, then it will also enforce that the values are equal as well.
// Returns a non-nil node, which will always be an entry, if found.
// If i != nil then i.mu is locked, and it is the caller's responsibility to unlock it.
function (mutable ht: &HashTrieMap<K, V>).find(key: K, hash: uintptr, val_equal: EqualFunc, value: V) -> (&Indirect<K, V>, uint, &atomic::Pointer<Node<K, V>>, &Node<K, V>) {
    let mutable i: &Indirect<K, V> = nil
    let mutable hash_shift: uint = 0
    let mutable slot: &atomic::Pointer<Node<K, V>> = nil
    let mutable n: &Node<K, V> = nil
    loop {
        i = ht.root.load()
        hash_shift = 8 * goarch::PTR_SIZE
        let mutable found = false
        while hash_shift != 0 {
            hash_shift -= N_CHILDREN_LOG2
            slot = &i.children[(hash >> hash_shift) & N_CHILDREN_MASK]
            n = slot.load()
            if n == nil {
                i = nil
                return (i, hash_shift, slot, n)
            }
            if n.is_entry {
                {
                    let (_, ok) = n.entry().lookup_with_value(key, value, val_equal)
                    if not ok {
                        i = nil
                        n = nil
                        return (i, hash_shift, slot, n)
                    }
                }
                found = true
                break
            }
            i = n.indirect()
        }
        if not found {
            panic("internal/sync.HashTrieMap: ran out of hash bits while iterating")
        }
        i.mu.lock()
        n = slot.load()
        if not i.dead.load() and (n == nil or n.is_entry) {
            return (i, hash_shift, slot, n)
        }
        i.mu.unlock()
    }
}

// HashTrieMap.all returns an iterator over each key and value present in the map.
// The iterator does not necessarily correspond to any consistent snapshot of the
// HashTrieMap's contents: no key will be visited more than once, but if the value
// for any key is stored or deleted concurrently (including by yield), the iterator
// may reflect any mapping for that key from any point during iteration. The iterator
// does not block other methods on the receiver; even yield itself may call any
// method on the HashTrieMap.
export function (mutable ht: &HashTrieMap<K, V>).all() -> ((K, V) -> boolean) -> unit {
    ht.init()
    return function(yield: (K, V) -> boolean) {
        ht.iter(ht.root.load(), yield)
    }
}

// HashTrieMap.range calls f sequentially for each key and value present in the map.
// If f returns false, range stops the iteration.
// This exists for compatibility with sync.Map; All should be preferred.
// It provides the same guarantees as sync.Map, and All.
export function (mutable ht: &HashTrieMap<K, V>).range(yield: (K, V) -> boolean) {
    ht.init()
    ht.iter(ht.root.load(), yield)
}

function (mutable ht: &HashTrieMap<K, V>).iter(mutable i: &Indirect<K, V>, yield: (K, V) -> boolean) -> boolean {
    for j in 0..<i.children.length() {
        let mutable n = i.children[j].load()
        if n == nil {
            continue
        }
        if not n.is_entry {
            if not ht.iter(n.indirect(), yield) {
                return false
            }
            continue
        }
        let mutable e = n.entry()
        while e != nil {
            if not yield(e.key, e.value) {
                return false
            }
            e = e.overflow.load()
        }
    }
    return true
}

// HashTrieMap.clear deletes all the entries, resulting in an empty HashTrieMap.
export function (mutable ht: &HashTrieMap<K, V>).clear() {
    ht.init()
    ht.root.store(new_indirect_node<K, V>(nil))
}

// 16 children. This seems to be the sweet spot for
// load performance: any smaller and we lose out on
// 50% or more in CPU performance. Any larger and the
// returns are minuscule (~1% improvement for 32 children).
const N_CHILDREN_LOG2 = 4

const N_CHILDREN = 1 << N_CHILDREN_LOG2

const N_CHILDREN_MASK = N_CHILDREN - 1

// Indirect is an internal node in the hash-trie.
struct Indirect<K: Comparable, V> {
    node: Node<K, V>,
    dead: atomic::Bool,
    mu: Mutex,
    parent: &Indirect<K, V>,
    children: [atomic::Pointer<Node<K, V>>; 16],
}

function (self_recv: &Indirect<K, V>).entry<K: Comparable, V>() -> &Entry<K, V> {
    return self_recv.node.entry()
}

function (self_recv: &Indirect<K, V>).indirect<K: Comparable, V>() -> &Indirect<K, V> {
    return self_recv.node.indirect()
}

function new_indirect_node<K: Comparable, V>(parent: &Indirect<K, V>) -> &Indirect<K, V> {
    return &Indirect<K, V> { node: Node<K, V> { is_entry: false }, parent: parent }
}

function (mutable i: &Indirect<K, V>).empty() -> boolean {
    let mutable nc = 0
    for j in 0..<i.children.length() {
        if i.children[j].load() != nil {
            nc += 1
        }
    }
    return nc == 0
}

// Entry is a leaf node in the hash-trie.
struct Entry<K: Comparable, V> {
    node: Node<K, V>,
    overflow: atomic::Pointer<Entry<K, V>>,
    key: K,
    value: V,
}

function (self_recv: &Entry<K, V>).entry<K: Comparable, V>() -> &Entry<K, V> {
    return self_recv.node.entry()
}

function (self_recv: &Entry<K, V>).indirect<K: Comparable, V>() -> &Indirect<K, V> {
    return self_recv.node.indirect()
}

function new_entry_node<K: Comparable, V>(key: K, value: V) -> &Entry<K, V> {
    return &Entry<K, V> { node: Node<K, V> { is_entry: true }, key: key, value: value }
}

function (mutable e: &Entry<K, V>).lookup(key: K) -> (V, boolean) {
    while e != nil {
        if e.key == key {
            return (e.value, true)
        }
        e = e.overflow.load()
    }
    return (*(&V::zero()), false)
}

function (mutable e: &Entry<K, V>).lookup_with_value(key: K, mutable value: V, val_equal: EqualFunc) -> (V, boolean) {
    while e != nil {
        if e.key == key and (val_equal == nil or val_equal((&e.value) as unsafe::Pointer, abi::no_escape((&value) as unsafe::Pointer))) {
            return (e.value, true)
        }
        e = e.overflow.load()
    }
    return (*(&V::zero()), false)
}

// Entry.swap replaces an entry in the overflow chain if keys compare equal. Returns the new entry chain,
// the old value, and whether or not anything was swapped.
// swap must be called under the mutex of the indirect node which e is a child of.
function (mutable head: &Entry<K, V>).swap(key: K, new: V) -> (&Entry<K, V>, V, boolean) {
    if head.key == key {
        let mutable e = new_entry_node(key, new)
        {
            let chain = head.overflow.load()
            if chain != nil {
                e.overflow.store(chain)
            }
        }
        return (e, head.value, true)
    }
    let mutable i = &head.overflow
    let mutable e = i.load()
    while e != nil {
        if e.key == key {
            let mutable e_new = new_entry_node(key, new)
            e_new.overflow.store(e.overflow.load())
            i.store(e_new)
            return (head, e.value, true)
        }
        i = &e.overflow
        e = e.overflow.load()
    }
    let zero: V = V::zero()
    return (head, zero, false)
}

// Entry.compare_and_swap replaces an entry in the overflow chain if both the key and value compare
// equal. Returns the new entry chain and whether or not anything was swapped.
// compareAndSwap must be called under the mutex of the indirect node which e is a child of.
function (mutable head: &Entry<K, V>).compare_and_swap(key: K, mutable old: V, new: V, val_equal: EqualFunc) -> (&Entry<K, V>, boolean) {
    if head.key == key and val_equal((&head.value) as unsafe::Pointer, abi::no_escape((&old) as unsafe::Pointer)) {
        let mutable e = new_entry_node(key, new)
        {
            let chain = head.overflow.load()
            if chain != nil {
                e.overflow.store(chain)
            }
        }
        return (e, true)
    }
    let mutable i = &head.overflow
    let mutable e = i.load()
    while e != nil {
        if e.key == key and val_equal((&e.value) as unsafe::Pointer, abi::no_escape((&old) as unsafe::Pointer)) {
            let mutable e_new = new_entry_node(key, new)
            e_new.overflow.store(e.overflow.load())
            i.store(e_new)
            return (head, true)
        }
        i = &e.overflow
        e = e.overflow.load()
    }
    return (head, false)
}

// Entry.load_and_delete deletes an entry in the overflow chain by key. Returns the value for the key, the new
// entry chain and whether or not anything was loaded (and deleted).
// loadAndDelete must be called under the mutex of the indirect node which e is a child of.
function (mutable head: &Entry<K, V>).load_and_delete(key: K) -> (V, &Entry<K, V>, boolean) {
    if head.key == key {
        return (head.value, head.overflow.load(), true)
    }
    let mutable i = &head.overflow
    let mutable e = i.load()
    while e != nil {
        if e.key == key {
            i.store(e.overflow.load())
            return (e.value, head, true)
        }
        i = &e.overflow
        e = e.overflow.load()
    }
    return (*(&V::zero()), head, false)
}

// Entry.compare_and_delete deletes an entry in the overflow chain if both the key and value compare
// equal. Returns the new entry chain and whether or not anything was deleted.
// compareAndDelete must be called under the mutex of the indirect node which e is a child of.
function (mutable head: &Entry<K, V>).compare_and_delete(key: K, mutable value: V, val_equal: EqualFunc) -> (&Entry<K, V>, boolean) {
    if head.key == key and val_equal((&head.value) as unsafe::Pointer, abi::no_escape((&value) as unsafe::Pointer)) {
        return (head.overflow.load(), true)
    }
    let mutable i = &head.overflow
    let mutable e = i.load()
    while e != nil {
        if e.key == key and val_equal((&e.value) as unsafe::Pointer, abi::no_escape((&value) as unsafe::Pointer)) {
            i.store(e.overflow.load())
            return (head, true)
        }
        i = &e.overflow
        e = e.overflow.load()
    }
    return (head, false)
}

// Node is the header for a node. It's polymorphic and
// is actually either an entry or an indirect.
struct Node<K: Comparable, V> {
    is_entry: boolean,
}

function (n: &Node<K, V>).entry() -> &Entry<K, V> {
    if not n.is_entry {
        panic("called entry on non-entry node")
    }
    return n as unsafe::Pointer as &Entry<K, V>
}

function (n: &Node<K, V>).indirect() -> &Indirect<K, V> {
    if n.is_entry {
        panic("called indirect on entry node")
    }
    return n as unsafe::Pointer as &Indirect<K, V>
}

// Pull in runtime.rand so that we don't need to take a dependency
// on math/rand/v2.
//go:linkname runtime_rand runtime.rand
extern function runtime_rand() -> uint64
