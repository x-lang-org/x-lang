// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/atomic/type.go
module atomic

import unsafe

// A Bool is an atomic boolean value.
// The zero value is false.
// Bool must not be copied after first use.
export struct Bool {
    _no_copy: NoCopy,
    v: uint32,
}

// Bool.load atomically loads and returns the value stored in x.
export function (mutable x: &Bool).load() -> boolean {
    return load_uint32(&x.v) != 0
}

// Bool.store atomically stores val into x.
export function (mutable x: &Bool).store(val: boolean) {
    store_uint32(&x.v, b32(val))
}

// Bool.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Bool).swap(new: boolean) -> boolean {
    return swap_uint32(&x.v, b32(new)) != 0
}

// Bool.compare_and_swap executes the compare-and-swap operation for the boolean value x.
export function (mutable x: &Bool).compare_and_swap(old: boolean, new: boolean) -> boolean {
    return compare_and_swap_uint32(&x.v, b32(old), b32(new))
}

// b32 returns a uint32 0 or 1 representing b.
function b32(b: boolean) -> uint32 {
    if b {
        return 1
    }
    return 0
}

// A Pointer is an atomic pointer of type *T. The zero value is a nil *T.
// Pointer must not be copied after first use.
export struct Pointer<T> {
    _pad0: [&T; 0],
    _no_copy_1: NoCopy,
    v: unsafe::Pointer,
}

// Pointer.load atomically loads and returns the value stored in x.
export function (mutable x: &Pointer<T>).load() -> &T {
    return load_pointer(&x.v) as &T
}

// Pointer.store atomically stores val into x.
export function (mutable x: &Pointer<T>).store(val: &T) {
    store_pointer(&x.v, val as unsafe::Pointer)
}

// Pointer.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Pointer<T>).swap(new: &T) -> &T {
    return swap_pointer(&x.v, new as unsafe::Pointer) as &T
}

// Pointer.compare_and_swap executes the compare-and-swap operation for x.
export function (mutable x: &Pointer<T>).compare_and_swap(old: &T, new: &T) -> boolean {
    return compare_and_swap_pointer(&x.v, old as unsafe::Pointer, new as unsafe::Pointer)
}

// An Int32 is an atomic int32. The zero value is zero.
// Int32 must not be copied after first use.
export struct Int32 {
    _no_copy: NoCopy,
    v: int32,
}

// Int32.load atomically loads and returns the value stored in x.
export function (mutable x: &Int32).load() -> int32 {
    return load_int32(&x.v)
}

// Int32.store atomically stores val into x.
export function (mutable x: &Int32).store(val: int32) {
    store_int32(&x.v, val)
}

// Int32.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Int32).swap(new: int32) -> int32 {
    return swap_int32(&x.v, new)
}

// Int32.compare_and_swap executes the compare-and-swap operation for x.
export function (mutable x: &Int32).compare_and_swap(old: int32, new: int32) -> boolean {
    return compare_and_swap_int32(&x.v, old, new)
}

// Int32.add atomically adds delta to x and returns the new value.
export function (mutable x: &Int32).add(delta: int32) -> int32 {
    return add_int32(&x.v, delta)
}

// Int32.and atomically performs a bitwise AND operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Int32).and(mask: int32) -> int32 {
    return and_int32(&x.v, mask)
}

// Int32.or atomically performs a bitwise OR operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Int32).or(mask: int32) -> int32 {
    return or_int32(&x.v, mask)
}

// An Int64 is an atomic int64. The zero value is zero.
// Int64 must not be copied after first use.
export struct Int64 {
    _no_copy: NoCopy,
    _align64_1: Align64,
    v: int64,
}

// Int64.load atomically loads and returns the value stored in x.
export function (mutable x: &Int64).load() -> int64 {
    return load_int64(&x.v)
}

// Int64.store atomically stores val into x.
export function (mutable x: &Int64).store(val: int64) {
    store_int64(&x.v, val)
}

// Int64.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Int64).swap(new: int64) -> int64 {
    return swap_int64(&x.v, new)
}

// Int64.compare_and_swap executes the compare-and-swap operation for x.
export function (mutable x: &Int64).compare_and_swap(old: int64, new: int64) -> boolean {
    return compare_and_swap_int64(&x.v, old, new)
}

// Int64.add atomically adds delta to x and returns the new value.
export function (mutable x: &Int64).add(delta: int64) -> int64 {
    return add_int64(&x.v, delta)
}

// Int64.and atomically performs a bitwise AND operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Int64).and(mask: int64) -> int64 {
    return and_int64(&x.v, mask)
}

// Int64.or atomically performs a bitwise OR operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Int64).or(mask: int64) -> int64 {
    return or_int64(&x.v, mask)
}

