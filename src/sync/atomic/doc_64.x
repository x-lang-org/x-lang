// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(386 || arm || mips || mipsle)

// Translated from go1.27.5 src/sync/atomic/doc_64.go
module atomic

import unsafe as _

//go:linkname swap_int64 sync/atomic.SwapInt64
// swap_int64 atomically stores new into *addr and returns the previous *addr value.
// Consider using the more ergonomic and less error-prone `Int64.swap` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function swap_int64(addr: &int64, new: int64) -> int64

//go:linkname swap_uint64 sync/atomic.SwapUint64
// swap_uint64 atomically stores new into *addr and returns the previous *addr value.
// Consider using the more ergonomic and less error-prone `Uint64.swap` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function swap_uint64(addr: &uint64, new: uint64) -> uint64

//go:linkname compare_and_swap_int64 sync/atomic.CompareAndSwapInt64
// compare_and_swap_int64 executes the compare-and-swap operation for an int64 value.
// Consider using the more ergonomic and less error-prone `Int64.compare_and_swap` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function compare_and_swap_int64(addr: &int64, old: int64, new: int64) -> boolean

//go:linkname compare_and_swap_uint64 sync/atomic.CompareAndSwapUint64
// compare_and_swap_uint64 executes the compare-and-swap operation for a uint64 value.
// Consider using the more ergonomic and less error-prone `Uint64.compare_and_swap` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function compare_and_swap_uint64(addr: &uint64, old: uint64, new: uint64) -> boolean

//go:linkname add_int64 sync/atomic.AddInt64
// add_int64 atomically adds delta to *addr and returns the new value.
// Consider using the more ergonomic and less error-prone `Int64.add` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function add_int64(addr: &int64, delta: int64) -> int64

//go:linkname add_uint64 sync/atomic.AddUint64
// add_uint64 atomically adds delta to *addr and returns the new value.
// To subtract a signed positive constant value c from x, do AddUint64(&x, ^uint64(c-1)).
// In particular, to decrement x, do AddUint64(&x, ^uint64(0)).
// Consider using the more ergonomic and less error-prone `Uint64.add` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function add_uint64(addr: &uint64, delta: uint64) -> uint64

//go:linkname and_int64 sync/atomic.AndInt64
// and_int64 atomically performs a bitwise AND operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Int64.and` instead.
//go:noescape
export extern function and_int64(addr: &int64, mask: int64) -> int64

//go:linkname and_uint64 sync/atomic.AndUint64
// and_uint64 atomically performs a bitwise AND operation on *addr using the bitmask provided as mask
// and returns the old.
// Consider using the more ergonomic and less error-prone `Uint64.and` instead.
//go:noescape
export extern function and_uint64(addr: &uint64, mask: uint64) -> uint64

//go:linkname or_int64 sync/atomic.OrInt64
// or_int64 atomically performs a bitwise OR operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Int64.or` instead.
//go:noescape
export extern function or_int64(addr: &int64, mask: int64) -> int64

//go:linkname or_uint64 sync/atomic.OrUint64
// or_uint64 atomically performs a bitwise OR operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Uint64.or` instead.
//go:noescape
export extern function or_uint64(addr: &uint64, mask: uint64) -> uint64

//go:linkname load_int64 sync/atomic.LoadInt64
// load_int64 atomically loads *addr.
// Consider using the more ergonomic and less error-prone `Int64.load` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function load_int64(addr: &int64) -> int64

//go:linkname load_uint64 sync/atomic.LoadUint64
// load_uint64 atomically loads *addr.
// Consider using the more ergonomic and less error-prone `Uint64.load` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function load_uint64(addr: &uint64) -> uint64

//go:linkname store_int64 sync/atomic.StoreInt64
// store_int64 atomically stores val into *addr.
// Consider using the more ergonomic and less error-prone `Int64.store` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function store_int64(addr: &int64, val: int64)

//go:linkname store_uint64 sync/atomic.StoreUint64
// store_uint64 atomically stores val into *addr.
// Consider using the more ergonomic and less error-prone `Uint64.store` instead
// (particularly if you target 32-bit platforms; see the bugs section).
//go:noescape
export extern function store_uint64(addr: &uint64, val: uint64)
