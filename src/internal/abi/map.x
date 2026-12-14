// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/map.go
module abi

import unsafe

// Number of bits in the group.slot count.
export const MAP_GROUP_SLOTS_BITS = 3

// Number of slots in a group.
export const MAP_GROUP_SLOTS = 1 << MAP_GROUP_SLOTS_BITS

// Maximum key or elem size to keep inline (instead of mallocing per element).
// Must fit in a uint8.
export const MAP_MAX_KEY_BYTES = 128

export const MAP_MAX_ELEM_BYTES = 128

const CTRL_EMPTY = 0b10000000

const BITSET_LSB = 0x0101010101010101

// Value of control word with all empty slots.
export const MAP_CTRL_EMPTY = BITSET_LSB * (CTRL_EMPTY as uint64)

export struct MapType {
    export type: Type,
    export key: &Type,
    export elem: &Type,
    export group: &Type,
    export hasher: (unsafe::Pointer, uintptr) -> uintptr,
    export group_size: uintptr,
    export keys_off: uintptr,
    export key_stride: uintptr,
    export elems_off: uintptr,
    export elem_stride: uintptr,
    export elem_off: uintptr,
    export flags: uint32,
}

export function (self_recv: &MapType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &MapType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &MapType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &MapType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &MapType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &MapType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &MapType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &MapType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &MapType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &MapType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &MapType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &MapType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &MapType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &MapType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &MapType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &MapType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &MapType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &MapType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &MapType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &MapType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &MapType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &MapType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &MapType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export const MAP_NEED_KEY_UPDATE = 1

export const MAP_HASH_MIGHT_PANIC = 2

export const MAP_INDIRECT_KEY = 4

export const MAP_INDIRECT_ELEM = 8

export function (mt: &MapType).need_key_update() -> boolean {
    return mt.flags & MAP_NEED_KEY_UPDATE != 0
}

export function (mt: &MapType).hash_might_panic() -> boolean {
    return mt.flags & MAP_HASH_MIGHT_PANIC != 0
}

export function (mt: &MapType).indirect_key() -> boolean {
    return mt.flags & MAP_INDIRECT_KEY != 0
}

export function (mt: &MapType).indirect_elem() -> boolean {
    return mt.flags & MAP_INDIRECT_ELEM != 0
}
