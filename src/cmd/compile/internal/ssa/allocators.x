// Code generated from _gen/allocators.go using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/allocators.go
module ssa

import internal.unsafeheader
import math.bits
import sync
import unsafe

//go:linkname pool_free_value_slice cmd/compile/internal/ssa.poolFreeValueSlice
let mutable pool_free_value_slice: [sync::Pool; 27]

function (mutable c: &Cache).alloc_value_slice(n: integer) -> [&Value] {
    let mutable s: [&Value] = nil
    let mutable n2 = n
    if n2 < 32 {
        n2 = 32
    }
    let b = bits::len((n2 - 1) as uint)
    let v = pool_free_value_slice[b - 5].get()
    if v == nil {
        s = ([&Value])::with_length(1 << b)
    } else {
        let mutable sp = assert_as<&[&Value]>(v)
        s = *sp
        *sp = nil
        c.hdr_value_slice = c.hdr_value_slice.appending(sp)
    }
    s = s[..<n]
    return s
}

function (mutable c: &Cache).free_value_slice(s: [&Value]) {
    s.clear()
    let b = bits::len((s.capacity() as uint) - 1)
    let mutable sp: &[&Value] = nil
    if c.hdr_value_slice.length() == 0 {
        sp = &([&Value])::zero()
    } else {
        sp = c.hdr_value_slice[c.hdr_value_slice.length() - 1]
        c.hdr_value_slice[c.hdr_value_slice.length() - 1] = nil
        c.hdr_value_slice = c.hdr_value_slice[..<c.hdr_value_slice.length() - 1]
    }
    *sp = s
    pool_free_value_slice[b - 5].put(sp)
}

//go:linkname pool_free_limit_slice cmd/compile/internal/ssa.poolFreeLimitSlice
let mutable pool_free_limit_slice: [sync::Pool; 27]

function (mutable c: &Cache).alloc_limit_slice(n: integer) -> [Limit] {
    let mutable s: [Limit] = nil
    let mutable n2 = n
    if n2 < 8 {
        n2 = 8
    }
    let b = bits::len((n2 - 1) as uint)
    let v = pool_free_limit_slice[b - 3].get()
    if v == nil {
        s = ([Limit])::with_length(1 << b)
    } else {
        let mutable sp = assert_as<&[Limit]>(v)
        s = *sp
        *sp = nil
        c.hdr_limit_slice = c.hdr_limit_slice.appending(sp)
    }
    s = s[..<n]
    return s
}

function (mutable c: &Cache).free_limit_slice(s: [Limit]) {
    s.clear()
    let b = bits::len((s.capacity() as uint) - 1)
    let mutable sp: &[Limit] = nil
    if c.hdr_limit_slice.length() == 0 {
        sp = &([Limit])::zero()
    } else {
        sp = c.hdr_limit_slice[c.hdr_limit_slice.length() - 1]
        c.hdr_limit_slice[c.hdr_limit_slice.length() - 1] = nil
        c.hdr_limit_slice = c.hdr_limit_slice[..<c.hdr_limit_slice.length() - 1]
    }
    *sp = s
    pool_free_limit_slice[b - 3].put(sp)
}

//go:linkname pool_free_sparse_set cmd/compile/internal/ssa.poolFreeSparseSet
let mutable pool_free_sparse_set: [sync::Pool; 27]

function (c: &Cache).alloc_sparse_set(n: integer) -> &SparseSet {
    let mutable s: &SparseSet = nil
    let mutable n2 = n
    if n2 < 32 {
        n2 = 32
    }
    let b = bits::len((n2 - 1) as uint)
    let v = pool_free_sparse_set[b - 5].get()
    if v == nil {
        s = new_sparse_set(1 << b)
    } else {
        s = assert_as<&SparseSet>(v)
    }
    return s
}

function (c: &Cache).free_sparse_set(mutable s: &SparseSet) {
    s.clear()
    let b = bits::len((s.cap() as uint) - 1)
    pool_free_sparse_set[b - 5].put(s)
}

//go:linkname pool_free_sparse_map cmd/compile/internal/ssa.poolFreeSparseMap
let mutable pool_free_sparse_map: [sync::Pool; 27]

function (c: &Cache).alloc_sparse_map(n: integer) -> &SparseMap {
    let mutable s: &SparseMap = nil
    let mutable n2 = n
    if n2 < 32 {
        n2 = 32
    }
    let b = bits::len((n2 - 1) as uint)
    let v = pool_free_sparse_map[b - 5].get()
    if v == nil {
        s = new_sparse_map(1 << b)
    } else {
        s = assert_as<&SparseMap>(v)
    }
    return s
}

