// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Simple append-only thread-safe hash map for tracing.
// Provides a mapping between variable-length data and a
// unique ID. Subsequent puts of the same data will return
// the same ID. The zero value is ready to use.
//
// Uses a region-based allocation scheme internally, and
// reset clears the whole map.
//
// It avoids doing any high-level Go operations so it's safe
// to use even in sensitive contexts.

// Translated from go1.27.5 src/runtime/tracemap.go
module runtime

import internal.cpu
import internal.goarch
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// TraceMap is a map of a variable-sized array of bytes to a unique ID.
// Because traceMap just operates on raw bytes, this type is used as the
// backing store for both the trace string table and trace stack table,
// the latter of which is just an array of PCs.
// ID 0 is reserved for arrays of bytes of size zero.
struct TraceMap {
    root: atomic::UnsafePointer,
    _cache_line_pad: cpu::CacheLinePad,
    seq: atomic::Uint64,
    _cache_line_pad_1: cpu::CacheLinePad,
    mem: TraceRegionAlloc,
}

// TraceMapNode is an implementation of a lock-free append-only hash-trie
// (a trie of the hash bits).
// Key features:
// - 4-ary trie. Child nodes are indexed by the upper 2 (remaining) bits of the hash.
// For example, top level uses bits [63:62], next level uses [61:60] and so on.
// - New nodes are placed at the first empty level encountered.
// - When the first child is added to a node, the existing value is not moved into a child.
// This means that you must check the key at each level, not just at the leaf.
// - No deletion or rebalancing.
// - Intentionally devolves into a linked list on hash collisions (the hash bits will all
// get shifted out during iteration, and new nodes will just be appended to the 0th child).
struct TraceMapNode {
    _not_in_heap: sys::NotInHeap,
    children: [atomic::UnsafePointer; 4],
    hash: uintptr,
    id: uint64,
    data: [byte],
}

// TraceMap.steal_id steals an ID from the table, ensuring that it will not
// appear in the table anymore.
function (mutable tab: &TraceMap).steal_id() -> uint64 {
    return tab.seq.add(1)
}

// TraceMap.put inserts the data into the table.
// It's always safe for callers to noescape data because put copies its bytes.
// Returns a unique ID for the data and whether this is the first time
// the data has been added to the map.
function (mutable tab: &TraceMap).put(data: unsafe::Pointer, size: uintptr) -> (uint64, boolean) {
    if size == 0 {
        return (0, false)
    }
    let hash = memhash(data, 0, size)
    let mutable new_node: &TraceMapNode = nil
    let mutable m = &tab.root
    let mutable hash_iter = hash
    loop {
        let mutable n = m.load() as &TraceMapNode
        if n == nil {
            if new_node == nil {
                new_node = tab.new_trace_map_node(data, size, hash, tab.seq.add(1))
            }
            if m.compare_and_swap_no_wb(nil, new_node as unsafe::Pointer) {
                return (new_node.id, true)
            }
            n = m.load() as &TraceMapNode
        }
        if n.hash == hash and n.data.length() as uintptr == size {
            if memequal((&n.data[0]) as unsafe::Pointer, data, size) {
                return (n.id, false)
            }
        }
        m = &n.children[hash_iter >> (8 * goarch::PTR_SIZE - 2)]
        hash_iter <<= 2
    }
}

function (mutable tab: &TraceMap).new_trace_map_node(data: unsafe::Pointer, size: uintptr, hash: uintptr, id: uint64) -> &TraceMapNode {
    let sl = NotInHeapSlice { array: tab.mem.alloc(size), len: size as integer, cap: size as integer }
    memmove(sl.array as unsafe::Pointer, data, size)
    let mutable meta = tab.mem.alloc(unsafe::sizeof(TraceMapNode {})) as unsafe::Pointer as &TraceMapNode
    *((&meta.data) as unsafe::Pointer as &NotInHeapSlice) = sl
    meta.id = id
    meta.hash = hash
    return meta
}

// TraceMap.reset drops all allocated memory from the table and resets it.
// The caller must ensure that there are no put operations executing concurrently
// with this function.
function (mutable tab: &TraceMap).reset() {
    tab.root.store(nil)
    tab.seq.store(0)
    tab.mem.drop()
}
