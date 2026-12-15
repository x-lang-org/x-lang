// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file lives in the runtime package
// so we can get access to the runtime guts.
// The rest of the implementation of this test is in align_test.go.

// X 0.0.2 — src/runtime/align_runtime_test.x
module runtime

import unsafe

//x:linkname atomic_fields runtime.AtomicFields
// atomic_fields is the set of fields on which we perform 64-bit atomic
// operations (all the *64 operations in internal/runtime/atomic).
export let atomic_fields: [uintptr] = [
    unsafe::offsetof(M_inner {}.procid), unsafe::offsetof(ProfBuf_inner {}.overflow),
    unsafe::offsetof(ProfBuf_inner {}.overflow_time),
    unsafe::offsetof(HeapStatsDelta {}.tiny_alloc_count),
    unsafe::offsetof(HeapStatsDelta {}.small_alloc_count),
    unsafe::offsetof(HeapStatsDelta {}.small_free_count),
    unsafe::offsetof(HeapStatsDelta {}.large_alloc),
    unsafe::offsetof(HeapStatsDelta {}.large_alloc_count),
    unsafe::offsetof(HeapStatsDelta {}.large_free),
    unsafe::offsetof(HeapStatsDelta {}.large_free_count),
    unsafe::offsetof(HeapStatsDelta {}.committed),
    unsafe::offsetof(HeapStatsDelta {}.released), unsafe::offsetof(HeapStatsDelta {}.in_heap),
    unsafe::offsetof(HeapStatsDelta {}.in_stacks),
    unsafe::offsetof(HeapStatsDelta {}.in_work_bufs), unsafe::offsetof(Lfnode {}.next),
    unsafe::offsetof(Mstats {}.last_gc_nanotime), unsafe::offsetof(Mstats {}.last_gc_unix),
    unsafe::offsetof(WorkType {}.bytes_marked)
]

//x:linkname atomic_variables runtime.AtomicVariables
// atomic_variables is the set of global variables on which we perform
// 64-bit atomic operations.
export let atomic_variables: [unsafe::Pointer] = [
    (&ncgocall) as unsafe::Pointer, (&test_z64) as unsafe::Pointer,
    (&blockprofilerate) as unsafe::Pointer, (&mutexprofilerate) as unsafe::Pointer,
    (&gc_controller) as unsafe::Pointer, (&memstats) as unsafe::Pointer,
    (&sched) as unsafe::Pointer, (&ticks) as unsafe::Pointer, (&work) as unsafe::Pointer
]
