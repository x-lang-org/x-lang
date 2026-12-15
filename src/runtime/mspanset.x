// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/mspanset.x
module runtime

import internal.cpu
import internal.goarch
import internal.runtime.atomic
import unsafe

// A spanSet is a set of *mspans.
// spanSet is safe for concurrent push and pop operations.
struct SpanSet {
    spine_lock: Mutex_inner,
    spine: AtomicSpanSetSpinePointer,
    spine_len: atomic::Uintptr,
    spine_cap: uintptr,
    index: AtomicHeadTailIndex,
}

const SPAN_SET_BLOCK_ENTRIES = 512

const SPAN_SET_INIT_SPINE_CAP = 256

struct SpanSetBlockHeader {
    lfnode: Lfnode,
    popped: atomic::Uint32,
}

struct SpanSetBlockHeader2 {
    span_set_block_header: SpanSetBlockHeader,
    pad: [byte; TAG_ALIGN_inner - unsafe::sizeof(SpanSetBlockHeader {})],
}

struct SpanSetBlock {
    span_set_block_header2: SpanSetBlockHeader2,
    spans: [AtomicMSpanPointer; SPAN_SET_BLOCK_ENTRIES],
}

// SpanSet.push adds span s to buffer b. push is safe to call concurrently
// with other push and pop operations.
function (mutable b: &SpanSet).push(s: &Mspan) {
    let cursor = (b.index.inc_tail().tail() - 1) as uintptr
    let top = cursor / SPAN_SET_BLOCK_ENTRIES
    let bottom = cursor % SPAN_SET_BLOCK_ENTRIES
    let mutable spine_len = b.spine_len.load()
    let mutable block: &SpanSetBlock = nil
    label 'retry:
    if top < spine_len {
        block = b.spine.load().lookup(top).load()
    } else {
        lock_inner(&b.spine_lock)
        spine_len = b.spine_len.load()
        if top < spine_len {
            unlock_inner(&b.spine_lock)
            jump 'retry
        }
        let mutable spine = b.spine.load()
        if spine_len == b.spine_cap {
            let mutable new_cap = b.spine_cap * 2
            if new_cap == 0 {
                new_cap = SPAN_SET_INIT_SPINE_CAP
            }
            let new_spine = persistentalloc(new_cap * goarch::PTR_SIZE, cpu::cache_line_size, &memstats.gc_misc_sys)
            if b.spine_cap != 0 {
                memmove_inner(new_spine, spine.p, b.spine_cap * goarch::PTR_SIZE)
            }
            spine = SpanSetSpinePointer { p: new_spine }
            b.spine.store_no_wb(spine)
            b.spine_cap = new_cap
        }
        block = span_set_block_pool.alloc()
        spine.lookup(top).store_no_wb(block)
        b.spine_len.store(spine_len + 1)
        unlock_inner(&b.spine_lock)
    }
    block.spans[bottom].store_no_wb(s)
}

// SpanSet.pop removes and returns a span from buffer b, or nil if b is empty.
// pop is safe to call concurrently with other pop and push operations.
function (mutable b: &SpanSet).pop() -> &Mspan {
    let mutable head: uint32 = 0
    let mutable tail: uint32 = 0
    let mutable backoff: uint32 = 0
    if GOARCH == "arm64" {
        backoff = 128
    }
    label 'claim_loop:
    loop {
        let mutable headtail = b.index.load()
        (head, tail) = headtail.split()
        if head >= tail {
            return nil
        }
        let spine_len = b.spine_len.load()
        if spine_len <= (head as uintptr) / SPAN_SET_BLOCK_ENTRIES {
            return nil
        }
        let want = head
        while want == head {
            if b.index.cas(headtail, make_head_tail_index(want + 1, tail)) {
                break 'claim_loop
            }
            procyield(backoff)
            backoff += backoff / 2
            headtail = b.index.load()
            (head, tail) = headtail.split()
        }
    }
    let top = head / SPAN_SET_BLOCK_ENTRIES
    let bottom = head % SPAN_SET_BLOCK_ENTRIES
    let mutable blockp = b.spine.load().lookup(top as uintptr)
    let mutable block = blockp.load()
    let mutable s = block.spans[bottom].load()
    while s == nil {
        s = block.spans[bottom].load()
    }
    block.spans[bottom].store_no_wb(nil)
    if block.span_set_block_header2.span_set_block_header.popped.add(1) == SPAN_SET_BLOCK_ENTRIES {
        blockp.store_no_wb(nil)
        span_set_block_pool.free(block)
    }
    return s
}

