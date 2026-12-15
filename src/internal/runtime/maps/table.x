// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/runtime/maps/table.x
module maps

import internal.abi
import internal.goexperiment
import internal.runtime.math
import unsafe

// Maximum size of a table before it is split at the directory level.
// TODO: Completely made up value. This should be tuned for performance vs grow
// latency.
// TODO: This should likely be based on byte size, as copying costs will
// dominate grow latency for large objects.
const MAX_TABLE_CAPACITY_inner = 1024

// Table is a Swiss table hash table structure.
// Each table is a complete hash table implementation.
// Map uses one or more tables to store entries. Extendible hashing (hash
// prefix) is used to select the table to use for a specific key. Using
// multiple tables enables incremental growth by growing only one table at a
// time.
struct Table {
    used_field: uint16,
    capacity: uint16,
    growth_left_field: uint16,
    local_depth: uint8,
    index: integer,
    groups: GroupsReference,
}

//x:linkname new_table internal/runtime/maps.newTable
function new_table(typ: &abi::MapType, mutable capacity: uint64, index: integer, local_depth: uint8) -> &Table {
    if capacity < abi::MAP_GROUP_SLOTS {
        capacity = abi::MAP_GROUP_SLOTS
    }
    let mutable t = &Table { index: index, local_depth: local_depth }
    if capacity > MAX_TABLE_CAPACITY_inner {
        panic("initial table capacity too large")
    }
    let (_re_0_0, overflow) = align_up_pow2_inner(capacity)
    capacity = _re_0_0
    if overflow {
        panic("rounded-up capacity overflows uint64")
    }
    t.reset(typ, capacity as uint16)
    return t
}

// Table.reset resets the table with new, empty groups with the specified new total
// capacity.
function (mutable t: &Table).reset(typ: &abi::MapType, capacity: uint16) {
    let group_count = (capacity as uint64) / abi::MAP_GROUP_SLOTS
    t.groups = new_groups(typ, group_count)
    t.capacity = capacity
    t.growth_left_field = t.max_growth_left()
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            let mutable g = t.groups.group(typ, i)
            g.ctrls().set_empty()
            i += 1
        }
    }
}

// Table.max_growth_left is the number of inserts we can do before
// resizing, starting from an empty table.
function (t: &Table).max_growth_left() -> uint16 {
    if t.capacity == 0 {
        panic("table must have positive capacity")
    } else if t.capacity <= abi::MAP_GROUP_SLOTS {
        return t.capacity - 1
    } else {
        if t.capacity > math::MAX_UINT16 / MAX_AVG_GROUP_LOAD_inner {
            panic("overflow")
        }
        return t.capacity * MAX_AVG_GROUP_LOAD_inner / abi::MAP_GROUP_SLOTS
    }
}

export function (t: &Table).used() -> uint64 {
    return t.used_field as uint64
}

// Table.get performs a lookup of the key that key points to. It returns a pointer to
// the element, or false if the key doesn't exist.
export function (mutable t: &Table).get(typ: &abi::MapType, m: &Map, key: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    let hash = typ.hasher(key, m.seed)
    let (_, elem, ok) = t.get_with_key(typ, hash, key)
    return (elem, ok)
}

// Table.get_with_key performs a lookup of key, returning a pointer to the version of
// the key in the map in addition to the element.
// This is relevant when multiple different key values compare equal (e.g.,
// +0.0 and -0.0). When a grow occurs during iteration, iteration perform a
// lookup of keys from the old group in the new group in order to correctly
// expose updated elements. For NeedsKeyUpdate keys, iteration also must return
// the new key value, not the old key value.
// hash must be the hash of the key.
function (mutable t: &Table).get_with_key(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> (unsafe::Pointer, unsafe::Pointer, boolean) {
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    let h2_hash = h2(hash)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let mutable match = g.ctrls().match_h2(h2_hash)
        while match != 0 {
            let i = match.first()
            let mutable slot_key = g.key(typ, i)
            if typ.indirect_key() {
                slot_key = *(slot_key as &unsafe::Pointer)
            }
            if typ.key.equal(key, slot_key) {
                let mutable slot_elem = g.elem(typ, i)
                if typ.indirect_elem() {
                    slot_elem = *(slot_elem as &unsafe::Pointer)
                }
                return (slot_key, slot_elem, true)
            }
            match = match.remove_first()
        }
        match = g.ctrls().match_empty()
        if match != 0 {
            return (nil, nil, false)
        }
        seq = seq.next()
    }
}

