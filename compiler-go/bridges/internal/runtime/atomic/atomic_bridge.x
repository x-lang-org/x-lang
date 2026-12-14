module std.internal.runtime.atomic

import std.unsafe

export function cas(ptr: &uint32, old: uint32, new: uint32) -> boolean {
    return GoCas(ptr, old, new)
}

export function casp1(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    return GoCasP1(ptr, old, new)
}

export function casint32(ptr: &int32, old: int32, new: int32) -> boolean {
    return GoCasInt32(ptr, old, new)
}

export function casint64(ptr: &int64, old: int64, new: int64) -> boolean {
    return GoCasInt64(ptr, old, new)
}

export function casuintptr(ptr: &uintptr, old: uintptr, new: uintptr) -> boolean {
    return GoCasUintptr(ptr, old, new)
}

export function storeint32(ptr: &int32, new: int32) {
    GoStoreInt32(ptr, new)
}

export function storeint64(ptr: &int64, new: int64) {
    GoStoreInt64(ptr, new)
}

export function storeuintptr(ptr: &uintptr, new: uintptr) {
    GoStoreUintptr(ptr, new)
}

export function loaduintptr(ptr: &uintptr) -> uintptr {
    return GoLoadUintptr(ptr)
}

export function loaduint(ptr: &uint) -> uint {
    return GoLoadUint(ptr)
}

export function loadint32(ptr: &int32) -> int32 {
    return GoLoadInt32(ptr)
}

export function loadint64(ptr: &int64) -> int64 {
    return GoLoadInt64(ptr)
}

export function xaddint32(ptr: &int32, delta: int32) -> int32 {
    return GoXaddInt32(ptr, delta)
}

export function xaddint64(ptr: &int64, delta: int64) -> int64 {
    return GoXaddInt64(ptr, delta)
}

export function xchgint32(ptr: &int32, new: int32) -> int32 {
    return GoXchgInt32(ptr, new)
}

export function xchgint64(ptr: &int64, new: int64) -> int64 {
    return GoXchgInt64(ptr, new)
}

function store_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    GoStorePointer(ptr, new)
}

function cas_pointer(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    return GoCasPointer(ptr, old, new)
}

export function xadd(ptr: &uint32, delta: int32) -> uint32 {
    return GoXadd(ptr, delta)
}

export function xadd64(ptr: &uint64, delta: int64) -> uint64 {
    return GoXadd64(ptr, delta)
}

export function xadduintptr(ptr: &uintptr, delta: uintptr) -> uintptr {
    return GoXaddUintptr(ptr, delta)
}

export function xchg8(ptr: &uint8, new: uint8) -> uint8 {
    return go_xchg8(ptr, new)
}

export function xchg(ptr: &uint32, new: uint32) -> uint32 {
    return GoXchg(ptr, new)
}

export function xchg64(ptr: &uint64, new: uint64) -> uint64 {
    return GoXchg64(ptr, new)
}

export function xchguintptr(ptr: &uintptr, new: uintptr) -> uintptr {
    return GoXchgUintptr(ptr, new)
}

export function and8(ptr: &uint8, val: uint8) {
    GoAnd8(ptr, val)
}

export function or8(ptr: &uint8, val: uint8) {
    GoOr8(ptr, val)
}

export function and_also(ptr: &uint32, val: uint32) {
    _ = GoAnd32(ptr, val)
}

export function or_else(ptr: &uint32, val: uint32) {
    _ = GoOr32(ptr, val)
}

export function and32(ptr: &uint32, val: uint32) -> uint32 {
    return GoAnd32(ptr, val)
}

export function or32(ptr: &uint32, val: uint32) -> uint32 {
    return GoOr32(ptr, val)
}

export function and64(ptr: &uint64, val: uint64) -> uint64 {
    return GoAnd64(ptr, val)
}

export function or64(ptr: &uint64, val: uint64) -> uint64 {
    return GoOr64(ptr, val)
}

export function anduintptr(ptr: &uintptr, val: uintptr) -> uintptr {
    return GoAndUintptr(ptr, val)
}

export function oruintptr(ptr: &uintptr, val: uintptr) -> uintptr {
    return GoOrUintptr(ptr, val)
}

export function cas64(ptr: &uint64, old: uint64, new: uint64) -> boolean {
    return GoCas64(ptr, old, new)
}

export function cas_rel(ptr: &uint32, old: uint32, new: uint32) -> boolean {
    return GoCas(ptr, old, new)
}

export function store(ptr: &uint32, val: uint32) {
    GoStore(ptr, val)
}

export function store8(ptr: &uint8, val: uint8) {
    GoStore8(ptr, val)
}

export function store64(ptr: &uint64, val: uint64) {
    GoStore64(ptr, val)
}

export function store_rel(ptr: &uint32, val: uint32) {
    GoStore(ptr, val)
}

export function store_rel64(ptr: &uint64, val: uint64) {
    GoStore64(ptr, val)
}

export function store_reluintptr(ptr: &uintptr, val: uintptr) {
    GoStoreUintptr(ptr, val)
}

export function storep_no_wb(ptr: unsafe::Pointer, val: unsafe::Pointer) {
    GoStorePointer(ptr as &unsafe::Pointer, val)
}

@target(architecture is arm64)
export function load(ptr: &uint32) -> uint32 {
    return GoLoad(ptr)
}

@target(architecture is arm64)
export function load8(ptr: &uint8) -> uint8 {
    return *ptr
}

@target(architecture is arm64)
export function load64(ptr: &uint64) -> uint64 {
    return GoLoad64(ptr)
}

@target(architecture is arm64)
export function loadp(ptr: unsafe::Pointer) -> unsafe::Pointer {
    return GoLoadP(ptr)
}

@target(architecture is arm64)
export function load_acq(addr: &uint32) -> uint32 {
    return GoLoad(addr)
}

@target(architecture is arm64)
export function load_acq64(ptr: &uint64) -> uint64 {
    return GoLoad64(ptr)
}

@target(architecture is arm64)
export function load_acquintptr(ptr: &uintptr) -> uintptr {
    return GoLoadUintptr(ptr)
}
