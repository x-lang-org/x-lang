// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/maps/runtime.go
module maps

import internal.abi
import internal.asan
import internal.goexperiment
import internal.msan
import internal.race
import internal.runtime.sys
import unsafe

// Functions below pushed from runtime.
//go:linkname fatal internal/runtime/maps.fatal
extern function fatal(s: string)

//go:linknamestd bootstrap_rand runtime.bootstrapRand
extern function bootstrap_rand() -> uint64

//go:linkname rand internal/runtime/maps.rand
extern function rand() -> uint64

//go:linkname typedmemmove internal/runtime/maps.typedmemmove
extern function typedmemmove(typ: &abi::Type, dst: unsafe::Pointer, src: unsafe::Pointer)

//go:linkname typedmemclr internal/runtime/maps.typedmemclr
extern function typedmemclr(typ: &abi::Type, ptr: unsafe::Pointer)

//go:linkname newarray internal/runtime/maps.newarray
extern function newarray(typ: &abi::Type, n: integer) -> unsafe::Pointer

//go:linkname newobject internal/runtime/maps.newobject
extern function newobject(typ: &abi::Type) -> unsafe::Pointer

// Pushed from runtime in order to use runtime.plainError
//go:linkname err_nil_assign internal/runtime/maps.errNilAssign
let mutable err_nil_assign: Error

// TODO: move zeroVal to internal/abi?
//go:linkname zero_val runtime.zeroVal
let mutable zero_val: [byte; abi::ZERO_VAL_SIZE]

// mapaccess1 returns a pointer to h[key].  Never returns nil, instead
// it will return a reference to the zero object for the elem type if
// the key is not in the map.
// NOTE: The returned pointer may keep the whole map live, so don't
// hold onto it for very long.
//go:linkname runtime_mapaccess1 runtime.mapaccess1
function runtime_mapaccess1(typ: &abi::MapType, m: &Map, key: unsafe::Pointer) -> unsafe::Pointer {
    let (p, _) = runtime_mapaccess2(typ, m, key)
    return p
}

//go:linkname runtime_mapaccess2 runtime.mapaccess2
function runtime_mapaccess2(mutable typ: &abi::MapType, mutable m: &Map, key: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    if race::ENABLED and m != nil {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapaccess2)
        race::read_pc(m as unsafe::Pointer, callerpc, pc)
        race::read_object_pc(typ.key, key, callerpc, pc)
    }
    if msan::ENABLED and m != nil {
        msan::read(key, typ.key.size_)
    }
    if asan::ENABLED and m != nil {
        asan::read(key, typ.key.size_)
    }
    if m == nil or m.used() == 0 {
        {
            let err = map_key_error(typ, key)
            if err != nil {
                panic(err)
            }
        }
        return ((&zero_val[0]) as unsafe::Pointer, false)
    }
    if m.writing != 0 {
        fatal("concurrent map read and map write")
    }
    let hash = typ.hasher(key, m.seed)
    if m.dir_len == 0 {
        let (_, elem, ok) = m.get_with_key_small(typ, hash, key)
        if not ok {
            return ((&zero_val[0]) as unsafe::Pointer, false)
        }
        return (elem, true)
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
            let mutable slot_key = g.key(typ, i)
            let slot_key_orig = slot_key
            if typ.indirect_key() {
                slot_key = *(slot_key as &unsafe::Pointer)
            }
            if typ.key.equal(key, slot_key) {
                let mutable slot_elem: unsafe::Pointer = nil
                if goexperiment::MAP_SPLIT_GROUP {
                    slot_elem = g.elem(typ, i)
                } else {
                    slot_elem = ((slot_key_orig as uintptr) + typ.elem_off) as unsafe::Pointer
                }
                if typ.indirect_elem() {
                    slot_elem = *(slot_elem as &unsafe::Pointer)
                }
                return (slot_elem, true)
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

//go:linkname runtime_mapassign runtime.mapassign
function runtime_mapassign(mutable typ: &abi::MapType, mutable m: &Map, key: unsafe::Pointer) -> unsafe::Pointer {
    if m == nil {
        panic(err_nil_assign)
    }
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(runtime_mapassign)
        race::write_pc(m as unsafe::Pointer, callerpc, pc)
        race::read_object_pc(typ.key, key, callerpc, pc)
    }
    if msan::ENABLED {
        msan::read(key, typ.key.size_)
    }
    if asan::ENABLED {
        asan::read(key, typ.key.size_)
    }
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
                let mutable slot_key = g.key(typ, i)
                let slot_key_orig = slot_key
                if typ.indirect_key() {
                    slot_key = *(slot_key as &unsafe::Pointer)
                }
                if typ.key.equal(key, slot_key) {
                    if typ.need_key_update() {
                        typedmemmove(typ.key, slot_key, key)
                    }
                    if goexperiment::MAP_SPLIT_GROUP {
                        slot_elem = g.elem(typ, i)
                    } else {
                        slot_elem = ((slot_key_orig as uintptr) + typ.elem_off) as unsafe::Pointer
                    }
                    if typ.indirect_elem() {
                        slot_elem = *(slot_elem as &unsafe::Pointer)
                    }
                    t.check_invariants(typ, m)
                    break 'outer
                }
                match = match.remove_first()
            }
            match = g.ctrls().match_empty()
            if match != 0 {
                let mutable i: uintptr = 0
                if first_deleted_group.data != nil {
                    g = first_deleted_group
                    i = first_deleted_slot
                    t.growth_left += 1
                } else {
                    i = match.first()
                }
                if t.growth_left > 0 {
                    let mutable slot_key = g.key(typ, i)
                    let slot_key_orig = slot_key
                    if typ.indirect_key() {
                        let kmem = newobject(typ.key)
                        *(slot_key as &unsafe::Pointer) = kmem
                        slot_key = kmem
                    }
                    typedmemmove(typ.key, slot_key, key)
                    if goexperiment::MAP_SPLIT_GROUP {
                        slot_elem = g.elem(typ, i)
                    } else {
                        slot_elem = ((slot_key_orig as uintptr) + typ.elem_off) as unsafe::Pointer
                    }
                    if typ.indirect_elem() {
                        let emem = newobject(typ.elem)
                        *(slot_elem as &unsafe::Pointer) = emem
                        slot_elem = emem
                    }
                    g.ctrls().set(i, h2_hash as Ctrl)
                    t.growth_left -= 1
                    t.used_field += 1
                    m.used_field += 1
                    t.check_invariants(typ, m)
                    break 'outer
                }
                t.rehash(typ, m)
                continue 'outer
            }
            if first_deleted_group.data == nil {
                match = g.ctrls().match_empty_or_deleted()
                if match != 0 {
                    first_deleted_group = g
                    first_deleted_slot = match.first()
                }
            }
            seq = seq.next()
        }
    }
    if m.writing == 0 {
        fatal("concurrent map writes")
    }
    m.writing ^= 1
    return slot_elem
}