function (mutable t: &Table).get_without_key(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    let h2_hash = h2(hash)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let mutable match = g.ctrls().match_h2(h2_hash)
        while match != 0 {
            let i = match.first()
            let mutable slot_key = g.key(typ, i)
            if typ.indirect_key() {
                slot_key = *(slot_key as &unsafe::Pointer)
            }
            if typ.key.equal(key, slot_key) {
                let mutable slot_elem = g.elem(typ, i)
                if typ.indirect_elem() {
                    slot_elem = *(slot_elem as &unsafe::Pointer)
                }
                return (slot_elem, true)
            }
            match = match.remove_first()
        }
        match = g.ctrls().match_empty()
        if match != 0 {
            return (nil, false)
        }
        seq = seq.next()
    }
}

// Table.put_slot returns a pointer to the element slot where an inserted element
// should be written, and ok if it returned a valid slot.
// PutSlot returns ok false if the table was split and the Map needs to find
// the new table.
// hash must be the hash of key.
export function (mutable t: &Table).put_slot(mutable typ: &abi::MapType, mutable m: &Map, hash: uintptr, key: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    let mutable first_deleted_group = GroupReference {}
    let mutable first_deleted_slot: uintptr = 0
    let h2_hash = h2(hash)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let mutable match = g.ctrls().match_h2(h2_hash)
        while match != 0 {
            let i = match.first()
            let mutable slot_key = g.key(typ, i)
            if typ.indirect_key() {
                slot_key = *(slot_key as &unsafe::Pointer)
            }
            if typ.key.equal(key, slot_key) {
                if typ.need_key_update() {
                    typedmemmove(typ.key, slot_key, key)
                }
                let mutable slot_elem = g.elem(typ, i)
                if typ.indirect_elem() {
                    slot_elem = *(slot_elem as &unsafe::Pointer)
                }
                t.check_invariants(typ, m)
                return (slot_elem, true)
            }
            match = match.remove_first()
        }
        match = g.ctrls().match_empty_or_deleted()
        if match == 0 {
            seq = seq.next()
            continue
        }
        let mutable i = match.first()
        if g.ctrls().get(i) == CTRL_DELETED {
            if first_deleted_group.data == nil {
                first_deleted_group = g
                first_deleted_slot = i
            }
            seq = seq.next()
            continue
        }
        if first_deleted_group.data != nil {
            g = first_deleted_group
            i = first_deleted_slot
            t.growth_left_field += 1
        }
        if t.growth_left_field == 0 {
            t.prune_tombstones(typ, m)
        }
        if t.growth_left_field > 0 {
            let mutable slot_key = g.key(typ, i)
            if typ.indirect_key() {
                let kmem = newobject(typ.key)
                *(slot_key as &unsafe::Pointer) = kmem
                slot_key = kmem
            }
            typedmemmove(typ.key, slot_key, key)
            let mutable slot_elem = g.elem(typ, i)
            if typ.indirect_elem() {
                let emem = newobject(typ.elem)
                *(slot_elem as &unsafe::Pointer) = emem
                slot_elem = emem
            }
            g.ctrls().set(i, h2_hash as Ctrl)
            t.growth_left_field -= 1
            t.used_field += 1
            m.used_field += 1
            t.check_invariants(typ, m)
            return (slot_elem, true)
        }
        t.rehash(typ, m)
        return (nil, false)
        seq = seq.next()
    }
}

