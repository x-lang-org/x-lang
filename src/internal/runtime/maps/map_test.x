// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/maps/map_test.go
module maps_test

import fmt
import internal.abi
import internal.runtime.maps
import math
import testing
import unsafe

//go:linkname test_ctrl_size internal/runtime/maps.TestCtrlSize
export function test_ctrl_size(mutable t: &testing::T) {
    let cs = unsafe::sizeof(maps::ctrl_group(0))
    if cs != abi::MAP_GROUP_SLOTS {
        t.errorf("ctrlGroup size got %d want abi.MapGroupSlots %d", cs, abi::MAP_GROUP_SLOTS)
    }
}

//go:linkname test_map_put internal/runtime/maps.TestMapPut
export function test_map_put(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(8)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    if m.used() != 31 {
        t.errorf("Used() used got %d want 31", m.used())
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            let (got, ok) = m.get(typ, (&key) as unsafe::Pointer)
            if not ok {
                t.errorf("Get(%d) got ok false want true", key)
            }
            let got_elem = *(got as &uint64)
            if got_elem != elem {
                t.errorf("Get(%d) got elem %d want %d", key, got_elem, elem)
            }
            i += 1
        }
    }
}

//go:linkname test_small_map_grow internal/runtime/maps.TestSmallMapGrow
export function test_small_map_grow(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(8)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 8 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    if m.table_count() != 0 {
        t.errorf("TableCount() got %d want 0", m.table_count())
    }
    key = 0 as uint32
    elem = (256 + 10) as uint64
    {
        let mutable i = 0
        while i < 8 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    if m.table_count() != 0 {
        t.errorf("TableCount() got %d want 0", m.table_count())
    }
    key += 1
    elem += 1
    m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
    if maps::debug_log {
        fmt::printf("After put %d: %v\n", key, m)
    }
    if m.table_count() != 1 {
        t.errorf("TableCount() got %d want 1", m.table_count())
    }
}

//go:linkname test_map_split internal/runtime/maps.TestMapSplit
// Grow enough to cause a table split.
export function test_map_split(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(0)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 2 * maps::max_table_capacity {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    if m.used() != 2 * maps::max_table_capacity {
        t.errorf("Used() used got %d want 31", m.used())
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 2 * maps::max_table_capacity {
            key += 1
            elem += 1
            let (got, ok) = m.get(typ, (&key) as unsafe::Pointer)
            if not ok {
                t.errorf("Get(%d) got ok false want true", key)
            }
            let got_elem = *(got as &uint64)
            if got_elem != elem {
                t.errorf("Get(%d) got elem %d want %d", key, got_elem, elem)
            }
            i += 1
        }
    }
}

//go:linkname test_map_delete internal/runtime/maps.TestMapDelete
export function test_map_delete(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(32)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            m.delete(typ, (&key) as unsafe::Pointer)
            i += 1
        }
    }
    if m.used() != 0 {
        t.errorf("Used() used got %d want 0", m.used())
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            let (_, ok) = m.get(typ, (&key) as unsafe::Pointer)
            if ok {
                t.errorf("Get(%d) got ok true want false", key)
            }
            i += 1
        }
    }
}

//go:linkname test_table_clear internal/runtime/maps.TestTableClear
export function test_table_clear(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(32)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    m.clear(typ)
    if m.used() != 0 {
        t.errorf("Clear() used got %d want 0", m.used())
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            let (_, ok) = m.get(typ, (&key) as unsafe::Pointer)
            if ok {
                t.errorf("Get(%d) got ok true want false", key)
            }
            i += 1
        }
    }
}