function (c: &Cache).free_sparse_map(mutable s: &SparseMap) {
    s.clear()
    let b = bits::len((s.cap() as uint) - 1)
    pool_free_sparse_map[b - 5].put(s)
}

//go:linkname pool_free_sparse_map_pos cmd/compile/internal/ssa.poolFreeSparseMapPos
let mutable pool_free_sparse_map_pos: [sync::Pool; 27]

function (c: &Cache).alloc_sparse_map_pos(n: integer) -> &SparseMapPos {
    let mutable s: &SparseMapPos = nil
    let mutable n2 = n
    if n2 < 32 {
        n2 = 32
    }
    let b = bits::len((n2 - 1) as uint)
    let v = pool_free_sparse_map_pos[b - 5].get()
    if v == nil {
        s = new_sparse_map_pos(1 << b)
    } else {
        s = assert_as<&SparseMapPos>(v)
    }
    return s
}

function (c: &Cache).free_sparse_map_pos(mutable s: &SparseMapPos) {
    s.clear()
    let b = bits::len((s.cap() as uint) - 1)
    pool_free_sparse_map_pos[b - 5].put(s)
}

function (mutable c: &Cache).alloc_block_slice(n: integer) -> [&Block] {
    let base: &Value = nil
    let derived: &Block = nil
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_value_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[&Block])
}

function (mutable c: &Cache).free_block_slice(mutable s: [&Block]) {
    let base: &Value = nil
    let derived: &Block = nil
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_value_slice(*((&b) as unsafe::Pointer as &[&Value]))
}

function (mutable c: &Cache).alloc_int64(n: integer) -> [int64] {
    let base = Limit {}
    let derived: int64 = 0
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[int64])
}

function (mutable c: &Cache).free_int64(mutable s: [int64]) {
    let base = Limit {}
    let derived: int64 = 0
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_int_slice(n: integer) -> [integer] {
    let base = Limit {}
    let derived: integer = 0
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[integer])
}

function (mutable c: &Cache).free_int_slice(mutable s: [integer]) {
    let base = Limit {}
    let derived: integer = 0
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_int32_slice(n: integer) -> [int32] {
    let base = Limit {}
    let derived: int32 = 0
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[int32])
}

function (mutable c: &Cache).free_int32_slice(mutable s: [int32]) {
    let base = Limit {}
    let derived: int32 = 0
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_int8_slice(n: integer) -> [int8] {
    let base = Limit {}
    let derived: int8 = 0
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[int8])
}

function (mutable c: &Cache).free_int8_slice(mutable s: [int8]) {
    let base = Limit {}
    let derived: int8 = 0
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_bool_slice(n: integer) -> [boolean] {
    let base = Limit {}
    let derived: boolean = false
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[boolean])
}

function (mutable c: &Cache).free_bool_slice(mutable s: [boolean]) {
    let base = Limit {}
    let derived: boolean = false
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_id_slice(n: integer) -> [ID] {
    let base = Limit {}
    let derived: ID = 0
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[ID])
}

function (mutable c: &Cache).free_id_slice(mutable s: [ID]) {
    let base = Limit {}
    let derived: ID = 0
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_uint_slice(n: integer) -> [uint] {
    let base = Limit {}
    let derived: uint = 0
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[uint])
}

function (mutable c: &Cache).free_uint_slice(mutable s: [uint]) {
    let base = Limit {}
    let derived: uint = 0
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}

function (mutable c: &Cache).alloc_known_bits_entries_slice(n: integer) -> [KnownBitsEntry] {
    let base = Limit {}
    let derived = KnownBitsEntry {}
    if unsafe::sizeof(base) % unsafe::sizeof(derived) != 0 {
        panic("bad")
    }
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = c.alloc_limit_slice((((n as uintptr) + scale - 1) / scale) as integer)
    let mutable s = unsafeheader::Slice { data: (&b[0]) as unsafe::Pointer, len: n, cap: b.capacity() * (scale as integer) }
    return *((&s) as unsafe::Pointer as &[KnownBitsEntry])
}

function (mutable c: &Cache).free_known_bits_entries_slice(mutable s: [KnownBitsEntry]) {
    let base = Limit {}
    let derived = KnownBitsEntry {}
    let scale = unsafe::sizeof(base) / unsafe::sizeof(derived)
    let mutable b = unsafeheader::Slice { data: (&s[0]) as unsafe::Pointer, len: (((s.length() as uintptr) + scale - 1) / scale) as integer, cap: (((s.capacity() as uintptr) + scale - 1) / scale) as integer }
    c.free_limit_slice(*((&b) as unsafe::Pointer as &[Limit]))
}