// Table.unchecked_put_slot inserts an entry known not to be in the table.
// This is used for grow/split where we are making a new table from
// entries in an existing table.
// Decrements growthLeft and increments used.
// Requires that the entry does not exist in the table, and that the table has
// room for another element without rehashing.
// Requires that there are no deleted entries in the table.
// For indirect keys and/or elements, the key and elem pointers can be
// put directly into the map, they do not need to be copied. This
// requires the caller to ensure that the referenced memory never
// changes (by sourcing those pointers from another indirect key/elem
// map).
function (mutable t: &Table).unchecked_put_slot(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer, elem: unsafe::Pointer) {
    if t.growth_left_field == 0 {
        panic("invariant failed: growthLeft is unexpectedly 0")
    }
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let match = g.ctrls().match_empty_or_deleted()
        if match != 0 {
            let i = match.first()
            let slot_key = g.key(typ, i)
            if typ.indirect_key() {
                *(slot_key as &unsafe::Pointer) = key
            } else {
                typedmemmove(typ.key, slot_key, key)
            }
            let slot_elem = g.elem(typ, i)
            if typ.indirect_elem() {
                *(slot_elem as &unsafe::Pointer) = elem
            } else {
                typedmemmove(typ.elem, slot_elem, elem)
            }
            t.growth_left_field -= 1
            t.used_field += 1
            g.ctrls().set(i, h2(hash) as Ctrl)
            return
        }
        seq = seq.next()
    }
}

// Table.unchecked_put_slot_for_assign inserts a new key into the table for map
// assignment and returns the element slot.
// Decrements growthLeft and increments used.
// Requires that the entry does not exist in the table, and that the table has
// room for another element without rehashing.
// Before calling this method, you must ensure that the necessary check has
// been performed in advance.
// For indirect keys, memory is allocated and the key is copied into it.
// For indirect elements, memory is pre-allocated and the slot is returned
// to the caller, who must write the element value into it.
function (mutable t: &Table).unchecked_put_slot_for_assign(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> unsafe::Pointer {
    if t.growth_left_field == 0 {
        panic("invariant failed: growthLeft is unexpectedly 0")
    }
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let match = g.ctrls().match_empty_or_deleted()
        if match != 0 {
            let i = match.first()
            let mutable slot_key = g.key(typ, i)
            if typ.indirect_key() {
                let kmem = newobject(typ.key)
                *(slot_key as &unsafe::Pointer) = kmem
                slot_key = kmem
            }
            typedmemmove(typ.key, slot_key, key)
            let mutable slot_elem = g.elem(typ, i)
            if typ.indirect_elem() {
                let emem = newobject(typ.elem)
                *(slot_elem as &unsafe::Pointer) = emem
                slot_elem = emem
            }
            t.growth_left_field -= 1
            t.used_field += 1
            g.ctrls().set(i, h2(hash) as Ctrl)
            return slot_elem
        }
        seq = seq.next()
    }
}

// Table.delete returns true if it put a tombstone in t.
export function (mutable t: &Table).delete(mutable typ: &abi::MapType, mutable m: &Map, hash: uintptr, key: unsafe::Pointer) -> boolean {
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    let h2_hash = h2(hash)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let mutable match = g.ctrls().match_h2(h2_hash)
        while match != 0 {
            let i = match.first()
            let mutable slot_key = g.key(typ, i)
            let orig_slot_key = slot_key
            if typ.indirect_key() {
                slot_key = *(slot_key as &unsafe::Pointer)
            }
            if typ.key.equal(key, slot_key) {
                t.used_field -= 1
                m.used_field -= 1
                if typ.indirect_key() {
                    *(orig_slot_key as &unsafe::Pointer) = nil
                } else if typ.key.pointers() {
                    typedmemclr(typ.key, slot_key)
                }
                let slot_elem = g.elem(typ, i)
                if typ.indirect_elem() {
                    *(slot_elem as &unsafe::Pointer) = nil
                } else {
                    typedmemclr(typ.elem, slot_elem)
                }
                let mutable tombstone: boolean = false
                if g.ctrls().match_empty() != 0 {
                    g.ctrls().set(i, CTRL_EMPTY)
                    t.growth_left_field += 1
                } else {
                    g.ctrls().set(i, CTRL_DELETED)
                    tombstone = true
                }
                t.check_invariants(typ, m)
                return tombstone
            }
            match = match.remove_first()
        }
        match = g.ctrls().match_empty()
        if match != 0 {
            return false
        }
        seq = seq.next()
    }
}

