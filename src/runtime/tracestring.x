// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace string management.

// Translated from go1.27.5 src/runtime/tracestring.go
module runtime

import internal.trace.tracev2

// TraceStringTable is map of string -> unique ID that also manages
// writing strings out into the trace.
// ID 0 is reserved for the empty string.
struct TraceStringTable {
    lock: Mutex,
    buf: &TraceBuf,
    tab: TraceMap,
}

// TraceStringTable.put adds a string to the table, emits it, and returns a unique ID for it.
function (mutable t: &TraceStringTable).put(gen: uintptr, mutable s: string) -> uint64 {
    if s.length() > tracev2::MAX_EVENT_TRAILER_DATA_SIZE {
        s = s[..<tracev2::MAX_EVENT_TRAILER_DATA_SIZE]
    }
    let ss = string_struct_of(&s)
    let (id, added) = t.tab.put(ss.str, ss.len as uintptr)
    if added {
        systemstack(function() {
            t.write_string(gen, id, s)
        })
    }
    return id
}

// TraceStringTable.emit emits a string and creates an ID for it, but doesn't add it to the table. Returns the ID.
function (mutable t: &TraceStringTable).emit(gen: uintptr, s: string) -> uint64 {
    if s.length() == 0 {
        return 0
    }
    let id = t.tab.steal_id()
    systemstack(function() {
        t.write_string(gen, id, s)
    })
    return id
}

// TraceStringTable.write_string writes the string to t.buf.
// Must run on the systemstack because it acquires t.lock.
//go:systemstack
function (mutable t: &TraceStringTable).write_string(gen: uintptr, id: uint64, mutable s: string) {
    if s.length() > tracev2::MAX_EVENT_TRAILER_DATA_SIZE {
        s = s[..<tracev2::MAX_EVENT_TRAILER_DATA_SIZE]
    }
    lock(&t.lock)
    let mutable w = unsafe_trace_writer(gen, t.buf)
    let mutable flushed: boolean = false
    (w, flushed) = w.ensure(2 + 2 * TRACE_BYTES_PER_NUMBER + s.length())
    if flushed {
        w.trace_buf.byte(tracev2::EV_STRINGS as byte)
    }
    w.trace_buf.byte(tracev2::EV_STRING as byte)
    w.trace_buf.varint(id)
    w.trace_buf.varint(s.length() as uint64)
    w.trace_buf.string_data(s)
    t.buf = w.trace_buf
    unlock(&t.lock)
}

// TraceStringTable.reset clears the string table and flushes any buffers it has.
// Must be called only once the caller is certain nothing else will be
// added to this table.
function (mutable t: &TraceStringTable).reset(gen: uintptr) {
    if t.buf != nil {
        systemstack(function() {
            lock(&trace.lock)
            trace_buf_flush(t.buf, gen)
            unlock(&trace.lock)
        })
        t.buf = nil
    }
    t.tab.reset()
}
