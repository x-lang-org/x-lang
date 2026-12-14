// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/batchcursor_test.go
module trace

import fmt
import strings
import testing
import slices

export function test_heap(mutable t: &testing::T) {
    let mutable heap: [&BatchCursor] = nil
    check_heap(t, heap)
    heap = heap_insert(heap, make_batch_cursor(5))
    check_heap(t, heap)
    {
        let mutable i = (-20) as int64
        while i < 20 {
            heap = heap_insert(heap, make_batch_cursor(i))
            check_heap(t, heap)
            i += 1
        }
    }
    for i in 0..<heap.length() {
        if heap[i].ev.time == 5 {
            heap[i].ev.time = -21
            heap_update(heap, i)
            break
        }
    }
    check_heap(t, heap)
    if heap[0].ev.time != -21 {
        t.common.fatalf("heap update failed, expected %d as heap min: %s", -21, heap_debug_string(heap))
    }
    heap[0].ev.time = -22
    heap_update(heap, 0)
    check_heap(t, heap)
    if heap[0].ev.time != -22 {
        t.common.fatalf("heap update failed, expected %d as heap min: %s", -22, heap_debug_string(heap))
    }
    heap[heap.length() - 1].ev.time = 21
    heap_update(heap, heap.length() - 1)
    check_heap(t, heap)
    if heap[heap.length() - 1].ev.time != 21 {
        t.common.fatalf("heap update failed, expected %d as heap min: %s", 21, heap_debug_string(heap))
    }
    heap[heap.length() - 1].ev.time = 7
    heap_update(heap, heap.length() - 1)
    check_heap(t, heap)
    if heap[heap.length() - 1].ev.time == 21 {
        t.common.fatalf("heap update failed, unexpected %d as heap min: %s", 21, heap_debug_string(heap))
    }
    for i in 0..<heap.length() {
        if heap[i].ev.time == 5 {
            heap = heap_remove(heap, i)
            break
        }
    }
    check_heap(t, heap)
    for i in 0..<heap.length() {
        if heap[i].ev.time == 5 {
            t.common.fatalf("failed to remove heap elem with time %d: %s", 5, heap_debug_string(heap))
        }
    }
    heap = heap_remove(heap, heap.length() - 1)
    check_heap(t, heap)
    let l = heap.length()
    let mutable removed: [&BatchCursor] = nil
    {
        let mutable i = 0
        while i < l {
            removed = removed.appending(heap[0])
            heap = heap_remove(heap, 0)
            check_heap(t, heap)
            i += 1
        }
    }
    if not slices::is_sorted_func(removed, &BatchCursor::compare) {
        t.common.fatalf("heap elements not removed in sorted order, got: %s", heap_debug_string(removed))
    }
}

function make_batch_cursor(v: int64) -> &BatchCursor {
    return &BatchCursor { ev: BaseEvent { time: v as Time } }
}

function heap_debug_string(heap: [&BatchCursor]) -> string {
    let mutable sb = strings::Builder {}
    fmt::fprintf(&sb, "[")
    for i in 0..<heap.length() {
        if i != 0 {
            fmt::fprintf(&sb, ", ")
        }
        fmt::fprintf(&sb, "%d", heap[i].ev.time)
    }
    fmt::fprintf(&sb, "]")
    return sb.string()
}

function check_heap(mutable t: &testing::T, mutable heap: [&BatchCursor]) {
    t.common.helper()
    for i in 0..<heap.length() {
        if i == 0 {
            continue
        }
        if heap[(i - 1) / 2].compare(heap[i]) > 0 {
            t.common.errorf("heap invariant not maintained between index %d and parent %d: %s", i, i / 2, heap_debug_string(heap))
        }
    }
    if t.common.failed() {
        t.common.fail_now()
    }
}