// Table.prune_tombstones goes through the table and tries to remove
// tombstones that are no longer needed. Best effort.
// Note that it only removes tombstones, it does not move elements.
// Moving elements would do a better job but is infeasbile due to
// iterator semantics.
// Pruning should only succeed if it can remove O(n) tombstones.
// It would be bad if we did O(n) work to find 1 tombstone to remove.
// Then the next insert would spend another O(n) work to find 1 more
// tombstone to remove, etc.
// We really need to remove O(n) tombstones so we can pay for the cost
// of finding them. If we can't, then we need to grow (which is also O(n),
// but guarantees O(n) subsequent inserts can happen in constant time).
function (mutable t: &Table).prune_tombstones(mutable typ: &abi::MapType, m: &Map) {
    if t.tombstones() * 10 < t.capacity {
        return
    }
    let mutable needed: [uint32; (MAX_TABLE_CAPACITY_inner / abi::MAP_GROUP_SLOTS + 31) / 32] = ([uint32; 4])::zero()
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            let mutable g = t.groups.group(typ, i)
            let mutable match = g.ctrls().match_full()
            while match != 0 {
                let j = match.first()
                match = match.remove_first()
                let mutable key = g.key(typ, j)
                if typ.indirect_key() {
                    key = *(key as &unsafe::Pointer)
                }
                if not typ.key.equal(key, key) {
                    continue
                }
                let hash = typ.hasher(key, m.seed)
                {
                    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
                    loop {
                        if seq.offset == i {
                            break
                        }
                        let mutable g = t.groups.group(typ, seq.offset)
                        let m = g.ctrls().match_empty_or_deleted()
                        if m != 0 {
                            needed[seq.offset / 32] |= 1 << (seq.offset % 32)
                        }
                        seq = seq.next()
                    }
                }
            }
            if g.ctrls().match_empty() != 0 {
                needed[i / 32] |= 1 << (i % 32)
            }
            i += 1
        }
    }
    let mutable cnt = 0
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            if (needed[i / 32] >> (i % 32)) & 1 != 0 {
                i += 1
                continue
            }
            let mutable g = t.groups.group(typ, i)
            let m = g.ctrls().match_empty_or_deleted()
            cnt += m.count()
            i += 1
        }
    }
    if cnt * 10 < t.capacity as integer {
        return
    }
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            if (needed[i / 32] >> (i % 32)) & 1 != 0 {
                i += 1
                continue
            }
            let mutable g = t.groups.group(typ, i)
            let mutable m = g.ctrls().match_empty_or_deleted()
            while m != 0 {
                let k = m.first()
                m = m.remove_first()
                g.ctrls().set(k, CTRL_EMPTY)
                t.growth_left_field += 1
            }
            i += 1
        }
    }
}

// Table.tombstones returns the number of deleted (tombstone) entries in the table. A
// tombstone is a slot that has been deleted but is still considered occupied
// so as not to violate the probing invariant.
function (t: &Table).tombstones() -> uint16 {
    return t.capacity * MAX_AVG_GROUP_LOAD_inner / abi::MAP_GROUP_SLOTS - t.used_field - t.growth_left_field
}

