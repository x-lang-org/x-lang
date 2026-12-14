// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package maps implements Go's builtin map type.

// Translated from go1.27.5 src/internal/runtime/maps/map.go
module maps

import internal.abi
import internal.goarch
import internal.runtime.math
import internal.runtime.sys
import unsafe

// Extracts the H1 portion of a hash: the 57 upper bits.
// TODO(prattmic): what about 32-bit systems?
function h1(h: uintptr) -> uintptr {
    return h >> 7
}

// Extracts the H2 portion of a hash: the 7 bits not used for h1.
// These are used as an occupied control byte.
function h2(h: uintptr) -> uintptr {
    return h & 0x7f
}

// Note: changes here must be reflected in cmd/compile/internal/reflectdata/map.go:MapType.
export struct Map {
    used_field: uint64,
    seed: uintptr,
    dir_ptr: unsafe::Pointer,
    dir_len: integer,
    global_depth: uint8,
    global_shift: uint8,
    writing: uint8,
    tombstone_possible: boolean,
    clear_seq: uint64,
}

// Use 64-bit hash on 64-bit systems, except on Wasm, where we use
// 32-bit hash (see runtime/hash32.go).
export const USE64_BIT_HASH = goarch::PTR_SIZE == 8 and goarch::IS_WASM == 0

//go:linkname depth_to_shift internal/runtime/maps.depthToShift
function depth_to_shift(depth: uint8) -> uint8 {
    if not USE64_BIT_HASH {
        return 32 - depth
    }
    return 64 - depth
}

//go:linkname new_map internal/runtime/maps.NewMap
// If m is non-nil, it should be used rather than allocating.
// maxAlloc should be runtime.maxAlloc.
// TODO(prattmic): Put maxAlloc somewhere accessible.
export function new_map(mt: &abi::MapType, hint: uintptr, mutable m: &Map, max_alloc: uintptr) -> &Map {
    if m == nil {
        m = &Map {}
    }
    m.seed = rand() as uintptr
    if hint <= abi::MAP_GROUP_SLOTS {
        return m
    }
    let target_capacity = hint * abi::MAP_GROUP_SLOTS / MAX_AVG_GROUP_LOAD
    if target_capacity < hint {
        return m
    }
    let mutable dir_size = ((target_capacity as uint64) + MAX_TABLE_CAPACITY - 1) / MAX_TABLE_CAPACITY
    let mutable overflow: boolean = false
    (dir_size, overflow) = align_up_pow2(dir_size)
    if overflow or dir_size > math::MAX_UINTPTR as uint64 {
        return m
    }
    let mutable groups: uintptr = 0
    (groups, overflow) = math::mul_uintptr(dir_size as uintptr, MAX_TABLE_CAPACITY)
    if overflow {
        return m
    } else {
        let (mem, overflow) = math::mul_uintptr(groups, mt.group_size)
        if overflow or mem > max_alloc {
            return m
        }
    }
    m.global_depth = sys::trailing_zeros64(dir_size) as uint8
    m.global_shift = depth_to_shift(m.global_depth)
    let mutable directory = ([&Table])::with_length(dir_size)
    for i in 0..<directory.length() {
        directory[i] = new_table(mt, (target_capacity as uint64) / dir_size, i, m.global_depth)
    }
    m.dir_ptr = (&directory[0]) as unsafe::Pointer
    m.dir_len = directory.length()
    return m
}

//go:linkname new_empty_map internal/runtime/maps.NewEmptyMap
export function new_empty_map() -> &Map {
    let mutable m = &Map {}
    m.seed = rand() as uintptr
    return m
}

function (m: &Map).directory_index(hash: uintptr) -> uintptr {
    if m.dir_len == 1 {
        return 0
    }
    return hash >> (m.global_shift & 63)
}

function (m: &Map).directory_at(i: uintptr) -> &Table {
    return *(((m.dir_ptr as uintptr) + goarch::PTR_SIZE * i) as unsafe::Pointer as &&Table)
}

function (m: &Map).directory_set(i: uintptr, nt: &Table) {
    *(((m.dir_ptr as uintptr) + goarch::PTR_SIZE * i) as unsafe::Pointer as &&Table) = nt
}