//go:linkname test_table_key_update internal/runtime/maps.TestTableKeyUpdate
// +0.0 and -0.0 compare equal, but we must still must update the key slot when
// overwriting.
export function test_table_key_update(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<float, uint64>(8)
    let mutable zero = 0.0 as float
    let mutable neg_zero = math::copysign(zero, -1.0)
    let mutable elem = 0 as uint64
    m.put(typ, (&zero) as unsafe::Pointer, (&elem) as unsafe::Pointer)
    if maps::debug_log {
        fmt::printf("After put %f: %v\n", zero, m)
    }
    elem = 1
    m.put(typ, (&neg_zero) as unsafe::Pointer, (&elem) as unsafe::Pointer)
    if maps::debug_log {
        fmt::printf("After put %f: %v\n", neg_zero, m)
    }
    if m.used() != 1 {
        t.errorf("Used() used got %d want 1", m.used())
    }
    let mutable it = &maps::Iter {}
    it.init(typ, m)
    it.next()
    let key_ptr = it.key()
    let elem_ptr = it.elem()
    if key_ptr == nil {
        t.fatal("it.Key() got nil want key")
    }
    let key = *(key_ptr as &float)
    elem = *(elem_ptr as &uint64)
    if math::copysign(1.0, key) > 0 {
        t.errorf("map key %f has positive sign", key)
    }
    if elem != 1 {
        t.errorf("map elem got %d want 1", elem)
    }
}

//go:linkname test_table_put_delete internal/runtime/maps.TestTablePutDelete
// Put should reuse a deleted slot rather than consuming an empty slot.
export function test_table_put_delete(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint32>(16)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint32
    loop {
        key += 1
        elem += 1
        m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
        let full_key_ptr = m.key_from_full_group(typ)
        if full_key_ptr != nil {
            key = *(full_key_ptr as &uint32)
            elem = 256 + key
            break
        }
    }
    m.delete(typ, (&key) as unsafe::Pointer)
    let tab_want = m.table_for(typ, (&key) as unsafe::Pointer)
    let growth_left_want = tab_want.growth_left()
    m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
    let tab_got = m.table_for(typ, (&key) as unsafe::Pointer)
    let growth_left_got = tab_got.growth_left()
    if tab_got != tab_want {
        t.errorf("Put(%d) grew table got %v want %v map %v", key, tab_got, tab_want, m)
    }
    if growth_left_got != growth_left_want {
        t.errorf("GrowthLeft got %d want %d: map %v tab %v", growth_left_got, growth_left_want, m, tab_got)
    }
}

//go:linkname test_table_iteration internal/runtime/maps.TestTableIteration
export function test_table_iteration(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(8)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    let mutable got = ({uint32: uint64})::new()
    let mutable it = &maps::Iter {}
    it.init(typ, m)
    loop {
        it.next()
        let key_ptr = it.key()
        let elem_ptr = it.elem()
        if key_ptr == nil {
            break
        }
        let key = *(key_ptr as &uint32)
        let elem = *(elem_ptr as &uint64)
        got[key] = elem
    }
    if got.length() != 31 {
        t.errorf("Iteration got %d entries, want 31: %+v", got.length(), got)
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            let (got_elem, ok) = got[key]
            if not ok {
                t.errorf("Iteration missing key %d", key)
                i += 1
                continue
            }
            if got_elem != elem {
                t.errorf("Iteration key %d got elem %d want %d", key, got_elem, elem)
            }
            i += 1
        }
    }
}

//go:linkname test_table_iteration_delete internal/runtime/maps.TestTableIterationDelete
// Deleted keys shouldn't be visible in iteration.
export function test_table_iteration_delete(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(8)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    let mutable got = ({uint32: uint64})::new()
    let mutable first = true
    let mutable deleted_key = 1 as uint32
    let mutable it = &maps::Iter {}
    it.init(typ, m)
    loop {
        it.next()
        let key_ptr = it.key()
        let elem_ptr = it.elem()
        if key_ptr == nil {
            break
        }
        let key = *(key_ptr as &uint32)
        let elem = *(elem_ptr as &uint64)
        got[key] = elem
        if first {
            first = false
            if key == deleted_key {
                deleted_key += 1
            }
            m.delete(typ, (&deleted_key) as unsafe::Pointer)
        }
    }
    if got.length() != 30 {
        t.errorf("Iteration got %d entries, want 30: %+v", got.length(), got)
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            let mutable want_ok = true
            if key == deleted_key {
                want_ok = false
            }
            let (got_elem, got_ok) = got[key]
            if got_ok != want_ok {
                t.errorf("Iteration key %d got ok %v want ok %v", key, got_ok, want_ok)
                i += 1
                continue
            }
            if want_ok and got_elem != elem {
                t.errorf("Iteration key %d got elem %d want %d", key, got_elem, elem)
            }
            i += 1
        }
    }
}