// Table.clear deletes all entries from the table resulting in an empty table.
export function (mutable t: &Table).clear(typ: &abi::MapType) {
    let mgl = t.max_growth_left()
    if t.used_field == 0 and t.growth_left_field == mgl {
        return
    }
    let mutable full_test = (t.used_field as uint64) * 4 <= t.groups.length_mask
    if goexperiment::MAP_SPLIT_GROUP {
        if typ.key_stride + typ.elem_stride > 32 {
            full_test = true
        }
    } else {
        if typ.key_stride > 32 {
            full_test = true
        }
    }
    if full_test {
        {
            let mutable i = 0 as uint64
            while i <= t.groups.length_mask {
                let mutable g = t.groups.group(typ, i)
                if g.ctrls().any_full() {
                    typedmemclr(typ.group, g.data)
                }
                g.ctrls().set_empty()
                i += 1
            }
        }
    } else {
        {
            let mutable i = 0 as uint64
            while i <= t.groups.length_mask {
                let mutable g = t.groups.group(typ, i)
                typedmemclr(typ.group, g.data)
                g.ctrls().set_empty()
                i += 1
            }
        }
    }
    t.used_field = 0
    t.growth_left_field = mgl
}

export struct Iter {
    key_field: unsafe::Pointer,
    elem_field: unsafe::Pointer,
    typ: &abi::MapType,
    m: &Map,
    entry_offset: uint64,
    dir_offset: uint64,
    clear_seq: uint64,
    global_depth: uint8,
    dir_idx: integer,
    tab: &Table,
    group: GroupReference,
    entry_idx: uint64,
}

// Iter.init initializes Iter for iteration.
export function (mutable it: &Iter).init(typ: &abi::MapType, m: &Map) {
    it.typ = typ
    if m == nil or m.used_field == 0 {
        return
    }
    let mutable dir_idx = 0
    let mutable group_small = GroupReference {}
    if m.dir_len <= 0 {
        dir_idx = -1
        group_small.data = m.dir_ptr
    }
    it.m = m
    it.entry_offset = rand()
    it.dir_offset = rand()
    it.global_depth = m.global_depth
    it.dir_idx = dir_idx
    it.group = group_small
    it.clear_seq = m.clear_seq
}

export function (it: &Iter).initialized() -> boolean {
    return it.typ != nil
}

// Iter.map returns the map this iterator is iterating over.
export function (it: &Iter).map() -> &Map {
    return it.m
}

// Iter.key returns a pointer to the current key. nil indicates end of iteration.
// Must not be called prior to Next.
export function (it: &Iter).key() -> unsafe::Pointer {
    return it.key_field
}

// Iter.elem returns a pointer to the current element. nil indicates end of
// iteration.
// Must not be called prior to Next.
export function (it: &Iter).elem() -> unsafe::Pointer {
    return it.elem_field
}

function (mutable it: &Iter).next_dir_idx() {
    let entries = 1 << (it.m.global_depth - it.tab.local_depth)
    it.dir_idx += entries
    it.tab = nil
    it.group = GroupReference {}
    it.entry_idx = 0
}

// Return the appropriate key/elem for key at slotIdx index within it.group, if
// any.
function (mutable it: &Iter).grown_key_elem(key: unsafe::Pointer, slot_idx: uintptr) -> (unsafe::Pointer, unsafe::Pointer, boolean) {
    let (new_key, new_elem, ok) = it.m.get_with_key(it.typ, key)
    if not ok {
        if it.clear_seq == it.m.clear_seq and not it.typ.key.equal(key, key) {
            let mutable elem = it.group.elem(it.typ, slot_idx)
            if it.typ.indirect_elem() {
                elem = *(elem as &unsafe::Pointer)
            }
            return (key, elem, true)
        }
        return (nil, nil, false)
    }
    return (new_key, new_elem, true)
}

