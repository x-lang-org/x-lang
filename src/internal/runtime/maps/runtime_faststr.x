// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/runtime/maps/runtime_faststr.x
module maps

import internal.abi
import internal.goarch
import internal.goexperiment
import internal.race
import internal.runtime.sys
import unsafe

function (m: &Map).get_without_key_small_fast_str(typ: &abi::MapType, key: string) -> unsafe::Pointer {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable ctrls = *g.ctrls()
    let mutable slot_key = g.key(typ, 0)
    let mutable key_stride: uintptr = 0
    if goexperiment::MAP_SPLIT_GROUP {
        key_stride = 2 * goarch::PTR_SIZE
    } else {
        key_stride = typ.key_stride
    }
    if key.length() > 64 {
        let mutable j = abi::MAP_GROUP_SLOTS
        for i in 0..<abi::MAP_GROUP_SLOTS {
            if ctrls & (1 << 7) == 0 and long_string_quick_equality_test(key, *(slot_key as &string)) {
                if j < abi::MAP_GROUP_SLOTS {
                    jump 'dohash
                }
                j = i
            }
            slot_key = ((slot_key as uintptr) + key_stride) as unsafe::Pointer
            ctrls >>= 8
        }
        if j == abi::MAP_GROUP_SLOTS {
            return nil
        }
        slot_key = g.key(typ, j as uintptr)
        if key == *(slot_key as &string) {
            if goexperiment::MAP_SPLIT_GROUP {
                return g.elem(typ, j as uintptr)
            } else {
                return ((slot_key as uintptr) + 2 * goarch::PTR_SIZE) as unsafe::Pointer
            }
        }
        return nil
    }
    label 'dohash:
    let mutable hash: uintptr = 0
    if MEM_HASH_AES_IMPLEMENTED and use_aeshash {
        hash = mem_hash_aes(unsafe::string_data(key) as unsafe::Pointer, m.seed, key.length() as uintptr)
    } else {
        hash = mem_hash_fallback(unsafe::string_data(key) as unsafe::Pointer, m.seed, key.length() as uintptr)
    }
    let h2_1 = h2(hash) as uint8
    ctrls = *g.ctrls()
    slot_key = g.key(typ, 0)
    {
        let mutable i: uintptr = 0
        while i < abi::MAP_GROUP_SLOTS as uintptr {
            if ctrls as uint8 == h2_1 and key == *(slot_key as &string) {
                if goexperiment::MAP_SPLIT_GROUP {
                    return g.elem(typ, i)
                } else {
                    return ((slot_key as uintptr) + 2 * goarch::PTR_SIZE) as unsafe::Pointer
                }
            }
            slot_key = ((slot_key as uintptr) + key_stride) as unsafe::Pointer
            ctrls >>= 8
            i += 1
        }
    }
    return nil
}

//x:linkname long_string_quick_equality_test internal/runtime/maps.longStringQuickEqualityTest
// Returns true if a and b might be equal.
// Returns false if a and b are definitely not equal.
// Requires a.length()>=8.
function long_string_quick_equality_test(a: string, b: string) -> boolean {
    if a.length() != b.length() {
        return false
    }
    let mutable x = unsafe::string_data(a) as unsafe::Pointer
    let mutable y = unsafe::string_data(b) as unsafe::Pointer
    if *(x as &[byte; 8]) != *(y as &[byte; 8]) {
        return false
    }
    x = add(x, (a.length() - 8) as uintptr)
    y = add(y, (a.length() - 8) as uintptr)
    if *(x as &[byte; 8]) != *(y as &[byte; 8]) {
        return false
    }
    return true
}

//x:linkname runtime_mapaccess1_faststr runtime.mapaccess1_faststr
function runtime_mapaccess1_faststr(typ: &abi::MapType, m: &Map, key: string) -> unsafe::Pointer {
    let (p, _) = runtime_mapaccess2_faststr(typ, m, key)
    return p
}