//go:linkname test_table_iteration_grow_delete internal/runtime/maps.TestTableIterationGrowDelete
// Deleted keys shouldn't be visible in iteration even after a grow.
export function test_table_iteration_grow_delete(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(8)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    let mutable got = ({uint32: uint64})::new()
    let mutable first = true
    let mutable deleted_key = 1 as uint32
    let mutable it = &maps::Iter {}
    it.init(typ, m)
    loop {
        it.next()
        let key_ptr = it.key()
        let elem_ptr = it.elem()
        if key_ptr == nil {
            break
        }
        let key = *(key_ptr as &uint32)
        let elem = *(elem_ptr as &uint64)
        got[key] = elem
        if first {
            first = false
            if key == deleted_key {
                deleted_key += 1
            }
            let mutable key = 32 as uint32
            let mutable elem = (256 + 32) as uint64
            {
                let mutable i = 0
                while i < 31 {
                    key += 1
                    elem += 1
                    m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
                    if maps::debug_log {
                        fmt::printf("After put %d: %v\n", key, m)
                    }
                    i += 1
                }
            }
            m.delete(typ, (&deleted_key) as unsafe::Pointer)
        }
    }
    key = 0 as uint32
    elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            let mutable want_ok = true
            if key == deleted_key {
                want_ok = false
            }
            let (got_elem, got_ok) = got[key]
            if got_ok != want_ok {
                t.errorf("Iteration key %d got ok %v want ok %v", key, got_ok, want_ok)
                i += 1
                continue
            }
            if want_ok and got_elem != elem {
                t.errorf("Iteration key %d got elem %d want %d", key, got_elem, elem)
            }
            i += 1
        }
    }
}

//go:linkname test_table_iteration_grow_duplicate_inner internal/runtime/maps.testTableIterationGrowDuplicate
function test_table_iteration_grow_duplicate_inner(mutable t: &testing::T, grow: integer) {
    let (m, typ) = maps::new_test_map<uint32, uint64>(8)
    let mutable key = 0 as uint32
    let mutable elem = (256 + 0) as uint64
    {
        let mutable i = 0
        while i < 31 {
            key += 1
            elem += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %d: %v\n", key, m)
            }
            i += 1
        }
    }
    let mutable got = ({uint32: uint64})::new()
    let mutable it = &maps::Iter {}
    it.init(typ, m)
    {
        let mutable i = 0
        loop {
            it.next()
            let key_ptr = it.key()
            let elem_ptr = it.elem()
            if key_ptr == nil {
                break
            }
            let key = *(key_ptr as &uint32)
            let elem = *(elem_ptr as &uint64)
            if elem != 256 + (key as uint64) {
                t.errorf("iteration got key %d elem %d want elem %d", key, elem, 256 + (key as uint64))
            }
            {
                let (_, ok) = got[key]
                if ok {
                    t.errorf("iteration got key %d more than once", key)
                }
            }
            got[key] = elem
            if i == 16 {
                let mutable key = 32 as uint32
                let mutable elem = (256 + 32) as uint64
                {
                    let mutable i = 0
                    while i < grow {
                        key += 1
                        elem += 1
                        m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
                        if maps::debug_log {
                            fmt::printf("After put %d: %v\n", key, m)
                        }
                        i += 1
                    }
                }
            }
            i += 1
        }
    }
}

//go:linkname test_table_iteration_grow_duplicate internal/runtime/maps.TestTableIterationGrowDuplicate
// Grow should not allow duplicate keys to appear.
export function test_table_iteration_grow_duplicate(mutable t: &testing::T) {
    t.run("grow", function(t: &testing::T) {
        test_table_iteration_grow_duplicate_inner(t, 32)
    })
    t.run("split", function(t: &testing::T) {
        test_table_iteration_grow_duplicate_inner(t, 2 * maps::max_table_capacity)
    })
}

