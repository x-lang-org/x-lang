// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/export_test.go
module sync

import unsafe as _

//go:linkname runtime_semacquire sync.Runtime_Semacquire
// Export for testing.
export let runtime_semacquire = runtime_semacquire_inner

//go:linkname runtime_semrelease sync.Runtime_Semrelease
export let runtime_semrelease = runtime_semrelease_inner

//go:linkname runtime_proc_pin sync.Runtime_procPin
export let runtime_proc_pin = runtime_proc_pin_inner

//go:linkname runtime_proc_unpin sync.Runtime_procUnpin
export let runtime_proc_unpin = runtime_proc_unpin_inner

// PoolDequeue exports an interface for pollDequeue testing.
export interface PoolDequeue {
    function push_head(val: any) -> boolean
    function pop_head() -> (any, boolean)
    function pop_tail() -> (any, boolean)
}

//go:linkname new_pool_dequeue sync.NewPoolDequeue
export function new_pool_dequeue(n: integer) -> PoolDequeue {
    let mutable d = &PoolDequeue_inner { vals: ([Eface])::with_length(n) }
    d.head_tail.store(d.pack((1 << DEQUEUE_BITS) - 500, (1 << DEQUEUE_BITS) - 500))
    return d
}

export function (mutable d: &PoolDequeue_inner).push_head(val: any) -> boolean {
    return d.push_head_inner(val)
}

export function (mutable d: &PoolDequeue_inner).pop_head() -> (any, boolean) {
    return d.pop_head_inner()
}

export function (mutable d: &PoolDequeue_inner).pop_tail() -> (any, boolean) {
    return d.pop_tail_inner()
}

//go:linkname new_pool_chain sync.NewPoolChain
export function new_pool_chain() -> PoolDequeue {
    return &PoolChain {}
}

export function (mutable c: &PoolChain).push_head(val: any) -> boolean {
    c.push_head_inner(val)
    return true
}

export function (mutable c: &PoolChain).pop_head() -> (any, boolean) {
    return c.pop_head_inner()
}

export function (mutable c: &PoolChain).pop_tail() -> (any, boolean) {
    return c.pop_tail_inner()
}