//x:linkname runtime_mapaccess2_faststr runtime.mapaccess2_faststr
function runtime_mapaccess2_faststr(typ: &abi::MapType, mutable m: &Map, key: string) -> (unsafe::Pointer, boolean) {
    if race::ENABLED and m != nil {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapaccess2_faststr)
        race::read_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m == nil or m.used() == 0 {
        return ((&zero_val[0]) as unsafe::Pointer, false)
    }
    if m.writing != 0 {
        fatal("concurrent map read and map write")
        return (nil, false)
    }
    if m.dir_len <= 0 {
        let elem = m.get_without_key_small_fast_str(typ, key)
        if elem == nil {
            return ((&zero_val[0]) as unsafe::Pointer, false)
        }
        return (elem, true)
    }
    let mutable hash: uintptr = 0
    if MEM_HASH_AES_IMPLEMENTED and use_aeshash {
        hash = mem_hash_aes(unsafe::string_data(key) as unsafe::Pointer, m.seed, key.length() as uintptr)
    } else {
        hash = mem_hash_fallback(unsafe::string_data(key) as unsafe::Pointer, m.seed, key.length() as uintptr)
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
            if key == *(slot_key as &string) {
                if goexperiment::MAP_SPLIT_GROUP {
                    return (g.elem(typ, i), true)
                } else {
                    return (((slot_key as uintptr) + 2 * goarch::PTR_SIZE) as unsafe::Pointer, true)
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

function (mutable m: &Map).put_slot_small_fast_str(typ: &abi::MapType, hash: uintptr, key: string) -> unsafe::Pointer {
    let mutable g = GroupReference { data: m.dir_ptr }
    let mutable match = g.ctrls().match_h2(h2(hash))
    while match != 0 {
        let i = match.first()
        let slot_key = g.key(typ, i)
        if key == *(slot_key as &string) {
            *(slot_key as &string) = key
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
    *(slot_key as &string) = key
    let slot_elem = g.elem(typ, i)
    g.ctrls().set(i, h2(hash) as Ctrl)
    m.used_field += 1
    return slot_elem
}

function (mutable t: &Table).unchecked_put_slot_for_assign_fast_str(typ: &abi::MapType, hash: uintptr, key: string) -> unsafe::Pointer {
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
            *(slot_key as &string) = key
            let slot_elem = g.elem(typ, i)
            t.growth_left_field -= 1
            t.used_field += 1
            g.ctrls().set(i, h2(hash) as Ctrl)
            return slot_elem
        }
        seq = seq.next()
    }
}

//x:linkname runtime_mapassign_faststr runtime.mapassign_faststr
function runtime_mapassign_faststr(typ: &abi::MapType, mutable m: &Map, key: string) -> unsafe::Pointer {
    if m == nil {
        panic(err_nil_assign)
    }
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapassign_faststr)
        race::write_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m.writing != 0 {
        fatal("concurrent map writes")
    }
    let mutable hash: uintptr = 0
    if MEM_HASH_AES_IMPLEMENTED and use_aeshash {
        hash = mem_hash_aes(unsafe::string_data(key) as unsafe::Pointer, m.seed, key.length() as uintptr)
    } else {
        hash = mem_hash_fallback(unsafe::string_data(key) as unsafe::Pointer, m.seed, key.length() as uintptr)
    }
    m.writing ^= 1
    if m.dir_ptr == nil {
        m.grow_to_small(typ)
    }
    if m.dir_len == 0 {
        let mutable elem = m.put_slot_small_fast_str(typ, hash, key)
        if elem == nil {
            let mutable tab = m.grow_to_table(typ)
            elem = tab.unchecked_put_slot_for_assign_fast_str(typ, hash, key)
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
                if key == *(slot_key as &string) {
                    *(slot_key as &string) = key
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
                *(slot_key as &string) = key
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

//x:linkname runtime_mapdelete_faststr runtime.mapdelete_faststr
function runtime_mapdelete_faststr(typ: &abi::MapType, mutable m: &Map, mutable key: string) {
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapdelete_faststr)
        race::write_pc(m as unsafe::Pointer, callerpc, pc)
    }
    if m == nil or m.used() == 0 {
        return
    }
    m.delete(typ, abi::no_escape((&key) as unsafe::Pointer))
}