function (mutable m: &Map).replace_table(nt: &Table) {
    let entries = 1 << (m.global_depth - nt.local_depth)
    {
        let mutable i = 0
        while i < entries {
            m.directory_set((nt.index + i) as uintptr, nt)
            i += 1
        }
    }
}

function (mutable m: &Map).install_table_split(old: &Table, mutable left: &Table, mutable right: &Table) {
    if old.local_depth == m.global_depth {
        let mutable new_dir = ([&Table])::with_length(m.dir_len * 2)
        for i in 0..<m.dir_len {
            let mutable t = m.directory_at(i as uintptr)
            new_dir[2 * i] = t
            new_dir[2 * i + 1] = t
            if t.index == i {
                t.index = 2 * i
            }
        }
        m.global_depth += 1
        m.global_shift -= 1
        m.dir_ptr = (&new_dir[0]) as unsafe::Pointer
        m.dir_len = new_dir.length()
    }
    left.index = old.index
    m.replace_table(left)
    let entries = 1 << (m.global_depth - left.local_depth)
    right.index = left.index + entries
    m.replace_table(right)
}

export function (m: &Map).used() -> uint64 {
    return m.used_field
}

// Map.get performs a lookup of the key that key points to. It returns a pointer to
// the element, or false if the key doesn't exist.
export function (mutable m: &Map).get(typ: &abi::MapType, key: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    return m.get_without_key(typ, key)
}

function (mutable m: &Map).get_with_key(typ: &abi::MapType, key: unsafe::Pointer) -> (unsafe::Pointer, unsafe::Pointer, boolean) {
    if m.used() == 0 {
        return (nil, nil, false)
    }
    if m.writing != 0 {
        fatal("concurrent map read and map write")
    }
    let hash = typ.hasher(key, m.seed)
    if m.dir_len == 0 {
        return m.get_with_key_small(typ, hash, key)
    }
    let idx = m.directory_index(hash)
    return m.directory_at(idx).get_with_key(typ, hash, key)
}

function (mutable m: &Map).get_without_key(typ: &abi::MapType, key: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    if m.used() == 0 {
        return (nil, false)
    }
    if m.writing != 0 {
        fatal("concurrent map read and map write")
    }
    let hash = typ.hasher(key, m.seed)
    if m.dir_len == 0 {
        let (_, elem, ok) = m.get_with_key_small(typ, hash, key)
        return (elem, ok)
    }
    let idx = m.directory_index(hash)
    return m.directory_at(idx).get_without_key(typ, hash, key)
}

function (m: &Map).get_with_key_small(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> (unsafe::Pointer, unsafe::Pointer, boolean) {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable match = g.ctrls().match_h2(h2(hash))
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
    return (nil, nil, false)
}

export function (mutable m: &Map).put(typ: &abi::MapType, key: unsafe::Pointer, elem: unsafe::Pointer) {
    let slot_elem = m.put_slot(typ, key)
    typedmemmove(typ.elem, slot_elem, elem)
}

// Map.put_slot returns a pointer to the element slot where an inserted element
// should be written.
// PutSlot never returns nil.
export function (mutable m: &Map).put_slot(typ: &abi::MapType, key: unsafe::Pointer) -> unsafe::Pointer {
    if m.writing != 0 {
        fatal("concurrent map writes")
    }
    let hash = typ.hasher(key, m.seed)
    m.writing ^= 1
    if m.dir_ptr == nil {
        m.grow_to_small(typ)
    }
    if m.dir_len == 0 {
        let mutable elem = m.put_slot_small(typ, hash, key)
        if elem == nil {
            let mutable tab = m.grow_to_table(typ)
            elem = tab.unchecked_put_slot_for_assign(typ, hash, key)
            m.used_field += 1
            tab.check_invariants(typ, m)
        }
        if m.writing == 0 {
            fatal("concurrent map writes")
        }
        m.writing ^= 1
        return elem
    }
    loop {
        let idx = m.directory_index(hash)
        let (elem, ok) = m.directory_at(idx).put_slot(typ, m, hash, key)
        if not ok {
            continue
        }
        if m.writing == 0 {
            fatal("concurrent map writes")
        }
        m.writing ^= 1
        return elem
    }
}

function (mutable m: &Map).put_slot_small(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> unsafe::Pointer {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable match = g.ctrls().match_h2(h2(hash))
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
            return slot_elem
        }
        match = match.remove_first()
    }
    match = g.ctrls().match_empty_or_deleted()
    if match == 0 {
        return nil
    }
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
    g.ctrls().set(i, h2(hash) as Ctrl)
    m.used_field += 1
    return slot_elem
}