// Iter.next proceeds to the next element in iteration, which can be accessed via
// the Key and Elem methods.
// The table can be mutated during iteration, though there is no guarantee that
// the mutations will be visible to the iteration.
// Init must be called prior to Next.
export function (mutable it: &Iter).next() {
    if it.m == nil {
        it.key_field = nil
        it.elem_field = nil
        return
    }
    if it.m.writing != 0 {
        fatal("concurrent map iteration and map write")
        return
    }
    if it.dir_idx < 0 {
        while it.entry_idx < abi::MAP_GROUP_SLOTS {
            let k = ((it.entry_idx + it.entry_offset) as uintptr) % abi::MAP_GROUP_SLOTS
            if it.group.ctrls().get(k) & CTRL_EMPTY == CTRL_EMPTY {
                it.entry_idx += 1
                continue
            }
            let mutable key = it.group.key(it.typ, k)
            if it.typ.indirect_key() {
                key = *(key as &unsafe::Pointer)
            }
            let grown = it.m.dir_len > 0
            let mutable elem: unsafe::Pointer = nil
            if grown {
                let mutable ok: boolean = false
                let (new_key, new_elem, _re_1_2) = it.m.get_with_key(it.typ, key)
                ok = _re_1_2
                if not ok {
                    if it.clear_seq == it.m.clear_seq and not it.typ.key.equal(key, key) {
                        elem = it.group.elem(it.typ, k)
                        if it.typ.indirect_elem() {
                            elem = *(elem as &unsafe::Pointer)
                        }
                    } else {
                        it.entry_idx += 1
                        continue
                    }
                } else {
                    key = new_key
                    elem = new_elem
                }
            } else {
                elem = it.group.elem(it.typ, k)
                if it.typ.indirect_elem() {
                    elem = *(elem as &unsafe::Pointer)
                }
            }
            it.entry_idx += 1
            it.key_field = key
            it.elem_field = elem
            return
            it.entry_idx += 1
        }
        it.key_field = nil
        it.elem_field = nil
        return
    }
    if it.global_depth != it.m.global_depth {
        let orders = it.m.global_depth - it.global_depth
        it.dir_idx <<= orders
        it.dir_offset <<= orders
        it.global_depth = it.m.global_depth
    }
    while it.dir_idx < it.m.dir_len {
        if it.tab == nil {
            let mutable dir_idx = (((it.dir_idx as uint64) + it.dir_offset) & ((it.m.dir_len - 1) as uint64)) as integer
            let new_tab = it.m.directory_at(dir_idx as uintptr)
            if new_tab.index != dir_idx {
                let diff = dir_idx - new_tab.index
                it.dir_offset -= diff as uint64
                dir_idx = new_tab.index
            }
            it.tab = new_tab
        }
        let entry_mask = (it.tab.capacity as uint64) - 1
        if it.entry_idx > entry_mask {
            it.next_dir_idx()
            continue
        }
        let entry_idx = (it.entry_idx + it.entry_offset) & entry_mask
        let slot_idx = (entry_idx & (abi::MAP_GROUP_SLOTS - 1)) as uintptr
        if slot_idx == 0 or it.group.data == nil {
            let group_idx = entry_idx >> abi::MAP_GROUP_SLOTS_BITS
            it.group = it.tab.groups.group(it.typ, group_idx)
        }
        if it.group.ctrls().get(slot_idx) & CTRL_EMPTY == 0 {
            let mutable key = it.group.key(it.typ, slot_idx)
            if it.typ.indirect_key() {
                key = *(key as &unsafe::Pointer)
            }
            let grown = it.tab.index == -1
            let mutable elem: unsafe::Pointer = nil
            if grown {
                let (new_key, new_elem, ok) = it.grown_key_elem(key, slot_idx)
                if not ok {
                    jump 'next
                } else {
                    key = new_key
                    elem = new_elem
                }
            } else {
                elem = it.group.elem(it.typ, slot_idx)
                if it.typ.indirect_elem() {
                    elem = *(elem as &unsafe::Pointer)
                }
            }
            it.entry_idx += 1
            it.key_field = key
            it.elem_field = elem
            return
        }
        label 'next:
        it.entry_idx += 1
        let mutable group_match: Bitset = 0
        while it.entry_idx <= entry_mask {
            let mutable entry_idx = (it.entry_idx + it.entry_offset) & entry_mask
            let mutable slot_idx = (entry_idx & (abi::MAP_GROUP_SLOTS - 1)) as uintptr
            if slot_idx == 0 or it.group.data == nil {
                let group_idx = entry_idx >> abi::MAP_GROUP_SLOTS_BITS
                it.group = it.tab.groups.group(it.typ, group_idx)
            }
            if group_match == 0 {
                group_match = it.group.ctrls().match_full()
                if slot_idx != 0 {
                    group_match = group_match.remove_below(slot_idx)
                }
                if group_match == 0 {
                    it.entry_idx += abi::MAP_GROUP_SLOTS - (slot_idx as uint64)
                    continue
                }
                let i = group_match.first()
                it.entry_idx += (i - slot_idx) as uint64
                if it.entry_idx > entry_mask {
                    continue
                }
                entry_idx += (i - slot_idx) as uint64
                slot_idx = i
            }
            let mutable key = it.group.key(it.typ, slot_idx)
            if it.typ.indirect_key() {
                key = *(key as &unsafe::Pointer)
            }
            let grown = it.tab.index == -1
            let mutable elem: unsafe::Pointer = nil
            if grown {
                let (new_key, new_elem, ok) = it.grown_key_elem(key, slot_idx)
                if not ok {
                    group_match = group_match.remove_first()
                    if group_match == 0 {
                        it.entry_idx += abi::MAP_GROUP_SLOTS - (slot_idx as uint64)
                        continue
                    }
                    let i = group_match.first()
                    it.entry_idx += (i - slot_idx) as uint64
                    continue
                } else {
                    key = new_key
                    elem = new_elem
                }
            } else {
                elem = it.group.elem(it.typ, slot_idx)
                if it.typ.indirect_elem() {
                    elem = *(elem as &unsafe::Pointer)
                }
            }
            group_match = group_match.remove_first()
            if group_match == 0 {
                it.entry_idx += abi::MAP_GROUP_SLOTS - (slot_idx as uint64)
            } else {
                let i = group_match.first()
                it.entry_idx += (i - slot_idx) as uint64
            }
            it.key_field = key
            it.elem_field = elem
            return
        }
        it.next_dir_idx()
    }
    it.key_field = nil
    it.elem_field = nil
    return
}

