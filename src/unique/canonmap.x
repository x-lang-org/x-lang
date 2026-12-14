// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unique/canonmap.go
module unique

import internal.abi
import internal.goarch
import runtime
import sync
import sync.atomic
import unsafe
import weak

// CanonMap is a map of T -> *T. The map controls the creation
// of a canonical *T, and elements of the map are automatically
// deleted when the canonical *T is no longer referenced.
struct CanonMap<T: Comparable> {
    root: atomic::Pointer<Indirect<T>>,
    hash: (unsafe::Pointer, uintptr) -> uintptr,
    seed: uintptr,
}

function new_canon_map<T: Comparable>() -> &CanonMap<T> {
    let mutable cm = &CanonMap<T> {}
    cm.root.store(new_indirect_node<T>(nil))
    let m: {T: struct {}} = nil
    let map_type = abi::type_of(m).map_type()
    cm.hash = map_type.hasher
    cm.seed = runtime_rand() as uintptr
    return cm
}

export function (mutable m: &CanonMap<T>).load(mutable key: T) -> &T {
    let hash = m.hash(abi::no_escape((&key) as unsafe::Pointer), m.seed)
    let mutable i = m.root.load()
    let mutable hash_shift = 8 * goarch::PTR_SIZE
    while hash_shift != 0 {
        hash_shift -= N_CHILDREN_LOG2
        let mutable n = i.children[(hash >> hash_shift) & N_CHILDREN_MASK].load()
        if n == nil {
            return nil
        }
        if n.is_entry {
            let (v, _) = n.entry().lookup(key)
            return v
        }
        i = n.indirect()
    }
    panic("unique.canonMap: ran out of hash bits while iterating")
}

export function (mutable m: &CanonMap<T>).load_or_store(mutable key: T) -> &T {
    let hash = m.hash(abi::no_escape((&key) as unsafe::Pointer), m.seed)
    let mutable i: &Indirect<T> = nil
    let mutable hash_shift: uint = 0
    let mutable slot: &atomic::Pointer<Node<T>> = nil
    let mutable n: &Node<T> = nil
    loop {
        i = m.root.load()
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
                    let (v, _) = n.entry().lookup(key)
                    if v != nil {
                        return v
                    }
                }
                have_insert_point = true
                break
            }
            i = n.indirect()
        }
        if not have_insert_point {
            panic("unique.canonMap: ran out of hash bits while iterating")
        }
        i.mu.lock()
        n = slot.load()
        if (n == nil or n.is_entry) and not i.dead.load() {
            break
        }
        i.mu.unlock()
    }
    defer i.mu.unlock()
    let mutable old_entry: &Entry<T> = nil
    if n != nil {
        old_entry = n.entry()
        {
            let (v, _) = old_entry.lookup(key)
            if v != nil {
                return v
            }
        }
    }
    let (mutable new_entry, canon, wp) = new_entry_node(key, hash)
    old_entry = old_entry.prune()
    if old_entry == nil {
        slot.store(&new_entry.node)
    } else {
        slot.store(m.expand(old_entry, new_entry, hash, hash_shift, i))
    }
    runtime::add_cleanup(canon, function(_: struct {}) {
        m.cleanup(hash, wp)
    }, struct {})
    return canon
}