function (mutable m: &Map).grow_to_small(typ: &abi::MapType) {
    let grp = new_groups(typ, 1)
    m.dir_ptr = grp.data
    let mutable g = GroupReference { data: m.dir_ptr }
    g.ctrls().set_empty()
}

function (mutable m: &Map).grow_to_table(mutable typ: &abi::MapType) -> &Table {
    let mutable tab = new_table(typ, 2 * abi::MAP_GROUP_SLOTS, 0, 0)
    let mutable g = GroupReference { data: m.dir_ptr }
    {
        let mutable i = 0 as uintptr
        while i < abi::MAP_GROUP_SLOTS {
            if g.ctrls().get(i) & CTRL_EMPTY == CTRL_EMPTY {
                i += 1
                continue
            }
            let mutable key = g.key(typ, i)
            if typ.indirect_key() {
                key = *(key as &unsafe::Pointer)
            }
            let mutable elem = g.elem(typ, i)
            if typ.indirect_elem() {
                elem = *(elem as &unsafe::Pointer)
            }
            let hash = typ.hasher(key, m.seed)
            tab.unchecked_put_slot(typ, hash, key, elem)
            i += 1
        }
    }
    let mutable directory = ([&Table])::with_length(1)
    directory[0] = tab
    m.dir_ptr = (&directory[0]) as unsafe::Pointer
    m.dir_len = directory.length()
    m.global_depth = 0
    m.global_shift = depth_to_shift(m.global_depth)
    return tab
}

export function (mutable m: &Map).delete(typ: &abi::MapType, key: unsafe::Pointer) {
    if m == nil or m.used() == 0 {
        {
            let err = map_key_error(typ, key)
            if err != nil {
                panic(err)
            }
        }
        return
    }
    if m.writing != 0 {
        fatal("concurrent map writes")
    }
    let hash = typ.hasher(key, m.seed)
    m.writing ^= 1
    if m.dir_len == 0 {
        m.delete_small(typ, hash, key)
    } else {
        let idx = m.directory_index(hash)
        if m.directory_at(idx).delete(typ, m, hash, key) {
            m.tombstone_possible = true
        }
    }
    if m.used_field == 0 {
        m.seed = rand() as uintptr
    }
    if m.writing == 0 {
        fatal("concurrent map writes")
    }
    m.writing ^= 1
}

function (mutable m: &Map).delete_small(mutable typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable match = g.ctrls().match_h2(h2(hash))
    while match != 0 {
        let i = match.first()
        let mutable slot_key = g.key(typ, i)
        let orig_slot_key = slot_key
        if typ.indirect_key() {
            slot_key = *(slot_key as &unsafe::Pointer)
        }
        if typ.key.equal(key, slot_key) {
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
            g.ctrls().set(i, CTRL_EMPTY)
            return
        }
        match = match.remove_first()
    }
}

// Map.clear deletes all entries from the map resulting in an empty map.
export function (mutable m: &Map).clear(typ: &abi::MapType) {
    if m == nil or (m.used() == 0 and not m.tombstone_possible) {
        return
    }
    if m.writing != 0 {
        fatal("concurrent map writes")
    }
    m.writing ^= 1
    if m.dir_len == 0 {
        m.clear_small(typ)
    } else {
        let mutable last_tab: &Table = nil
        for i in 0..<m.dir_len {
            let mutable t = m.directory_at(i as uintptr)
            if t == last_tab {
                continue
            }
            t.clear(typ)
            last_tab = t
        }
        m.used_field = 0
        m.tombstone_possible = false
    }
    m.clear_seq += 1
    m.seed = rand() as uintptr
    if m.writing == 0 {
        fatal("concurrent map writes")
    }
    m.writing ^= 1
}