//go:linkname test_align_up_pow2 internal/runtime/maps.TestAlignUpPow2
export function test_align_up_pow2(mutable t: &testing::T) {
    let tests: [struct { in: uint64, want: uint64, overflow: boolean }] = [
        struct { in: uint64, want: uint64, overflow: boolean } { in: 0, want: 0 },
        struct { in: uint64, want: uint64, overflow: boolean } { in: 3, want: 4 },
        struct { in: uint64, want: uint64, overflow: boolean } { in: 4, want: 4 },
        struct { in: uint64, want: uint64, overflow: boolean } { in: 1 << 63, want: 1 << 63 },
        struct { in: uint64, want: uint64, overflow: boolean } { in: (1 << 63) - 1, want: 1 << 63 },
        struct { in: uint64, want: uint64, overflow: boolean } { in: (1 << 63) + 1, overflow: true }
    ]
    for tc in tests {
        let (got, overflow) = maps::align_up_pow2(tc.in)
        if got != tc.want {
            t.errorf("alignUpPow2(%d) got %d, want %d", tc.in, got, tc.want)
        }
        if overflow != tc.overflow {
            t.errorf("alignUpPow2(%d) got overflow %v, want %v", tc.in, overflow, tc.overflow)
        }
    }
}

//go:linkname test_map_zero_size_slot internal/runtime/maps.TestMapZeroSizeSlot
// Verify that a map with zero-size slot is safe to use.
export function test_map_zero_size_slot(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<struct {}, struct {}>(16)
    let mutable key = struct {}
    let mutable elem = struct {}
    m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
    if maps::debug_log {
        fmt::printf("After put %d: %v\n", key, m)
    }
    let (got, ok) = m.get(typ, (&key) as unsafe::Pointer)
    if not ok {
        t.errorf("Get(%d) got ok false want true", key)
    }
    let got_elem = *(got as &struct {})
    if got_elem != elem {
        t.errorf("Get(%d) got elem %d want %d", key, got_elem, elem)
    }
    let tab = m.table_for(typ, (&key) as unsafe::Pointer)
    let start = tab.groups_start()
    let length = tab.groups_length()
    let end = ((start as uintptr) + length * typ.group_size - 1) as unsafe::Pointer
    if got as uintptr < start as uintptr or got as uintptr > end as uintptr {
        t.errorf("elem address outside groups allocation; got %p want [%p, %p]", got, start, end)
    }
}

//go:linkname test_map_indirect internal/runtime/maps.TestMapIndirect
export function test_map_indirect(mutable t: &testing::T) {
    type Big = [byte; abi::MAP_MAX_KEY_BYTES + abi::MAP_MAX_ELEM_BYTES]
    let (m, typ) = maps::new_test_map<Big, Big>(8)
    let mutable key = Big::zero()
    let mutable elem = Big::zero()
    elem[0] = 128
    {
        let mutable i = 0
        while i < 31 {
            key[0] += 1
            elem[0] += 1
            m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
            if maps::debug_log {
                fmt::printf("After put %v: %v\n", key, m)
            }
            i += 1
        }
    }
    if m.used() != 31 {
        t.errorf("Used() used got %d want 31", m.used())
    }
    key = Big::zero()
    elem = Big::zero()
    elem[0] = 128
    {
        let mutable i = 0
        while i < 31 {
            key[0] += 1
            elem[0] += 1
            let (got, ok) = m.get(typ, (&key) as unsafe::Pointer)
            if not ok {
                t.errorf("Get(%v) got ok false want true", key)
            }
            let got_elem = *(got as &Big)
            if got_elem != elem {
                t.errorf("Get(%v) got elem %v want %v", key, got_elem, elem)
            }
            i += 1
        }
    }
}

