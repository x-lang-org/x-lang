// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This implements the write barrier buffer. The write barrier itself
// is gcWriteBarrier and is implemented in assembly.
//
// See mbarrier.go for algorithmic details on the write barrier. This
// file deals only with the buffer.
//
// The write barrier has a fast path and a slow path. The fast path
// simply enqueues to a per-P write barrier buffer. It's written in
// assembly and doesn't clobber any general purpose registers, so it
// doesn't have the usual overheads of a Go call.
//
// When the buffer fills up, the write barrier invokes the slow path
// (wbBufFlush) to flush the buffer to the GC work queues. In this
// path, since the compiler didn't spill registers, we spill *all*
// registers and disallow any GC safe points that could observe the
// stack frame (since we don't know the types of the spilled
// registers).

// Translated from go1.27.5 src/runtime/mwbbuf.go
module runtime

import internal.goarch
import internal.runtime.atomic
import unsafe

// TEST_SMALL_BUF forces a small write barrier buffer to stress write
// barrier flushing.
const TEST_SMALL_BUF = false

// WbBuf is a per-P buffer of pointers queued by the write barrier.
// This buffer is flushed to the GC workbufs when it fills up and on
// various GC transitions.
// This is closely related to a "sequential store buffer" (SSB),
// except that SSBs are usually used for maintaining remembered sets,
// while this is used for marking.
struct WbBuf {
    next: uintptr,
    end: uintptr,
    buf: [uintptr; WB_BUF_ENTRIES],
}

// WB_BUF_ENTRIES is the maximum number of pointers that can be
// stored in the write barrier buffer.
// This trades latency for throughput amortization. Higher
// values amortize flushing overhead more, but increase the
// latency of flushing. Higher values also increase the cache
// footprint of the buffer.
// TODO: What is the latency cost of this? Tune this value.
const WB_BUF_ENTRIES = 512

// Maximum number of entries that we need to ask from the
// buffer in a single call.
const WB_MAX_ENTRIES_PER_CALL = 8

// WbBuf.reset empties b by resetting its next and end pointers.
function (mutable b: &WbBuf).reset() {
    let start = (&b.buf[0]) as unsafe::Pointer as uintptr
    b.next = start
    if TEST_SMALL_BUF {
        b.end = (&b.buf[WB_MAX_ENTRIES_PER_CALL + 1]) as unsafe::Pointer as uintptr
    } else {
        b.end = start + (b.buf.length() as uintptr) * unsafe::sizeof(b.buf[0])
    }
    if (b.end - b.next) % unsafe::sizeof(b.buf[0]) != 0 {
        throw("bad write barrier buffer bounds")
    }
}

// WbBuf.discard resets b's next pointer, but not its end pointer.
// This must be nosplit because it's called by wbBufFlush.
//go:nosplit
function (mutable b: &WbBuf).discard() {
    b.next = (&b.buf[0]) as unsafe::Pointer as uintptr
}

// WbBuf.empty reports whether b contains no pointers.
function (mutable b: &WbBuf).empty() -> boolean {
    return b.next == (&b.buf[0]) as unsafe::Pointer as uintptr
}

// getX returns space in the write barrier buffer to store X pointers.
// getX will flush the buffer if necessary. Callers should use this as:
// buf := &getg().m.p.ptr().wbBuf
// p := buf.get2()
// p[0], p[1] = old, new
// ... actual memory write ...
// The caller must ensure there are no preemption points during the
// above sequence. There must be no preemption points while buf is in
// use because it is a per-P resource. There must be no preemption
// points between the buffer put and the write to memory because this
// could allow a GC phase change, which could result in missed write
// barriers.
// getX must be nowritebarrierrec to because write barriers here would
// corrupt the write barrier buffer. It (and everything it calls, if
// it called anything) has to be nosplit to avoid scheduling on to a
// different P and a different buffer.
//go:nowritebarrierrec
//go:nosplit
function (mutable b: &WbBuf).get1() -> &[uintptr; 1] {
    if b.next + goarch::PTR_SIZE > b.end {
        wb_buf_flush()
    }
    let p = b.next as unsafe::Pointer as &[uintptr; 1]
    b.next += goarch::PTR_SIZE
    return p
}

//go:nowritebarrierrec
//go:nosplit
function (mutable b: &WbBuf).get2() -> &[uintptr; 2] {
    if b.next + 2 * goarch::PTR_SIZE > b.end {
        wb_buf_flush()
    }
    let p = b.next as unsafe::Pointer as &[uintptr; 2]
    b.next += 2 * goarch::PTR_SIZE
    return p
}

//go:linkname wb_buf_flush runtime.wbBufFlush
// wb_buf_flush flushes the current P's write barrier buffer to the GC
// workbufs.
// This must not have write barriers because it is part of the write
// barrier implementation.
// This and everything it calls must be nosplit because 1) the stack
// contains untyped slots from gcWriteBarrier and 2) there must not be
// a GC safe point between the write barrier test in the caller and
// flushing the buffer.
// TODO: A "go:nosplitrec" annotation would be perfect for this.
//go:nowritebarrierrec
//go:nosplit
function wb_buf_flush() {
    if getg().m.dying > 0 {
        getg().m.p.ptr().wb_buf.discard()
        return
    }
    systemstack(function() {
        wb_buf_flush1(getg().m.p.ptr())
    })
}

//go:linkname wb_buf_flush1 runtime.wbBufFlush1
// wb_buf_flush1 flushes p's write barrier buffer to the GC work queue.
// This must not have write barriers because it is part of the write
// barrier implementation, so this may lead to infinite loops or
// buffer corruption.
// This must be non-preemptible because it uses the P's workbuf.
//go:nowritebarrierrec
//go:systemstack
function wb_buf_flush1(mutable pp: &P) {
    let start = (&pp.wb_buf.buf[0]) as unsafe::Pointer as uintptr
    let n = (pp.wb_buf.next - start) / unsafe::sizeof(pp.wb_buf.buf[0])
    let mutable ptrs = pp.wb_buf.buf[..<n]
    pp.wb_buf.next = 0
    if use_checkmark {
        for ptr in ptrs {
            shade(ptr)
        }
        pp.wb_buf.reset()
        return
    }
    let mutable gcw = &pp.gcw
    let mutable pos = 0
    for ptr in ptrs {
        if ptr < MIN_LEGAL_POINTER {
            continue
        }
        if try_defer_to_span_scan(ptr, gcw) {
            continue
        }
        let (obj, mutable span, obj_index) = find_object(ptr, 0, 0)
        if obj == 0 {
            continue
        }
        let mbits = span.mark_bits_for_index(obj_index)
        if mbits.is_marked() {
            continue
        }
        mbits.set_marked()
        let (mutable arena, page_idx, page_mask) = page_index_of(span.base())
        if arena.page_marks[page_idx] & page_mask == 0 {
            atomic::or8(&arena.page_marks[page_idx], page_mask)
        }
        if span.spanclass.noscan() {
            gcw.bytes_marked += span.elemsize as uint64
            continue
        }
        ptrs[pos] = obj
        pos += 1
    }
    gcw.put_obj_batch(ptrs[..<pos])
    pp.wb_buf.reset()
}