// Replaces the table with one larger table or two split tables to fit more
// entries. Since the table is replaced, t is now stale and should not be
// modified.
function (mutable t: &Table).rehash(typ: &abi::MapType, m: &Map) {
    let new_capacity = 2 * t.capacity
    if new_capacity <= MAX_TABLE_CAPACITY_inner {
        t.grow(typ, m, new_capacity)
        return
    }
    t.split(typ, m)
}

//x:linkname local_depth_mask internal/runtime/maps.localDepthMask
// Bitmask for the last selection bit at this depth.
function local_depth_mask(local_depth: uint8) -> uintptr {
    if not USE64_BIT_HASH {
        return (1 as uintptr) << (32 - local_depth)
    }
    return (1 as uintptr) << (64 - local_depth)
}

// Table.split the table into two, installing the new tables in the map directory.
function (mutable t: &Table).split(mutable typ: &abi::MapType, mutable m: &Map) {
    let mutable local_depth = t.local_depth
    local_depth += 1
    let left = new_table(typ, MAX_TABLE_CAPACITY_inner, -1, local_depth)
    let right = new_table(typ, MAX_TABLE_CAPACITY_inner, -1, local_depth)
    let mask = local_depth_mask(local_depth)
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            let mutable g = t.groups.group(typ, i)
            {
                let mutable j = 0 as uintptr
                while j < abi::MAP_GROUP_SLOTS {
                    if g.ctrls().get(j) & CTRL_EMPTY == CTRL_EMPTY {
                        j += 1
                        continue
                    }
                    let mutable key = g.key(typ, j)
                    if typ.indirect_key() {
                        key = *(key as &unsafe::Pointer)
                    }
                    let mutable elem = g.elem(typ, j)
                    if typ.indirect_elem() {
                        elem = *(elem as &unsafe::Pointer)
                    }
                    let hash = typ.hasher(key, m.seed)
                    let mutable new_table_1: &Table = nil
                    if hash & mask == 0 {
                        new_table_1 = left
                    } else {
                        new_table_1 = right
                    }
                    new_table_1.unchecked_put_slot(typ, hash, key, elem)
                    j += 1
                }
            }
            i += 1
        }
    }
    m.install_table_split(t, left, right)
    t.index = -1
}

