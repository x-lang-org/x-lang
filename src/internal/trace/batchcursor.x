// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/batchcursor.go
module trace

import cmp
import encoding.binary
import fmt
import internal.trace.tracev2

struct BatchCursor {
    m: ThreadID,
    last_ts: Time,
    idx: integer,
    data_off: integer,
    ev: BaseEvent,
}

function (mutable b: &BatchCursor).next_event(batches: [Batch], freq: Frequency) -> (boolean, Error) {
    let mutable err: Error = nil
    while b.idx < batches.length() and batches[b.idx].data.length() == b.data_off {
        b.idx += 1
        b.data_off = 0
        b.last_ts = 0
    }
    if b.idx == batches.length() {
        return (false, nil)
    }
    if b.last_ts == 0 {
        b.last_ts = freq.mul(batches[b.idx].time)
    }
    let mutable n: integer = 0
    let mutable tsdiff: Timestamp = 0
    (n, tsdiff, err) = read_timed_base_event(batches[b.idx].data[b.data_off..], &b.ev)
    if err != nil {
        return (false, err)
    }
    b.ev.time = freq.mul(tsdiff) + b.last_ts
    b.last_ts = b.ev.time
    b.data_off += n
    return (true, nil)
}

function (b: &BatchCursor).compare(a: &BatchCursor) -> integer {
    return cmp::compare(b.ev.time, a.ev.time)
}

// read_timed_base_event reads out the raw event data from b
// into e. It does not try to interpret the arguments
// but it does validate that the event is a regular
// event with a timestamp (vs. a structural event).
// It requires that the event its reading be timed, which must
// be the case for every event in a plain EventBatch.
function read_timed_base_event(b: [byte], mutable e: &BaseEvent) -> (integer, Timestamp, Error) {
    let typ = b[0] as tracev2::EventType
    let mutable specs = tracev2::specs()
    if typ as integer >= specs.length() {
        return (0, 0, fmt::errorf("found invalid event type: %v", typ))
    }
    e.typ = typ
    let spec = &specs[typ]
    if spec.args.length() == 0 or not spec.is_timed_event {
        return (0, 0, fmt::errorf("found event without a timestamp: type=%v", typ))
    }
    let mutable n = 1
    let (ts, nb) = binary::uvarint(b[n..])
    if nb <= 0 {
        return (0, 0, fmt::errorf("found invalid uvarint for timestamp"))
    }
    n += nb
    {
        let mutable i = 0
        while i < spec.args.length() - 1 {
            let (arg, nb) = binary::uvarint(b[n..])
            if nb <= 0 {
                return (0, 0, fmt::errorf("found invalid uvarint"))
            }
            e.args[i] = arg
            n += nb
            i += 1
        }
    }
    return (n, ts as Timestamp, nil)
}

function heap_insert(mutable heap: [&BatchCursor], bc: &BatchCursor) -> [&BatchCursor] {
    heap = heap.appending(bc)
    heap_sift_up(heap, heap.length() - 1)
    return heap
}

function heap_update(heap: [&BatchCursor], i: integer) {
    if heap_sift_up(heap, i) != i {
        return
    }
    heap_sift_down(heap, i)
}

function heap_remove(mutable heap: [&BatchCursor], mutable i: integer) -> [&BatchCursor] {
    while i > 0 {
        (heap[(i - 1) / 2], heap[i]) = (heap[i], heap[(i - 1) / 2])
        i = (i - 1) / 2
    }
    (heap[0], heap[heap.length() - 1]) = (heap[heap.length() - 1], heap[0])
    heap = heap[..<heap.length() - 1]
    heap_sift_down(heap, 0)
    return heap
}

function heap_sift_up(mutable heap: [&BatchCursor], mutable i: integer) -> integer {
    while i > 0 and heap[(i - 1) / 2].ev.time > heap[i].ev.time {
        (heap[(i - 1) / 2], heap[i]) = (heap[i], heap[(i - 1) / 2])
        i = (i - 1) / 2
    }
    return i
}

function heap_sift_down(mutable heap: [&BatchCursor], mutable i: integer) -> integer {
    loop {
        let m = min3(heap, i, 2 * i + 1, 2 * i + 2)
        if m == i {
            break
        }
        (heap[i], heap[m]) = (heap[m], heap[i])
        i = m
    }
    return i
}

function min3(b: [&BatchCursor], i0: integer, i1: integer, i2: integer) -> integer {
    let mutable min_idx = i0
    let mutable min_t = MAX_TIME
    if i0 < b.length() {
        min_t = b[i0].ev.time
    }
    if i1 < b.length() {
        {
            let t = b[i1].ev.time
            if t < min_t {
                min_t = t
                min_idx = i1
            }
        }
    }
    if i2 < b.length() {
        {
            let t = b[i2].ev.time
            if t < min_t {
                min_t = t
                min_idx = i2
            }
        }
    }
    return min_idx
}