//go:linkname test_map_delete_clear internal/runtime/maps.TestMapDeleteClear
// Delete should clear element. See https://go.dev/issue/25936.
export function test_map_delete_clear(mutable t: &testing::T) {
    let (m, typ) = maps::new_test_map<int64, int64>(8)
    let mutable key = 0 as int64
    let mutable elem = 128 as int64
    m.put(typ, (&key) as unsafe::Pointer, (&elem) as unsafe::Pointer)
    if maps::debug_log {
        fmt::printf("After put %d: %v\n", key, m)
    }
    let (got, ok) = m.get(typ, (&key) as unsafe::Pointer)
    if not ok {
        t.errorf("Get(%d) got ok false want true", key)
    }
    let mutable got_elem = *(got as &int64)
    if got_elem != elem {
        t.errorf("Get(%d) got elem %d want %d", key, got_elem, elem)
    }
    m.delete(typ, (&key) as unsafe::Pointer)
    got_elem = *(got as &int64)
    if got_elem != 0 {
        t.errorf("Delete(%d) failed to clear element. got %d want 0", key, got_elem)
    }
}

//go:linkname always_false internal/runtime/maps.alwaysFalse
let mutable always_false: boolean

//go:linkname escape_sink internal/runtime/maps.escapeSink
let mutable escape_sink: any

function escape<T>(x: T) -> T {
    if always_false {
        escape_sink = x
    }
    return x
}

const BELOW_MAX = abi::MAP_GROUP_SLOTS * 3 / 2

const AT_MAX = 2 * abi::MAP_GROUP_SLOTS * maps::max_avg_group_load / abi::MAP_GROUP_SLOTS

//go:linkname test_table_group_count internal/runtime/maps.TestTableGroupCount
export function test_table_group_count(mutable t: &testing::T) {
    struct MapCount {
        tables: integer,
        groups: uint64,
    }
    struct MapCase {
        initial_lit: MapCount,
        initial_hint: MapCount,
        after: MapCount,
    }
    let test_cases: [struct { n: integer, escape: MapCase }] = [
        struct { n: integer, escape: MapCase } { n: -(1 << 30), escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 0, groups: 0 }, after: MapCount { tables: 0, groups: 0 } } },
        struct { n: integer, escape: MapCase } { n: -1, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 0, groups: 0 }, after: MapCount { tables: 0, groups: 0 } } },
        struct { n: integer, escape: MapCase } { n: 0, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 0, groups: 0 }, after: MapCount { tables: 0, groups: 0 } } },
        struct { n: integer, escape: MapCase } { n: 1, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 0, groups: 0 }, after: MapCount { tables: 0, groups: 1 } } },
        struct { n: integer, escape: MapCase } { n: abi::MAP_GROUP_SLOTS, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 0, groups: 0 }, after: MapCount { tables: 0, groups: 1 } } },
        struct { n: integer, escape: MapCase } { n: abi::MAP_GROUP_SLOTS + 1, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 1, groups: 2 }, after: MapCount { tables: 1, groups: 2 } } },
        struct { n: integer, escape: MapCase } { n: BELOW_MAX, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 1, groups: 2 }, after: MapCount { tables: 1, groups: 2 } } },
        struct { n: integer, escape: MapCase } { n: AT_MAX, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 1, groups: 2 }, after: MapCount { tables: 1, groups: 2 } } },
        struct { n: integer, escape: MapCase } { n: AT_MAX + 1, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 1, groups: 4 }, after: MapCount { tables: 1, groups: 4 } } },
        struct { n: integer, escape: MapCase } { n: 2 * BELOW_MAX, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 1, groups: 4 }, after: MapCount { tables: 1, groups: 4 } } },
        struct { n: integer, escape: MapCase } { n: 2 * AT_MAX + 1, escape: MapCase { initial_lit: MapCount { tables: 0, groups: 0 }, initial_hint: MapCount { tables: 1, groups: 8 }, after: MapCount { tables: 1, groups: 8 } } }
    ]
    let test_map = function(mutable t: &testing::T, mutable m: {integer: integer}, n: integer, initial: MapCount, after: MapCount) {
        let mm = *((&m) as unsafe::Pointer as &&maps::Map)
        let mutable got_tab = mm.table_count()
        if got_tab != initial.tables {
            t.errorf("initial TableCount got %d want %d", got_tab, initial.tables)
        }
        let mutable got_group = mm.group_count()
        if got_group != initial.groups {
            t.errorf("initial GroupCount got %d want %d", got_group, initial.groups)
        }
        {
            let mutable i = 0
            while i < n {
                m[i] = i
                i += 1
            }
        }
        got_tab = mm.table_count()
        if got_tab != after.tables {
            t.errorf("after TableCount got %d want %d", got_tab, after.tables)
        }
        got_group = mm.group_count()
        if got_group != after.groups {
            t.errorf("after GroupCount got %d want %d", got_group, after.groups)
        }
    }
    t.run("mapliteral", function(mutable t: &testing::T) {
        for tc in test_cases {
            t.run(fmt::sprintf("n=%d", tc.n), function(mutable t: &testing::T) {
                t.run("escape", function(t: &testing::T) {
                    let m = escape(({integer: integer})::new())
                    test_map(t, m, tc.n, tc.escape.initial_lit, tc.escape.after)
                })
            })
        }
    })
    t.run("nohint", function(mutable t: &testing::T) {
        for tc in test_cases {
            t.run(fmt::sprintf("n=%d", tc.n), function(mutable t: &testing::T) {
                t.run("escape", function(t: &testing::T) {
                    let m = escape(({integer: integer})::new())
                    test_map(t, m, tc.n, tc.escape.initial_lit, tc.escape.after)
                })
            })
        }
    })
    t.run("makemap", function(mutable t: &testing::T) {
        for tc in test_cases {
            t.run(fmt::sprintf("n=%d", tc.n), function(mutable t: &testing::T) {
                t.run("escape", function(t: &testing::T) {
                    let m = escape(({integer: integer})::with_capacity(tc.n))
                    test_map(t, m, tc.n, tc.escape.initial_hint, tc.escape.after)
                })
            })
        }
    })
    t.run("makemap64", function(mutable t: &testing::T) {
        for tc in test_cases {
            t.run(fmt::sprintf("n=%d", tc.n), function(mutable t: &testing::T) {
                t.run("escape", function(t: &testing::T) {
                    let m = escape(({integer: integer})::with_capacity(tc.n as int64))
                    test_map(t, m, tc.n, tc.escape.initial_hint, tc.escape.after)
                })
            })
        }
    })
}

