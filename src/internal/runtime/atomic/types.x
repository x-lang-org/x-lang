// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/types.go
module atomic

import unsafe

// Int32 is an atomically accessed int32 value.
// An Int32 must not be copied.
export struct Int32 {
    no_copy: NoCopy,
    value: int32,
}

// Int32.load accesses and returns the value atomically.
//go:nosplit
export function (mutable i: &Int32).load() -> int32 {
    return loadint32(&i.value)
}

// Int32.store updates the value atomically.
//go:nosplit
export function (mutable i: &Int32).store(value: int32) {
    storeint32(&i.value, value)
}

// Int32.compare_and_swap atomically compares i's value with old,
// and if they're equal, swaps i's value with new.
// It reports whether the swap ran.
//go:nosplit
export function (mutable i: &Int32).compare_and_swap(old: int32, new: int32) -> boolean {
    return casint32(&i.value, old, new)
}

// Int32.swap replaces i's value with new, returning
// i's value before the replacement.
//go:nosplit
export function (mutable i: &Int32).swap(new: int32) -> int32 {
    return xchgint32(&i.value, new)
}

// Int32.add adds delta to i atomically, returning
// the new updated value.
// This operation wraps around in the usual
// two's-complement way.
//go:nosplit
export function (mutable i: &Int32).add(delta: int32) -> int32 {
    return xaddint32(&i.value, delta)
}

// Int64 is an atomically accessed int64 value.
// 8-byte aligned on all platforms, unlike a regular int64.
// An Int64 must not be copied.
export struct Int64 {
    no_copy: NoCopy,
    _align64: Align64,
    value: int64,
}

// Int64.load accesses and returns the value atomically.
//go:nosplit
export function (mutable i: &Int64).load() -> int64 {
    return loadint64(&i.value)
}

// Int64.store updates the value atomically.
//go:nosplit
export function (mutable i: &Int64).store(value: int64) {
    storeint64(&i.value, value)
}

// Int64.compare_and_swap atomically compares i's value with old,
// and if they're equal, swaps i's value with new.
// It reports whether the swap ran.
//go:nosplit
export function (mutable i: &Int64).compare_and_swap(old: int64, new: int64) -> boolean {
    return casint64(&i.value, old, new)
}

// Int64.swap replaces i's value with new, returning
// i's value before the replacement.
//go:nosplit
export function (mutable i: &Int64).swap(new: int64) -> int64 {
    return xchgint64(&i.value, new)
}

// Int64.add adds delta to i atomically, returning
// the new updated value.
// This operation wraps around in the usual
// two's-complement way.
//go:nosplit
export function (mutable i: &Int64).add(delta: int64) -> int64 {
    return xaddint64(&i.value, delta)
}

// Uint8 is an atomically accessed uint8 value.
// A Uint8 must not be copied.
export struct Uint8 {
    no_copy: NoCopy,
    value: uint8,
}

// Uint8.load accesses and returns the value atomically.
//go:nosplit
export function (mutable u: &Uint8).load() -> uint8 {
    return load8(&u.value)
}

// Uint8.store updates the value atomically.
//go:nosplit
export function (mutable u: &Uint8).store(value: uint8) {
    store8(&u.value, value)
}

// Uint8.and takes value and performs a bit-wise
// "and" operation with the value of u, storing
// the result into u.
// The full process is performed atomically.
//go:nosplit
export function (mutable u: &Uint8).and(value: uint8) {
    and8(&u.value, value)
}

// Uint8.or takes value and performs a bit-wise
// "or" operation with the value of u, storing
// the result into u.
// The full process is performed atomically.
//go:nosplit
export function (mutable u: &Uint8).or(value: uint8) {
    or8(&u.value, value)
}

// Bool is an atomically accessed bool value.
// A Bool must not be copied.
export struct Bool {
    u: Uint8,
}

// Bool.load accesses and returns the value atomically.
//go:nosplit
export function (mutable b: &Bool).load() -> boolean {
    return b.u.load() != 0
}