// A Uint32 is an atomic uint32. The zero value is zero.
// Uint32 must not be copied after first use.
export struct Uint32 {
    _no_copy: NoCopy,
    v: uint32,
}

// Uint32.load atomically loads and returns the value stored in x.
export function (mutable x: &Uint32).load() -> uint32 {
    return load_uint32(&x.v)
}

// Uint32.store atomically stores val into x.
export function (mutable x: &Uint32).store(val: uint32) {
    store_uint32(&x.v, val)
}

// Uint32.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Uint32).swap(new: uint32) -> uint32 {
    return swap_uint32(&x.v, new)
}

// Uint32.compare_and_swap executes the compare-and-swap operation for x.
export function (mutable x: &Uint32).compare_and_swap(old: uint32, new: uint32) -> boolean {
    return compare_and_swap_uint32(&x.v, old, new)
}

// Uint32.add atomically adds delta to x and returns the new value.
export function (mutable x: &Uint32).add(delta: uint32) -> uint32 {
    return add_uint32(&x.v, delta)
}

// Uint32.and atomically performs a bitwise AND operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Uint32).and(mask: uint32) -> uint32 {
    return and_uint32(&x.v, mask)
}

// Uint32.or atomically performs a bitwise OR operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Uint32).or(mask: uint32) -> uint32 {
    return or_uint32(&x.v, mask)
}

// A Uint64 is an atomic uint64. The zero value is zero.
// Uint64 must not be copied after first use.
export struct Uint64 {
    _no_copy: NoCopy,
    _align64_1: Align64,
    v: uint64,
}

// Uint64.load atomically loads and returns the value stored in x.
export function (mutable x: &Uint64).load() -> uint64 {
    return load_uint64(&x.v)
}

// Uint64.store atomically stores val into x.
export function (mutable x: &Uint64).store(val: uint64) {
    store_uint64(&x.v, val)
}

// Uint64.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Uint64).swap(new: uint64) -> uint64 {
    return swap_uint64(&x.v, new)
}

// Uint64.compare_and_swap executes the compare-and-swap operation for x.
export function (mutable x: &Uint64).compare_and_swap(old: uint64, new: uint64) -> boolean {
    return compare_and_swap_uint64(&x.v, old, new)
}

// Uint64.add atomically adds delta to x and returns the new value.
export function (mutable x: &Uint64).add(delta: uint64) -> uint64 {
    return add_uint64(&x.v, delta)
}

// Uint64.and atomically performs a bitwise AND operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Uint64).and(mask: uint64) -> uint64 {
    return and_uint64(&x.v, mask)
}

// Uint64.or atomically performs a bitwise OR operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Uint64).or(mask: uint64) -> uint64 {
    return or_uint64(&x.v, mask)
}

// A Uintptr is an atomic uintptr. The zero value is zero.
// Uintptr must not be copied after first use.
export struct Uintptr {
    _no_copy: NoCopy,
    v: uintptr,
}

// Uintptr.load atomically loads and returns the value stored in x.
export function (mutable x: &Uintptr).load() -> uintptr {
    return load_uintptr(&x.v)
}

// Uintptr.store atomically stores val into x.
export function (mutable x: &Uintptr).store(val: uintptr) {
    store_uintptr(&x.v, val)
}

// Uintptr.swap atomically stores new into x and returns the previous value.
export function (mutable x: &Uintptr).swap(new: uintptr) -> uintptr {
    return swap_uintptr(&x.v, new)
}

// Uintptr.compare_and_swap executes the compare-and-swap operation for x.
export function (mutable x: &Uintptr).compare_and_swap(old: uintptr, new: uintptr) -> boolean {
    return compare_and_swap_uintptr(&x.v, old, new)
}

// Uintptr.add atomically adds delta to x and returns the new value.
export function (mutable x: &Uintptr).add(delta: uintptr) -> uintptr {
    return add_uintptr(&x.v, delta)
}

// Uintptr.and atomically performs a bitwise AND operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Uintptr).and(mask: uintptr) -> uintptr {
    return and_uintptr(&x.v, mask)
}

// Uintptr.or atomically performs a bitwise OR operation on x using the bitmask
// provided as mask and returns the old value.
export function (mutable x: &Uintptr).or(mask: uintptr) -> uintptr {
    return or_uintptr(&x.v, mask)
}

// NoCopy may be added to structs which must not be copied
// after the first use.
// See https://golang.org/issues/8005#issuecomment-190753527
// for details.
// Note that it must not be embedded, due to the Lock and Unlock methods.
struct NoCopy {}

// NoCopy.lock is a no-op used by -copylocks checker from `go vet`.
export function (&NoCopy).lock() {
}

export function (&NoCopy).unlock() {
}

// Align64 may be added to structs that must be 64-bit aligned.
// This struct is recognized by a special case in the compiler
// and will not work if copied to any other package.
struct Align64 {}
