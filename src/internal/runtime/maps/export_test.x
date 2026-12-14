// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/maps/export_test.go
module maps

import internal.abi
import unsafe

export alias CtrlGroup = CtrlGroup_inner

export const DEBUG_LOG = DEBUG_LOG_inner

//go:linkname align_up_pow2 internal/runtime/maps.AlignUpPow2
export let align_up_pow2 = align_up_pow2_inner

export const MAX_TABLE_CAPACITY = MAX_TABLE_CAPACITY_inner

export const MAX_AVG_GROUP_LOAD = MAX_AVG_GROUP_LOAD_inner

// This isn't equivalent to runtime.maxAlloc. It is fine for basic testing but
// we can't properly test hint alloc overflows with this.
const MAX_ALLOC_TEST = 1 << 30

function new_test_map_type<K: Comparable, V>() -> &abi::MapType {
    let m: {K: V} = nil
    let m_typ = abi::type_of(m)
    let mt = m_typ as unsafe::Pointer as &abi::MapType
    return mt
}

export function new_test_map<K: Comparable, V>(hint: uintptr) -> (&Map, &abi::MapType) {
    let mt = new_test_map_type<K, V>()
    return (new_map(mt, hint, nil, MAX_ALLOC_TEST), mt)
}

export function (m: &Map).table_count() -> integer {
    if m.dir_len <= 0 {
        return 0
    }
    return m.dir_len
}

// Total group count, summed across all tables.
export function (mutable m: &Map).group_count() -> uint64 {
    if m.dir_len <= 0 {
        if m.dir_ptr == nil {
            return 0
        }
        return 1
    }
    let mutable n: uint64 = 0
    let mutable last_tab: &Table = nil
    for i in 0..<m.dir_len {
        let t = m.directory_at(i as uintptr)
        if t == last_tab {
            continue
        }
        last_tab = t
        n += t.groups.length_mask + 1
    }
    return n
}

// Return a key from a group containing no empty slots.
// Returns nil if there are no full groups.
// Returns nil if a group is full but contains entirely deleted slots.
// Returns nil if the map is small.
export function (mutable m: &Map).key_from_full_group(mutable typ: &abi::MapType) -> unsafe::Pointer {
    if m.dir_len <= 0 {
        return nil
    }
    let mutable last_tab: &Table = nil
    for i in 0..<m.dir_len {
        let mutable t = m.directory_at(i as uintptr)
        if t == last_tab {
            continue
        }
        last_tab = t
        {
            let mutable i = 0 as uint64
            while i <= t.groups.length_mask {
                let mutable g = t.groups.group(typ, i)
                let match = g.ctrls().match_empty()
                if match != 0 {
                    i += 1
                    continue
                }
                {
                    let mutable j = 0 as uintptr
                    while j < abi::MAP_GROUP_SLOTS {
                        if g.ctrls().get(j) == CTRL_DELETED {
                            j += 1
                            continue
                        }
                        let mutable slot_key = g.key(typ, j)
                        if typ.indirect_key() {
                            slot_key = *(slot_key as &unsafe::Pointer)
                        }
                        return slot_key
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
    return nil
}

// Returns nil if the map is small.
export function (mutable m: &Map).table_for(typ: &abi::MapType, key: unsafe::Pointer) -> &Table {
    if m.dir_len <= 0 {
        return nil
    }
    let hash = typ.hasher(key, m.seed)
    let idx = m.directory_index(hash)
    return m.directory_at(idx)
}

export function (t: &Table).growth_left() -> uint64 {
    return t.growth_left_field as uint64
}

// Returns the start address of the groups array.
export function (t: &Table).groups_start() -> unsafe::Pointer {
    return t.groups.data
}

// Returns the length of the groups array.
export function (t: &Table).groups_length() -> uintptr {
    return (t.groups.length_mask + 1) as uintptr
}