// Bool.store updates the value atomically.
//go:nosplit
export function (mutable b: &Bool).store(value: boolean) {
    let mutable s = 0 as uint8
    if value {
        s = 1
    }
    b.u.store(s)
}

// Uint32 is an atomically accessed uint32 value.
// A Uint32 must not be copied.
export struct Uint32 {
    no_copy: NoCopy,
    value: uint32,
}

// Uint32.load accesses and returns the value atomically.
//go:nosplit
export function (mutable u: &Uint32).load() -> uint32 {
    return load(&u.value)
}

// Uint32.load_acquire is a partially unsynchronized version
// of Load that relaxes ordering constraints. Other threads
// may observe operations that precede this operation to
// occur after it, but no operation that occurs after it
// on this thread can be observed to occur before it.
// WARNING: Use sparingly and with great care.
//go:nosplit
export function (mutable u: &Uint32).load_acquire() -> uint32 {
    return load_acq(&u.value)
}

// Uint32.store updates the value atomically.
//go:nosplit
export function (mutable u: &Uint32).store(value: uint32) {
    store(&u.value, value)
}

// Uint32.store_release is a partially unsynchronized version
// of Store that relaxes ordering constraints. Other threads
// may observe operations that occur after this operation to
// precede it, but no operation that precedes it
// on this thread can be observed to occur after it.
// WARNING: Use sparingly and with great care.
//go:nosplit
export function (mutable u: &Uint32).store_release(value: uint32) {
    store_rel(&u.value, value)
}

// Uint32.compare_and_swap atomically compares u's value with old,
// and if they're equal, swaps u's value with new.
// It reports whether the swap ran.
//go:nosplit
export function (mutable u: &Uint32).compare_and_swap(old: uint32, new: uint32) -> boolean {
    return cas(&u.value, old, new)
}

// Uint32.compare_and_swap_release is a partially unsynchronized version
// of Cas that relaxes ordering constraints. Other threads
// may observe operations that occur after this operation to
// precede it, but no operation that precedes it
// on this thread can be observed to occur after it.
// It reports whether the swap ran.
// WARNING: Use sparingly and with great care.
//go:nosplit
export function (mutable u: &Uint32).compare_and_swap_release(old: uint32, new: uint32) -> boolean {
    return cas_rel(&u.value, old, new)
}

// Uint32.swap replaces u's value with new, returning
// u's value before the replacement.
//go:nosplit
export function (mutable u: &Uint32).swap(value: uint32) -> uint32 {
    return xchg(&u.value, value)
}

// Uint32.and takes value and performs a bit-wise
// "and" operation with the value of u, storing
// the result into u.
// The full process is performed atomically.
//go:nosplit
export function (mutable u: &Uint32).and(value: uint32) {
    and_also(&u.value, value)
}

// Uint32.or takes value and performs a bit-wise
// "or" operation with the value of u, storing
// the result into u.
// The full process is performed atomically.
//go:nosplit
export function (mutable u: &Uint32).or(value: uint32) {
    or_else(&u.value, value)
}

// Uint32.add adds delta to u atomically, returning
// the new updated value.
// This operation wraps around in the usual
// two's-complement way.
//go:nosplit
export function (mutable u: &Uint32).add(delta: int32) -> uint32 {
    return xadd(&u.value, delta)
}

// Uint64 is an atomically accessed uint64 value.
// 8-byte aligned on all platforms, unlike a regular uint64.
// A Uint64 must not be copied.
export struct Uint64 {
    no_copy: NoCopy,
    _align64: Align64,
    value: uint64,
}

// Uint64.load accesses and returns the value atomically.
//go:nosplit
export function (mutable u: &Uint64).load() -> uint64 {
    return load64(&u.value)
}

// Uint64.store updates the value atomically.
//go:nosplit
export function (mutable u: &Uint64).store(value: uint64) {
    store64(&u.value, value)
}

