// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/runtime/maps/runtime_fast64.x
module maps

import internal.abi
import internal.goexperiment
import internal.race
import internal.runtime.sys
import unsafe

//x:linkname runtime_mapaccess1_fast64 runtime.mapaccess1_fast64
function runtime_mapaccess1_fast64(typ: &abi::MapType, m: &Map, key: uint64) -> unsafe::Pointer {
    let (p, _) = runtime_mapaccess2_fast64(typ, m, key)
    return p
}

//x:linkname runtime_mapaccess2_fast64 runtime.mapaccess2_fast64
function runtime_mapaccess2_fast64(typ: &abi::MapType, mutable m: &Map, key: uint64) -> (unsafe::Pointer, boolean) {
    if race::ENABLED and m != nil {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapaccess2_fast64)
        race::read_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m == nil or m.used() == 0 {
        return ((&zero_val[0]) as unsafe::Pointer, false)
    }
    if m.writing != 0 {
        fatal("concurrent map read and map write")
        return (nil, false)
    }
    if m.dir_len == 0 {
        let mutable g = GroupReference { data: m.dir_ptr }
        let mutable full = g.ctrls().match_full()
        let mutable slot_key = g.key(typ, 0)
        let mutable key_stride: uintptr = 0
        if goexperiment::MAP_SPLIT_GROUP {
            key_stride = 8
        } else {
            key_stride = typ.key_stride
        }
        let mutable i: uintptr = 0
        while full != 0 {
            if key == *(slot_key as &uint64) and full.lowest_set() {
                if goexperiment::MAP_SPLIT_GROUP {
                    return (g.elem(typ, i), true)
                } else {
                    return (((slot_key as uintptr) + 8) as unsafe::Pointer, true)
                }
            }
            slot_key = ((slot_key as uintptr) + key_stride) as unsafe::Pointer
            full = full.shift_out_lowest()
            i += 1
        }
        return ((&zero_val[0]) as unsafe::Pointer, false)
    }
    let mutable hash: uintptr = 0
    if MEM_HASH_AES_IMPLEMENTED and use_aeshash {
        hash = mem_hash64_aes(key, m.seed)
    } else {
        hash = mem_hash64_fallback(key, m.seed)
    }
    let idx = m.directory_index(hash)
    let mutable t = m.directory_at(idx)
    let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
    let h2_hash = h2(hash)
    loop {
        let mutable g = t.groups.group(typ, seq.offset)
        let mutable match = g.ctrls().match_h2(h2_hash)
        while match != 0 {
            let i = match.first()
            let slot_key = g.key(typ, i)
            if key == *(slot_key as &uint64) {
                if goexperiment::MAP_SPLIT_GROUP {
                    return (g.elem(typ, i), true)
                } else {
                    return (((slot_key as uintptr) + 8) as unsafe::Pointer, true)
                }
            }
            match = match.remove_first()
        }
        match = g.ctrls().match_empty()
        if match != 0 {
            return ((&zero_val[0]) as unsafe::Pointer, false)
        }
        seq = seq.next()
    }
}

function (mutable m: &Map).put_slot_small_fast64(typ: &abi::MapType, hash: uintptr, key: uint64) -> unsafe::Pointer {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable match = g.ctrls().match_h2(h2(hash))
    while match != 0 {
        let i = match.first()
        let slot_key = g.key(typ, i)
        if key == *(slot_key as &uint64) {
            let slot_elem = g.elem(typ, i)
            return slot_elem
        }
        match = match.remove_first()
    }
    match = g.ctrls().match_empty_or_deleted()
    if match == 0 {
        return nil
    }
    let i = match.first()
    let slot_key = g.key(typ, i)
    *(slot_key as &uint64) = key
    let slot_elem = g.elem(typ, i)
    g.ctrls().set(i, h2(hash) as Ctrl)
    m.used_field += 1
    return slot_elem
}

function (mutable t: &Table).unchecked_put_slot_for_assign_fast64(typ: &abi::MapType, hash: uintptr, key: uint64) -> unsafe::Pointer {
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
            *(slot_key as &uint64) = key
            let slot_elem = g.elem(typ, i)
            t.growth_left_field -= 1
            t.used_field += 1
            g.ctrls().set(i, h2(hash) as Ctrl)
            return slot_elem
        }
        seq = seq.next()
    }
}

//x:linkname runtime_mapassign_fast64 runtime.mapassign_fast64
function runtime_mapassign_fast64(typ: &abi::MapType, mutable m: &Map, key: uint64) -> unsafe::Pointer {
    if m == nil {
        panic(err_nil_assign)
    }
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapassign_fast64)
        race::write_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m.writing != 0 {
        fatal("concurrent map writes")
    }
    let mutable hash: uintptr = 0
    if MEM_HASH_AES_IMPLEMENTED and use_aeshash {
        hash = mem_hash64_aes(key, m.seed)
    } else {
        hash = mem_hash64_fallback(key, m.seed)
    }
    m.writing ^= 1
    if m.dir_ptr == nil {
        m.grow_to_small(typ)
    }
    if m.dir_len == 0 {
        let mutable elem = m.put_slot_small_fast64(typ, hash, key)
        if elem == nil {
            let mutable tab = m.grow_to_table(typ)
            elem = tab.unchecked_put_slot_for_assign_fast64(typ, hash, key)
            m.used_field += 1
            tab.check_invariants(typ, m)
        }
        if m.writing == 0 {
            fatal("concurrent map writes")
        }
        m.writing ^= 1
        return elem
    }
    let mutable slot_elem: unsafe::Pointer = nil
    label 'outer:
    loop {
        let idx = m.directory_index(hash)
        let mutable t = m.directory_at(idx)
        let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
        let mutable first_deleted_group = GroupReference {}
        let mutable first_deleted_slot: uintptr = 0
        let h2_hash = h2(hash)
        loop {
            let mutable g = t.groups.group(typ, seq.offset)
            let mutable match = g.ctrls().match_h2(h2_hash)
            while match != 0 {
                let i = match.first()
                let slot_key = g.key(typ, i)
                if key == *(slot_key as &uint64) {
                    slot_elem = g.elem(typ, i)
                    t.check_invariants(typ, m)
                    break 'outer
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
                let slot_key = g.key(typ, i)
                *(slot_key as &uint64) = key
                slot_elem = g.elem(typ, i)
                g.ctrls().set(i, h2_hash as Ctrl)
                t.growth_left_field -= 1
                t.used_field += 1
                m.used_field += 1
                t.check_invariants(typ, m)
                break 'outer
            }
            t.rehash(typ, m)
            continue 'outer
            seq = seq.next()
        }
    }
    if m.writing == 0 {
        fatal("concurrent map writes")
    }
    m.writing ^= 1
    return slot_elem
}