// CanonMap.expand takes oldEntry and newEntry whose hashes conflict from bit 64 down to hashShift and
// produces a subtree of indirect nodes to hold the two new entries. newHash is the hash of
// the value in the new entry.
function (m: &CanonMap<T>).expand(mutable old_entry: &Entry<T>, mutable new_entry: &Entry<T>, new_hash: uintptr, mutable hash_shift: uint, parent: &Indirect<T>) -> &Node<T> {
    let old_hash = old_entry.hash
    if old_hash == new_hash {
        new_entry.overflow.store(old_entry)
        return &new_entry.node
    }
    let mutable new_indirect = new_indirect_node(parent)
    let mutable top = new_indirect
    loop {
        if hash_shift == 0 {
            panic("unique.canonMap: ran out of hash bits while inserting")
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

// CanonMap.cleanup deletes the entry corresponding to wp in the canon map, if it's
// still in the map. wp must have a Value method that returns nil by the
// time this function is called. hash must be the hash of the value that
// wp once pointed to (that is, the hash of *wp.Value()).
function (mutable m: &CanonMap<T>).cleanup(hash: uintptr, wp: weak::Pointer<T>) {
    let mutable i: &Indirect<T> = nil
    let mutable hash_shift: uint = 0
    let mutable slot: &atomic::Pointer<Node<T>> = nil
    let mutable n: &Node<T> = nil
    loop {
        i = m.root.load()
        hash_shift = 8 * goarch::PTR_SIZE
        let mutable have_entry = false
        while hash_shift != 0 {
            hash_shift -= N_CHILDREN_LOG2
            slot = &i.children[(hash >> hash_shift) & N_CHILDREN_MASK]
            n = slot.load()
            if n == nil {
                return
            }
            if n.is_entry {
                if not n.entry().has_weak_pointer(wp) {
                    return
                }
                have_entry = true
                break
            }
            i = n.indirect()
        }
        if not have_entry {
            panic("unique.canonMap: ran out of hash bits while iterating")
        }
        i.mu.lock()
        n = slot.load()
        if n != nil and n.is_entry {
            let mutable new_entry = n.entry().prune()
            if new_entry == nil {
                slot.store(nil)
            } else {
                slot.store(&new_entry.node)
            }
            while i.parent != nil and i.empty() {
                if hash_shift == 8 * goarch::PTR_SIZE {
                    panic("unique.canonMap: ran out of hash bits while iterating")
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
            return
        }
        i.mu.unlock()
    }
}

// Node is the header for a node. It's polymorphic and
// is actually either an entry or an indirect.
struct Node<T: Comparable> {
    is_entry: boolean,
}

function (n: &Node<T>).entry() -> &Entry<T> {
    if not n.is_entry {
        panic("called entry on non-entry node")
    }
    return n as unsafe::Pointer as &Entry<T>
}

function (n: &Node<T>).indirect() -> &Indirect<T> {
    if n.is_entry {
        panic("called indirect on entry node")
    }
    return n as unsafe::Pointer as &Indirect<T>
}

// 16 children. This seems to be the sweet spot for
// load performance: any smaller and we lose out on
// 50% or more in CPU performance. Any larger and the
// returns are minuscule (~1% improvement for 32 children).
const N_CHILDREN_LOG2 = 4

const N_CHILDREN = 1 << N_CHILDREN_LOG2

const N_CHILDREN_MASK = N_CHILDREN - 1

// Indirect is an internal node in the hash-trie.
struct Indirect<T: Comparable> {
    node: Node<T>,
    dead: atomic::Bool,
    parent: &Indirect<T>,
    mu: sync::Mutex,
    children: [atomic::Pointer<Node<T>>; 16],
}

function (self_recv: &Indirect<T>).entry<T: Comparable>() -> &Entry<T> {
    return self_recv.node.entry()
}

function (self_recv: &Indirect<T>).indirect<T: Comparable>() -> &Indirect<T> {
    return self_recv.node.indirect()
}

function new_indirect_node<T: Comparable>(parent: &Indirect<T>) -> &Indirect<T> {
    return &Indirect<T> { node: Node<T> { is_entry: false }, parent: parent }
}

function (mutable i: &Indirect<T>).empty() -> boolean {
    for j in 0..<i.children.length() {
        if i.children[j].load() != nil {
            return false
        }
    }
    return true
}

// Entry is a leaf node in the hash-trie.
struct Entry<T: Comparable> {
    node: Node<T>,
    overflow: atomic::Pointer<Entry<T>>,
    key: weak::Pointer<T>,
    hash: uintptr,
}

function (self_recv: &Entry<T>).entry<T: Comparable>() -> &Entry<T> {
    return self_recv.node.entry()
}

function (self_recv: &Entry<T>).indirect<T: Comparable>() -> &Indirect<T> {
    return self_recv.node.indirect()
}

function new_entry_node<T: Comparable>(key: T, hash: uintptr) -> (&Entry<T>, &T, weak::Pointer<T>) {
    let mutable k = &T::zero()
    *k = key
    let wp = weak::make(k)
    return (&Entry<T> { node: Node<T> { is_entry: true }, key: wp, hash: hash }, k, wp)
}

// Entry.lookup finds the entry in the overflow chain that has the provided key.
// Returns the key's canonical pointer and the weak pointer for that canonical pointer.
function (mutable e: &Entry<T>).lookup(key: T) -> (&T, weak::Pointer<T>) {
    while e != nil {
        let s = e.key.value()
        if s != nil and *s == key {
            return (s, e.key)
        }
        e = e.overflow.load()
    }
    return (nil, weak::Pointer<T> {})
}

// Entry.has_weak_pointer returns true if the provided weak pointer can be found in the overflow chain.
function (mutable e: &Entry<T>).has_weak_pointer(wp: weak::Pointer<T>) -> boolean {
    while e != nil {
        if e.key == wp {
            return true
        }
        e = e.overflow.load()
    }
    return false
}

// Entry.prune removes all entries in the overflow chain whose keys are nil.
// The caller must hold the lock on e's parent node.
function (mutable e: &Entry<T>).prune() -> &Entry<T> {
    while e != nil {
        if e.key.value() != nil {
            break
        }
        e = e.overflow.load()
    }
    if e == nil {
        return nil
    }
    let new_head = e
    let mutable i = &e.overflow
    e = i.load()
    while e != nil {
        if e.key.value() != nil {
            i = &e.overflow
        } else {
            i.store(e.overflow.load())
        }
        e = e.overflow.load()
    }
    return new_head
}

// Pull in runtime.rand so that we don't need to take a dependency
// on math/rand/v2.
//go:linkname runtime_rand runtime.rand
extern function runtime_rand() -> uint64