// SpanSet.reset resets a spanSet which is empty. It will also clean up
// any left over blocks.
// Throws if the buf is not empty.
// reset may not be called concurrently with any other operations
// on the span set.
function (mutable b: &SpanSet).reset() {
    let (head, tail) = b.index.load().split()
    if head < tail {
        print("head = ", head, ", tail = ", tail, "\n")
        throw("attempt to clear non-empty span set")
    }
    let top = head / SPAN_SET_BLOCK_ENTRIES
    if top as uintptr < b.spine_len.load() {
        let mutable blockp = b.spine.load().lookup(top as uintptr)
        let mutable block = blockp.load()
        if block != nil {
            if block.span_set_block_header2.span_set_block_header.popped.load() == 0 {
                throw("span set block with unpopped elements found in reset")
            }
            if block.span_set_block_header2.span_set_block_header.popped.load() == SPAN_SET_BLOCK_ENTRIES {
                throw("fully empty unfreed span set block found in reset")
            }
            blockp.store_no_wb(nil)
            span_set_block_pool.free(block)
        }
    }
    b.index.reset()
    b.spine_len.store(0)
}

// AtomicSpanSetSpinePointer is an atomically-accessed spanSetSpinePointer.
// It has the same semantics as atomic.UnsafePointer.
struct AtomicSpanSetSpinePointer {
    a: atomic::UnsafePointer,
}

// Loads the spanSetSpinePointer and returns it.
// It has the same semantics as atomic.UnsafePointer.
export function (mutable s: &AtomicSpanSetSpinePointer).load() -> SpanSetSpinePointer {
    return SpanSetSpinePointer { p: s.a.load() }
}

// Stores the spanSetSpinePointer.
// It has the same semantics as `atomic::UnsafePointer`.
export function (mutable s: &AtomicSpanSetSpinePointer).store_no_wb(p: SpanSetSpinePointer) {
    s.a.store_no_wb(p.p)
}

// SpanSetSpinePointer represents a pointer to a contiguous block of atomic.Pointer`SpanSetBlock`.
struct SpanSetSpinePointer {
    p: unsafe::Pointer,
}

// SpanSetSpinePointer.lookup returns &s[idx].
function (s: SpanSetSpinePointer).lookup(idx: uintptr) -> &atomic::Pointer<SpanSetBlock> {
    return add(s.p, goarch::PTR_SIZE * idx) as &atomic::Pointer<SpanSetBlock>
}

//x:linkname span_set_block_pool runtime.spanSetBlockPool
// span_set_block_pool is a global pool of spanSetBlocks.
let mutable span_set_block_pool: SpanSetBlockAlloc

// SpanSetBlockAlloc represents a concurrent pool of spanSetBlocks.
struct SpanSetBlockAlloc {
    stack: Lfstack,
}

// SpanSetBlockAlloc.alloc tries to grab a spanSetBlock out of the pool, and if it fails
// persistentallocs a new one and returns it.
function (mutable p: &SpanSetBlockAlloc).alloc() -> &SpanSetBlock {
    {
        let s = p.stack.pop() as &SpanSetBlock
        if s != nil {
            return s
        }
    }
    return persistentalloc(unsafe::sizeof(SpanSetBlock {}), max(cpu::cache_line_size, TAG_ALIGN_inner), &memstats.gc_misc_sys) as &SpanSetBlock
}