function (mutable m: &Map).put_slot_small_fast_ptr(typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> unsafe::Pointer {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable match = g.ctrls().match_h2(h2(hash))
    while match != 0 {
        let i = match.first()
        let slot_key = g.key(typ, i)
        if key == *(slot_key as &unsafe::Pointer) {
            let slot_elem = g.elem(typ, i)
            return slot_elem
        }
        match = match.remove_first()
    }
    match = g.ctrls().match_empty_or_deleted()
    if match == 0 {
        return nil
    }
    let i = match.first()
    let slot_key = g.key(typ, i)
    *(slot_key as &unsafe::Pointer) = key
    let slot_elem = g.elem(typ, i)
    g.ctrls().set(i, h2(hash) as Ctrl)
    m.used_field += 1
    return slot_elem
}

function (mutable t: &Table).unchecked_put_slot_for_assign_fast_ptr(typ: &abi::MapType, hash: uintptr, key: unsafe::Pointer) -> unsafe::Pointer {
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
            *(slot_key as &unsafe::Pointer) = key
            let slot_elem = g.elem(typ, i)
            t.growth_left_field -= 1
            t.used_field += 1
            g.ctrls().set(i, h2(hash) as Ctrl)
            return slot_elem
        }
        seq = seq.next()
    }
}

// Key is a 64-bit pointer (only called on 64-bit GOARCH).
//x:linkname runtime_mapassign_fast64ptr runtime.mapassign_fast64ptr
function runtime_mapassign_fast64ptr(typ: &abi::MapType, mutable m: &Map, key: unsafe::Pointer) -> unsafe::Pointer {
    if m == nil {
        panic(err_nil_assign)
    }
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapassign_fast64ptr)
        race::write_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m.writing != 0 {
        fatal("concurrent map writes")
    }
    let mutable hash: uintptr = 0
    if MEM_HASH_AES_IMPLEMENTED and use_aeshash {
        hash = mem_hash64_aes(key as uintptr as uint64, m.seed)
    } else {
        hash = mem_hash64_fallback(key as uintptr as uint64, m.seed)
    }
    m.writing ^= 1
    if m.dir_ptr == nil {
        m.grow_to_small(typ)
    }
    if m.dir_len == 0 {
        let mutable elem = m.put_slot_small_fast_ptr(typ, hash, key)
        if elem == nil {
            let mutable tab = m.grow_to_table(typ)
            elem = tab.unchecked_put_slot_for_assign_fast_ptr(typ, hash, key)
            m.used_field += 1
            tab.check_invariants(typ, m)
        }
        if m.writing == 0 {
            fatal("concurrent map writes")
        }
        m.writing ^= 1
        return elem
    }
    let mutable slot_elem: unsafe::Pointer = nil
    label 'outer:
    loop {
        let idx = m.directory_index(hash)
        let mutable t = m.directory_at(idx)
        let mutable seq = make_probe_seq(h1(hash), t.groups.length_mask)
        let mutable first_deleted_group = GroupReference {}
        let mutable first_deleted_slot: uintptr = 0
        let h2_hash = h2(hash)
        loop {
            let mutable g = t.groups.group(typ, seq.offset)
            let mutable match = g.ctrls().match_h2(h2_hash)
            while match != 0 {
                let i = match.first()
                let slot_key = g.key(typ, i)
                if key == *(slot_key as &unsafe::Pointer) {
                    slot_elem = g.elem(typ, i)
                    t.check_invariants(typ, m)
                    break 'outer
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
                let slot_key = g.key(typ, i)
                *(slot_key as &unsafe::Pointer) = key
                slot_elem = g.elem(typ, i)
                g.ctrls().set(i, h2_hash as Ctrl)
                t.growth_left_field -= 1
                t.used_field += 1
                m.used_field += 1
                t.check_invariants(typ, m)
                break 'outer
            }
            t.rehash(typ, m)
            continue 'outer
            seq = seq.next()
        }
    }
    if m.writing == 0 {
        fatal("concurrent map writes")
    }
    m.writing ^= 1
    return slot_elem
}

//x:linkname runtime_mapdelete_fast64 runtime.mapdelete_fast64
function runtime_mapdelete_fast64(typ: &abi::MapType, mutable m: &Map, mutable key: uint64) {
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapdelete_fast64)
        race::write_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m == nil or m.used() == 0 {
        return
    }
    m.delete(typ, abi::no_escape((&key) as unsafe::Pointer))
}
