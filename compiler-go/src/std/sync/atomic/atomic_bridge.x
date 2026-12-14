module std.sync.atomic

import std.unsafe

export function swap_int32(addr: &int32, new: int32) -> int32 {
    return GoSwapInt32(addr, new)
}

export function swap_uint32(addr: &uint32, new: uint32) -> uint32 {
    return GoSwapUint32(addr, new)
}

export function swap_uintptr(addr: &uintptr, new: uintptr) -> uintptr {
    return GoSwapUintptr(addr, new)
}

export function swap_pointer(addr: &unsafe::Pointer, new: unsafe::Pointer) -> unsafe::Pointer {
    return GoSwapPointer(addr, new)
}

export function compare_and_swap_int32(addr: &int32, old: int32, new: int32) -> boolean {
    return GoCasInt32(addr, old, new)
}

export function compare_and_swap_uint32(addr: &uint32, old: uint32, new: uint32) -> boolean {
    return GoCasUint32(addr, old, new)
}

export function compare_and_swap_uintptr(addr: &uintptr, old: uintptr, new: uintptr) -> boolean {
    return GoCasUintptr(addr, old, new)
}

export function compare_and_swap_pointer(addr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    return GoCasPointer(addr, old, new)
}

export function add_int32(addr: &int32, delta: int32) -> int32 {
    return GoAddInt32(addr, delta)
}

export function add_uint32(addr: &uint32, delta: uint32) -> uint32 {
    return GoAddUint32(addr, delta)
}

export function add_uintptr(addr: &uintptr, delta: uintptr) -> uintptr {
    return GoAddUintptr(addr, delta)
}

export function and_int32(addr: &int32, mask: int32) -> int32 {
    return GoAndInt32(addr, mask)
}

export function and_uint32(addr: &uint32, mask: uint32) -> uint32 {
    return GoAndUint32(addr, mask)
}

export function and_uintptr(addr: &uintptr, mask: uintptr) -> uintptr {
    return GoAndUintptr(addr, mask)
}

export function or_int32(addr: &int32, mask: int32) -> int32 {
    return GoOrInt32(addr, mask)
}

export function or_uint32(addr: &uint32, mask: uint32) -> uint32 {
    return GoOrUint32(addr, mask)
}

export function or_uintptr(addr: &uintptr, mask: uintptr) -> uintptr {
    return GoOrUintptr(addr, mask)
}

export function load_int32(addr: &int32) -> int32 {
    return GoLoadInt32(addr)
}

export function load_uint32(addr: &uint32) -> uint32 {
    return GoLoadUint32(addr)
}

export function load_uintptr(addr: &uintptr) -> uintptr {
    return GoLoadUintptr(addr)
}

export function load_pointer(addr: &unsafe::Pointer) -> unsafe::Pointer {
    return GoLoadPointer(addr)
}

export function store_int32(addr: &int32, val: int32) {
    GoStoreInt32(addr, val)
}

export function store_uint32(addr: &uint32, val: uint32) {
    GoStoreUint32(addr, val)
}

export function store_uintptr(addr: &uintptr, val: uintptr) {
    GoStoreUintptr(addr, val)
}

export function store_pointer(addr: &unsafe::Pointer, val: unsafe::Pointer) {
    GoStorePointer(addr, val)
}

export function swap_int64(addr: &int64, new: int64) -> int64 {
    return GoSwapInt64(addr, new)
}

export function swap_uint64(addr: &uint64, new: uint64) -> uint64 {
    return GoSwapUint64(addr, new)
}

export function compare_and_swap_int64(addr: &int64, old: int64, new: int64) -> boolean {
    return GoCasInt64(addr, old, new)
}

export function compare_and_swap_uint64(addr: &uint64, old: uint64, new: uint64) -> boolean {
    return GoCasUint64(addr, old, new)
}

export function add_int64(addr: &int64, delta: int64) -> int64 {
    return GoAddInt64(addr, delta)
}

export function add_uint64(addr: &uint64, delta: uint64) -> uint64 {
    return GoAddUint64(addr, delta)
}

export function and_int64(addr: &int64, mask: int64) -> int64 {
    return GoAndInt64(addr, mask)
}

export function and_uint64(addr: &uint64, mask: uint64) -> uint64 {
    return GoAndUint64(addr, mask)
}

export function or_int64(addr: &int64, mask: int64) -> int64 {
    return GoOrInt64(addr, mask)
}

export function or_uint64(addr: &uint64, mask: uint64) -> uint64 {
    return GoOrUint64(addr, mask)
}

export function load_int64(addr: &int64) -> int64 {
    return GoLoadInt64(addr)
}

export function load_uint64(addr: &uint64) -> uint64 {
    return GoLoadUint64(addr)
}

export function store_int64(addr: &int64, val: int64) {
    GoStoreInt64(addr, val)
}

export function store_uint64(addr: &uint64, val: uint64) {
    GoStoreUint64(addr, val)
}

function runtime_proc_pin() -> integer {
    return GoProcPin()
}

function runtime_proc_unpin() {
    GoProcUnpin()
}