// Table.grow the capacity of the table by allocating a new table with a bigger array
// and uncheckedPutting each element of the table into the new table (we know
// that no insertion here will Put an already-present value), and discard the
// old table.
function (mutable t: &Table).grow(mutable typ: &abi::MapType, mutable m: &Map, new_capacity: uint16) {
    let mutable new_table_1 = new_table(typ, new_capacity as uint64, t.index, t.local_depth)
    if t.capacity > 0 {
        {
            let mutable i = 0 as uint64
            while i <= t.groups.length_mask {
                let mutable g = t.groups.group(typ, i)
                {
                    let mutable j = 0 as uintptr
                    while j < abi::MAP_GROUP_SLOTS {
                        if g.ctrls().get(j) & CTRL_EMPTY == CTRL_EMPTY {
                            j += 1
                            continue
                        }
                        let mutable key = g.key(typ, j)
                        if typ.indirect_key() {
                            key = *(key as &unsafe::Pointer)
                        }
                        let mutable elem = g.elem(typ, j)
                        if typ.indirect_elem() {
                            elem = *(elem as &unsafe::Pointer)
                        }
                        let hash = typ.hasher(key, m.seed)
                        new_table_1.unchecked_put_slot(typ, hash, key, elem)
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
    new_table_1.check_invariants(typ, m)
    m.replace_table(new_table_1)
    t.index = -1
}

// ProbeSeq maintains the state for a probe sequence that iterates through the
// groups in a table. The sequence is a triangular progression of the form
// hash, hash + 1, hash + 1 + 2, hash + 1 + 2 + 3, ..., modulo mask + 1.
// The i-th term of the sequence is
// p(i) := hash + (i^2 + i)/2 (mod mask+1)
// The sequence effectively outputs the indexes of *groups*. The group
// machinery allows us to check an entire group with minimal branching.
// It turns out that this probe sequence visits every group exactly once if
// the number of groups is a power of two, since (i^2+i)/2 is a bijection in
// Z/(2^m). See https://en.wikipedia.org/wiki/Quadratic_probing
struct ProbeSeq {
    mask: uint64,
    offset: uint64,
    index: uint64,
}

//x:linkname make_probe_seq internal/runtime/maps.makeProbeSeq
function make_probe_seq(hash: uintptr, mask: uint64) -> ProbeSeq {
    return ProbeSeq { mask: mask, offset: (hash as uint64) & mask, index: 0 }
}

function (mutable s: ProbeSeq).next() -> ProbeSeq {
    s.index += 1
    s.offset = (s.offset + s.index) & s.mask
    return s
}

function (mutable t: &Table).clone(typ: &abi::MapType) -> &Table {
    let mutable t2 = &Table {}
    *t2 = *t
    t = t2
    let mutable old_groups = t.groups
    let mutable new_groups_1 = new_groups(typ, old_groups.length_mask + 1)
    {
        let mutable i = 0 as uint64
        while i <= old_groups.length_mask {
            let old_group = old_groups.group(typ, i)
            let new_group = new_groups_1.group(typ, i)
            clone_group(typ, new_group, old_group)
            i += 1
        }
    }
    t.groups = new_groups_1
    return t
}