// Uint64.compare_and_swap atomically compares u's value with old,
// and if they're equal, swaps u's value with new.
// It reports whether the swap ran.
//go:nosplit
export function (mutable u: &Uint64).compare_and_swap(old: uint64, new: uint64) -> boolean {
    return cas64(&u.value, old, new)
}

// Uint64.swap replaces u's value with new, returning
// u's value before the replacement.
//go:nosplit
export function (mutable u: &Uint64).swap(value: uint64) -> uint64 {
    return xchg64(&u.value, value)
}

// Uint64.add adds delta to u atomically, returning
// the new updated value.
// This operation wraps around in the usual
// two's-complement way.
//go:nosplit
export function (mutable u: &Uint64).add(delta: int64) -> uint64 {
    return xadd64(&u.value, delta)
}

// Uintptr is an atomically accessed uintptr value.
// A Uintptr must not be copied.
export struct Uintptr {
    no_copy: NoCopy,
    value: uintptr,
}

// Uintptr.load accesses and returns the value atomically.
//go:nosplit
export function (mutable u: &Uintptr).load() -> uintptr {
    return loaduintptr(&u.value)
}

// Uintptr.load_acquire is a partially unsynchronized version
// of Load that relaxes ordering constraints. Other threads
// may observe operations that precede this operation to
// occur after it, but no operation that occurs after it
// on this thread can be observed to occur before it.
// WARNING: Use sparingly and with great care.
//go:nosplit
export function (mutable u: &Uintptr).load_acquire() -> uintptr {
    return load_acquintptr(&u.value)
}

// Uintptr.store updates the value atomically.
//go:nosplit
export function (mutable u: &Uintptr).store(value: uintptr) {
    storeuintptr(&u.value, value)
}

// Uintptr.store_release is a partially unsynchronized version
// of Store that relaxes ordering constraints. Other threads
// may observe operations that occur after this operation to
// precede it, but no operation that precedes it
// on this thread can be observed to occur after it.
// WARNING: Use sparingly and with great care.
//go:nosplit
export function (mutable u: &Uintptr).store_release(value: uintptr) {
    store_reluintptr(&u.value, value)
}

// Uintptr.compare_and_swap atomically compares u's value with old,
// and if they're equal, swaps u's value with new.
// It reports whether the swap ran.
//go:nosplit
export function (mutable u: &Uintptr).compare_and_swap(old: uintptr, new: uintptr) -> boolean {
    return casuintptr(&u.value, old, new)
}

// Uintptr.swap replaces u's value with new, returning
// u's value before the replacement.
//go:nosplit
export function (mutable u: &Uintptr).swap(value: uintptr) -> uintptr {
    return xchguintptr(&u.value, value)
}

// Uintptr.add adds delta to u atomically, returning
// the new updated value.
// This operation wraps around in the usual
// two's-complement way.
//go:nosplit
export function (mutable u: &Uintptr).add(delta: uintptr) -> uintptr {
    return xadduintptr(&u.value, delta)
}

// Float64 is an atomically accessed float64 value.
// 8-byte aligned on all platforms, unlike a regular float64.
// A Float64 must not be copied.
export struct Float64 {
    u: Uint64,
}

// Float64.load accesses and returns the value atomically.
//go:nosplit
export function (mutable f: &Float64).load() -> float {
    let mutable r = f.u.load()
    return *((&r) as unsafe::Pointer as &float)
}

// Float64.store updates the value atomically.
//go:nosplit
export function (mutable f: &Float64).store(mutable value: float) {
    f.u.store(*((&value) as unsafe::Pointer as &uint64))
}

// UnsafePointer is an atomically accessed unsafe.Pointer value.
// Note that because of the atomicity guarantees, stores to values
// of this type never trigger a write barrier, and the relevant
// methods are suffixed with "NoWB" to indicate that explicitly.
// As a result, this type should be used carefully, and sparingly,
// mostly with values that do not live in the Go heap anyway.
// An UnsafePointer must not be copied.
export struct UnsafePointer {
    no_copy: NoCopy,
    value: unsafe::Pointer,
}