//go:linkname test_tombstone_grow internal/runtime/maps.TestTombstoneGrow
export function test_tombstone_grow(mutable t: &testing::T) {
    let table_sizes = [16, 32, 64, 128, 256]
    for table_size in table_sizes {
        for load in ["low", "mid", "high"] {
            let capacity = table_size * 7 / 8
            let mutable initial_elems: integer = 0
            when load is {
                "low" => {
                    initial_elems = capacity / 8
                }
                "mid" => {
                    initial_elems = capacity / 2
                }
                "high" => {
                    initial_elems = capacity
                }
            }
            t.run(fmt::sprintf("tableSize=%d/elems=%d/load=%0.3f", table_size, initial_elems, (initial_elems as float) / (table_size as float)), function(mutable t: &testing::T) {
                let allocs = testing::allocs_per_run(1, function() {
                    let mutable m = ({integer: integer})::with_capacity(capacity)
                    for i in 0..<initial_elems {
                        m[i] = i
                    }
                    let mutable next_key = initial_elems
                    for _ in 0..<100000 {
                        for k in m.keys() {
                            m.remove(k)
                            break
                        }
                        m[next_key] = next_key
                        next_key += 1
                        if m.length() != initial_elems {
                            t.fatal("len(m) should remain constant")
                        }
                    }
                })
                let mutable allowed = (4 + 1 * 2) as float
                if initial_elems == capacity {
                    allowed += 2
                }
                if allocs > allowed {
                    t.fatalf("got %v allocations, allowed %v", allocs, allowed)
                }
            })
        }
    }
}