function (mutable m: &Map).clear_small(typ: &abi::MapType) {
    let mutable g = GroupReference { data: m.dir_ptr }
    typedmemclr(typ.group, g.data)
    g.ctrls().set_empty()
    m.used_field = 0
}

export function (mutable m: &Map).clone(typ: &abi::MapType) -> &Map {
    if m.writing != 0 {
        fatal("concurrent map clone and map write")
    }
    let mutable m2 = &Map {}
    *m2 = *m
    m = m2
    if m.dir_ptr == nil {
    } else if m.dir_len == 0 {
        let old_group = GroupReference { data: m.dir_ptr }
        let new_group = GroupReference { data: new_groups(typ, 1).data }
        clone_group(typ, new_group, old_group)
        m.dir_ptr = new_group.data
    } else {
        let old_dir = unsafe::slice(m.dir_ptr as &&Table, m.dir_len)
        let mutable new_dir = ([&Table])::with_length(m.dir_len)
        for (i, t) in old_dir {
            if i > 0 and t == old_dir[i - 1] {
                new_dir[i] = new_dir[i - 1]
                continue
            }
            new_dir[i] = t.clone(typ)
        }
        m.dir_ptr = (&new_dir[0]) as unsafe::Pointer
    }
    return m
}

//go:linkname map_key_error internal/runtime/maps.mapKeyError
function map_key_error(mutable t: &abi::MapType, p: unsafe::Pointer) -> Error {
    if not t.hash_might_panic() {
        return nil
    }
    return map_key_error2(t.key, p)
}

//go:linkname map_key_error2 internal/runtime/maps.mapKeyError2
function map_key_error2(mutable t: &abi::Type, p: unsafe::Pointer) -> Error {
    if t.t_flag & abi::T_FLAG_REGULAR_MEMORY != 0 {
        return nil
    }
    when t.kind() is {
        abi::FLOAT32 | abi::FLOAT64 | abi::COMPLEX64 | abi::COMPLEX128 | abi::STRING => {
            return nil
        }
        abi::INTERFACE => {
            let i = t as unsafe::Pointer as &abi::InterfaceType
            let mutable t: &abi::Type = nil
            let mutable pdata: &unsafe::Pointer = nil
            if i.methods.length() == 0 {
                let mutable a = p as &abi::EmptyInterface
                t = a.type
                if t == nil {
                    return nil
                }
                pdata = &a.data
            } else {
                let mutable a = p as &abi::NonEmptyInterface
                if a.i_tab == nil {
                    return nil
                }
                t = a.i_tab.type
                pdata = &a.data
            }
            if t.equal == nil {
                return UnhashableTypeError { typ: t }
            }
            if t.is_direct_iface() {
                return map_key_error2(t, pdata as unsafe::Pointer)
            } else {
                return map_key_error2(t, *pdata)
            }
        }
        abi::ARRAY => {
            let a = t as unsafe::Pointer as &abi::ArrayType
            {
                let mutable i = 0 as uintptr
                while i < a.len {
                    {
                        let err = map_key_error2(a.elem, ((p as uintptr) + i * a.elem.size_) as unsafe::Pointer)
                        if err != nil {
                            return err
                        }
                    }
                    i += 1
                }
            }
            return nil
        }
        abi::STRUCT => {
            let s = t as unsafe::Pointer as &abi::StructType
            for f in s.fields {
                if f.name.is_blank() {
                    continue
                }
                {
                    let err = map_key_error2(f.typ, ((p as uintptr) + f.offset) as unsafe::Pointer)
                    if err != nil {
                        return err
                    }
                }
            }
            return nil
        }
        _ => {
            return UnhashableTypeError { typ: t }
        }
    }
}

struct UnhashableTypeError {
    typ: &abi::Type,
}

export function (UnhashableTypeError).runtime_error() {
}

export function (e: UnhashableTypeError).error() -> string {
    return "hash of unhashable type: " + type_string(e.typ)
}

// Pushed from runtime
//go:linkname type_string internal/runtime/maps.typeString
extern function type_string(typ: &abi::Type) -> string