// UnsafePointer.load accesses and returns the value atomically.
//go:nosplit
export function (mutable u: &UnsafePointer).load() -> unsafe::Pointer {
    return loadp((&u.value) as unsafe::Pointer)
}

// UnsafePointer.store_no_wb updates the value atomically.
// WARNING: As the name implies this operation does *not*
// perform a write barrier on value, and so this operation may
// hide pointers from the GC. Use with care and sparingly.
// It is safe to use with values not found in the Go heap.
// Prefer Store instead.
//go:nosplit
export function (mutable u: &UnsafePointer).store_no_wb(value: unsafe::Pointer) {
    storep_no_wb((&u.value) as unsafe::Pointer, value)
}

// UnsafePointer.store updates the value atomically.
export function (mutable u: &UnsafePointer).store(value: unsafe::Pointer) {
    store_pointer(&u.value, value)
}

// provided by runtime
//go:linkname store_pointer internal/runtime/atomic.storePointer
extern function store_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer)

// UnsafePointer.compare_and_swap_no_wb atomically (with respect to other methods)
// compares u's value with old, and if they're equal,
// swaps u's value with new.
// It reports whether the swap ran.
// WARNING: As the name implies this operation does *not*
// perform a write barrier on value, and so this operation may
// hide pointers from the GC. Use with care and sparingly.
// It is safe to use with values not found in the Go heap.
// Prefer CompareAndSwap instead.
//go:nosplit
export function (mutable u: &UnsafePointer).compare_and_swap_no_wb(old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    return casp1(&u.value, old, new)
}

// UnsafePointer.compare_and_swap atomically compares u's value with old,
// and if they're equal, swaps u's value with new.
// It reports whether the swap ran.
export function (mutable u: &UnsafePointer).compare_and_swap(old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    return cas_pointer(&u.value, old, new)
}

//go:linkname cas_pointer internal/runtime/atomic.casPointer
extern function cas_pointer(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean

// Pointer is an atomic pointer of type *T.
export struct Pointer<T> {
    u: UnsafePointer,
}

// Pointer.load accesses and returns the value atomically.
//go:nosplit
export function (mutable p: &Pointer<T>).load() -> &T {
    return p.u.load() as &T
}

// Pointer.store_no_wb updates the value atomically.
// WARNING: As the name implies this operation does *not*
// perform a write barrier on value, and so this operation may
// hide pointers from the GC. Use with care and sparingly.
// It is safe to use with values not found in the Go heap.
// Prefer Store instead.
//go:nosplit
export function (mutable p: &Pointer<T>).store_no_wb(value: &T) {
    p.u.store_no_wb(value as unsafe::Pointer)
}

// Pointer.store updates the value atomically.
//go:nosplit
export function (mutable p: &Pointer<T>).store(value: &T) {
    p.u.store(value as unsafe::Pointer)
}

// Pointer.compare_and_swap_no_wb atomically (with respect to other methods)
// compares u's value with old, and if they're equal,
// swaps u's value with new.
// It reports whether the swap ran.
// WARNING: As the name implies this operation does *not*
// perform a write barrier on value, and so this operation may
// hide pointers from the GC. Use with care and sparingly.
// It is safe to use with values not found in the Go heap.
// Prefer CompareAndSwap instead.
//go:nosplit
export function (mutable p: &Pointer<T>).compare_and_swap_no_wb(old: &T, new: &T) -> boolean {
    return p.u.compare_and_swap_no_wb(old as unsafe::Pointer, new as unsafe::Pointer)
}

// Pointer.compare_and_swap atomically (with respect to other methods)
// compares u's value with old, and if they're equal,
// swaps u's value with new.
// It reports whether the swap ran.
export function (mutable p: &Pointer<T>).compare_and_swap(old: &T, new: &T) -> boolean {
    return p.u.compare_and_swap(old as unsafe::Pointer, new as unsafe::Pointer)
}

// NoCopy may be embedded into structs which must not be copied
// after the first use.
// See https://golang.org/issues/8005#issuecomment-190753527
// for details.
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