// SpanSetBlockAlloc.free returns a spanSetBlock back to the pool.
function (mutable p: &SpanSetBlockAlloc).free(mutable block: &SpanSetBlock) {
    block.span_set_block_header2.span_set_block_header.popped.store(0)
    p.stack.push(&block.span_set_block_header2.span_set_block_header.lfnode)
}

// HeadTailIndex represents a combined 32-bit head and 32-bit tail
// of a queue into a single 64-bit value.
type HeadTailIndex = uint64

//x:linkname make_head_tail_index runtime.makeHeadTailIndex
// make_head_tail_index creates a headTailIndex value from a separate
// head and tail.
function make_head_tail_index(head: uint32, tail: uint32) -> HeadTailIndex {
    return (((head as uint64) << 32) | (tail as uint64)) as HeadTailIndex
}

// HeadTailIndex.head returns the head of a headTailIndex value.
function (h: HeadTailIndex).head() -> uint32 {
    return (h >> 32) as uint32
}

// HeadTailIndex.tail returns the tail of a headTailIndex value.
function (h: HeadTailIndex).tail() -> uint32 {
    return h as uint32
}

// HeadTailIndex.split splits the headTailIndex value into its parts.
function (h: HeadTailIndex).split() -> (uint32, uint32) {
    return (h.head(), h.tail())
}

// AtomicHeadTailIndex is an atomically-accessed headTailIndex.
struct AtomicHeadTailIndex {
    u: atomic::Uint64,
}

// AtomicHeadTailIndex.load atomically reads a headTailIndex value.
function (mutable h: &AtomicHeadTailIndex).load() -> HeadTailIndex {
    return h.u.load() as HeadTailIndex
}

// AtomicHeadTailIndex.cas atomically compares-and-swaps a headTailIndex value.
function (mutable h: &AtomicHeadTailIndex).cas(old: HeadTailIndex, new: HeadTailIndex) -> boolean {
    return h.u.compare_and_swap(old as uint64, new as uint64)
}

// AtomicHeadTailIndex.inc_head atomically increments the head of a headTailIndex.
function (mutable h: &AtomicHeadTailIndex).inc_head() -> HeadTailIndex {
    return h.u.add(1 << 32) as HeadTailIndex
}

// AtomicHeadTailIndex.dec_head atomically decrements the head of a headTailIndex.
function (mutable h: &AtomicHeadTailIndex).dec_head() -> HeadTailIndex {
    return h.u.add(-(1 << 32)) as HeadTailIndex
}

// AtomicHeadTailIndex.inc_tail atomically increments the tail of a headTailIndex.
function (mutable h: &AtomicHeadTailIndex).inc_tail() -> HeadTailIndex {
    let ht = h.u.add(1) as HeadTailIndex
    if ht.tail() == 0 {
        print("runtime: head = ", ht.head(), ", tail = ", ht.tail(), "\n")
        throw("headTailIndex overflow")
    }
    return ht
}

// AtomicHeadTailIndex.reset clears the headTailIndex to (0, 0).
function (mutable h: &AtomicHeadTailIndex).reset() {
    h.u.store(0)
}

// AtomicMSpanPointer is an atomic.Pointer`Mspan`. Can't use generics because it's NotInHeap.
struct AtomicMSpanPointer {
    p: atomic::UnsafePointer,
}

// AtomicMSpanPointer.load returns the *mspan.
export function (mutable p: &AtomicMSpanPointer).load() -> &Mspan {
    return p.p.load() as &Mspan
}

// AtomicMSpanPointer.store_no_wb stores an *mspan.
export function (mutable p: &AtomicMSpanPointer).store_no_wb(s: &Mspan) {
    p.p.store_no_wb(s as unsafe::Pointer)
}
