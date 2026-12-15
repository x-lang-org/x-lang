// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/profbuf.x
module runtime

import internal.runtime.atomic
import unsafe

// A profBuf is a lock-free buffer for profiling events,
// safe for concurrent use by one reader and one writer.
// The writer may be a signal handler running without a user g.
// The reader is assumed to be a user g.
// Each logged event corresponds to a fixed size header, a list of
// uintptrs (typically a stack), and exactly one unsafe.Pointer tag.
// The header and uintptrs are stored in the circular buffer data and the
// tag is stored in a circular buffer tags, running in parallel.
// In the circular buffer data, each event takes 2+hdrsize+stk.length()
// words: the value 2+hdrsize+stk.length(), then the time of the event, then
// hdrsize words giving the fixed-size header, and then stk.length() words
// for the stack.
// The current effective offsets into the tags and data circular buffers
// for reading and writing are stored in the high 30 and low 32 bits of r and w.
// The bottom bits of the high 32 are additional flag bits in w, unused in r.
// "Effective" offsets means the total number of reads or writes, mod 2^length.
// The offset in the buffer is the effective offset mod the length of the buffer.
// To make wraparound mod 2^length match wraparound mod length of the buffer,
// the length of the buffer must be a power of two.
// If the reader catches up to the writer, a flag passed to read controls
// whether the read blocks until more data is available. A read returns a
// pointer to the buffer data itself; the caller is assumed to be done with
// that data at the next read. The read offset rNext tracks the next offset to
// be returned by read. By definition, r ≤ rNext ≤ w (before wraparound),
// and rNext is only used by the reader, so it can be accessed without atomics.
// If the reader is blocked waiting for more data, the writer will wake it up if
// either the buffer is more than half full, or when the writer sets the eof
// marker or writes overflow entries (described below.)
// If the writer gets ahead of the reader, so that the buffer fills,
// future writes are discarded and replaced in the output stream by an
// overflow entry, which has size 2+hdrsize+1, time set to the time of
// the first discarded write, a header of all zeroed words, and a "stack"
// containing one word, the number of discarded writes.
// Between the time the buffer fills and the buffer becomes empty enough
// to hold more data, the overflow entry is stored as a pending overflow
// entry in the fields overflow and overflowTime. The pending overflow
// entry can be turned into a real record by either the writer or the
// reader. If the writer is called to write a new record and finds that
// the output buffer has room for both the pending overflow entry and the
// new record, the writer emits the pending overflow entry and the new
// record into the buffer. If the reader is called to read data and finds
// that the output buffer is empty but that there is a pending overflow
// entry, the reader will return a synthesized record for the pending
// overflow entry.
// Only the writer can create or add to a pending overflow entry, but
// either the reader or the writer can clear the pending overflow entry.
// A pending overflow entry is indicated by the low 32 bits of 'overflow'
// holding the number of discarded writes, and overflowTime holding the
// time of the first discarded write. The high 32 bits of 'overflow'
// increment each time the low 32 bits transition from zero to non-zero
// or vice versa. This sequence number avoids ABA problems in the use of
// compare-and-swap to coordinate between reader and writer.
// The overflowTime is only written when the low 32 bits of overflow are
// zero, that is, only when there is no pending overflow entry, in
// preparation for creating a new one. The reader can therefore fetch and
// clear the entry atomically using
// for {
// overflow = load(&b.overflow)
// if uint32(overflow) == 0 {
// // no pending entry
// break
// }
// time = load(&b.overflowTime)
// if cas(&b.overflow, overflow, ((overflow>>32)+1)<<32) {
// // pending entry cleared
// break
// }
// }
// if uint32(overflow) > 0 {
// emit entry for uint32(overflow), time
// }
struct ProfBuf_inner {
    r: ProfAtomic,
    w: ProfAtomic,
    overflow: atomic::Uint64,
    overflow_time: atomic::Uint64,
    eof: atomic::Uint32,
    hdrsize: uintptr,
    data: [uint64],
    tags: [unsafe::Pointer],
    r_next: ProfIndex,
    overflow_buf: [uint64],
    wait: Note,
}

// A profAtomic is the atomically-accessed word holding a profIndex.
type ProfAtomic = uint64

// A profIndex is the packet tag and data counts and flags bits, described above.
type ProfIndex = uint64

const PROF_READER_SLEEPING: ProfIndex = 1 << 32

const PROF_WRITE_EXTRA: ProfIndex = 1 << 33

function (x: &ProfAtomic).load() -> ProfIndex {
    return atomic::load64(x as &uint64) as ProfIndex
}

function (x: &ProfAtomic).store(new: ProfIndex) {
    atomic::store64(x as &uint64, new as uint64)
}

function (x: &ProfAtomic).cas(old: ProfIndex, new: ProfIndex) -> boolean {
    return atomic::cas64(x as &uint64, old as uint64, new as uint64)
}

function (x: ProfIndex).data_count() -> uint32 {
    return x as uint32
}

function (x: ProfIndex).tag_count() -> uint32 {
    return (x >> 34) as uint32
}

//x:linkname count_sub runtime.countSub
// count_sub subtracts two counts obtained from profIndex.dataCount or profIndex.tagCount,
// assuming that they are no more than 2^29 apart (guaranteed since they are never more than
// data.length() or tags.length() apart, respectively).
// tagCount wraps at 2^30, while dataCount wraps at 2^32.
// This function works for both.
function count_sub(x: uint32, y: uint32) -> integer {
    return ((((x - y) as int32) << 2) >> 2) as integer
}

// ProfIndex.add_counts_and_clear_flags returns the packed form of "x + (data, tag) - all flags".
function (x: ProfIndex).add_counts_and_clear_flags(data: integer, tag: integer) -> ProfIndex {
    return (((((x as uint64) >> 34) + ((((tag as uint32) << 2) >> 2) as uint64)) << 34) | (((x as uint32) + (data as uint32)) as uint64)) as ProfIndex
}

// ProfBuf.has_overflow reports whether b has any overflow records pending.
function (mutable b: &ProfBuf_inner).has_overflow() -> boolean {
    return b.overflow.load() as uint32 > 0
}

// ProfBuf.take_overflow consumes the pending overflow records, returning the overflow count
// and the time of the first overflow.
// When called by the reader, it is racing against incrementOverflow.
function (mutable b: &ProfBuf_inner).take_overflow() -> (uint32, uint64) {
    let mutable count: uint32 = 0
    let mutable time: uint64 = 0
    let mutable overflow = b.overflow.load()
    time = b.overflow_time.load()
    loop {
        count = overflow as uint32
        if count == 0 {
            time = 0
            break
        }
        if b.overflow.compare_and_swap(overflow, ((overflow >> 32) + 1) << 32) {
            break
        }
        overflow = b.overflow.load()
        time = b.overflow_time.load()
    }
    return (overflow as uint32, time)
}

// ProfBuf.increment_overflow records a single overflow at time now.
// It is racing against a possible takeOverflow in the reader.
function (mutable b: &ProfBuf_inner).increment_overflow(now: int64) {
    loop {
        let overflow = b.overflow.load()
        if overflow as uint32 == 0 {
            b.overflow_time.store(now as uint64)
            b.overflow.store((((overflow >> 32) + 1) << 32) + 1)
            break
        }
        if overflow as int32 == -1 {
            break
        }
        if b.overflow.compare_and_swap(overflow, overflow + 1) {
            break
        }
    }
}

//x:linkname new_prof_buf_inner runtime.newProfBuf
// new_prof_buf_inner returns a new profiling buffer with room for
// a header of hdrsize words and a buffer of at least bufwords words.
function new_prof_buf_inner(hdrsize: integer, mutable bufwords: integer, mutable tags: integer) -> &ProfBuf_inner {
    {
        let min = 2 + hdrsize + 1
        if bufwords < min {
            bufwords = min
        }
    }
    if bufwords >= 1 << 28 or tags >= 1 << 28 {
        throw("newProfBuf: buffer too large")
    }
    let mutable i: integer = 0
    {
        i = 1
        while i < bufwords {
            i <<= 1
        }
    }
    bufwords = i
    {
        i = 1
        while i < tags {
            i <<= 1
        }
    }
    tags = i
    let mutable b = &ProfBuf_inner {}
    b.hdrsize = hdrsize as uintptr
    b.data = ([uint64])::with_length(bufwords)
    b.tags = ([unsafe::Pointer])::with_length(tags)
    b.overflow_buf = ([uint64])::with_length(2 + b.hdrsize + 1)
    return b
}

// ProfBuf.can_write_record reports whether the buffer has room
// for a single contiguous record with a stack of length nstk.
function (mutable b: &ProfBuf_inner).can_write_record(nstk: integer) -> boolean {
    let br = b.r.load()
    let bw = b.w.load()
    if count_sub(br.tag_count(), bw.tag_count()) + b.tags.length() < 1 {
        return false
    }
    let mutable nd = count_sub(br.data_count(), bw.data_count()) + b.data.length()
    let want = 2 + (b.hdrsize as integer) + nstk
    let i = (bw.data_count() % (b.data.length() as uint32)) as integer
    if i + want > b.data.length() {
        nd -= b.data.length() - i
    }
    return nd >= want
}

// ProfBuf.can_write_two_records reports whether the buffer has room
// for two records with stack lengths nstk1, nstk2, in that order.
// Each record must be contiguous on its own, but the two
// records need not be contiguous (one can be at the end of the buffer
// and the other can wrap around and start at the beginning of the buffer).
function (mutable b: &ProfBuf_inner).can_write_two_records(nstk1: integer, nstk2: integer) -> boolean {
    let br = b.r.load()
    let bw = b.w.load()
    if count_sub(br.tag_count(), bw.tag_count()) + b.tags.length() < 2 {
        return false
    }
    let mutable nd = count_sub(br.data_count(), bw.data_count()) + b.data.length()
    let mutable want = 2 + (b.hdrsize as integer) + nstk1
    let mutable i = (bw.data_count() % (b.data.length() as uint32)) as integer
    if i + want > b.data.length() {
        nd -= b.data.length() - i
        i = 0
    }
    i += want
    nd -= want
    want = 2 + (b.hdrsize as integer) + nstk2
    if i + want > b.data.length() {
        nd -= b.data.length() - i
        i = 0
    }
    return nd >= want
}

// ProfBuf.write_inner writes an entry to the profiling buffer b.
// The entry begins with a fixed hdr, which must have
// length b.hdrsize, followed by a variable-sized stack
// and a single tag pointer *tagPtr (or nil if tagPtr is nil).
// No write barriers allowed because this might be called from a signal handler.
function (mutable b: &ProfBuf_inner).write_inner(tag_ptr: &unsafe::Pointer, now: int64, hdr: [uint64], stk: [uintptr]) {
    if b == nil {
        return
    }
    if hdr.length() > b.hdrsize as integer {
        throw("misuse of profBuf.write")
    }
    {
        let has_overflow = b.has_overflow()
        if has_overflow and b.can_write_two_records(1, stk.length()) {
            let (count, time) = b.take_overflow()
            if count > 0 {
                let mutable stk: [uintptr; 1] = ([uintptr; 1])::zero()
                stk[0] = count as uintptr
                b.write_inner(nil, time as int64, nil, stk[..])
            }
        } else if has_overflow or not b.can_write_record(stk.length()) {
            b.increment_overflow(now)
            b.wakeup_extra()
            return
        }
    }
    let br = b.r.load()
    let bw = b.w.load()
    let wt = (bw.tag_count() % (b.tags.length() as uint32)) as integer
    if tag_ptr != nil {
        *((&b.tags[wt]) as unsafe::Pointer as &uintptr) = (*tag_ptr) as uintptr
    }
    let mutable wd = (bw.data_count() % (b.data.length() as uint32)) as integer
    let mutable nd = count_sub(br.data_count(), bw.data_count()) + b.data.length()
    let mutable skip = 0
    if wd + 2 + (b.hdrsize as integer) + stk.length() > b.data.length() {
        b.data[wd] = 0
        skip = b.data.length() - wd
        nd -= skip
        wd = 0
    }
    let mutable data = b.data[wd..]
    data[0] = (2 + b.hdrsize + (stk.length() as uintptr)) as uint64
    data[1] = now as uint64
    let i = data[2..<2 + b.hdrsize].copy_from(hdr)
    data[2 + i..<2 + b.hdrsize].clear()
    for (i, pc) in stk {
        data[2 + b.hdrsize + (i as uintptr)] = pc as uint64
    }
    loop {
        let old = b.w.load()
        let mutable new = old.add_counts_and_clear_flags(skip + 2 + stk.length() + (b.hdrsize as integer), 1)
        let mutable unread = count_sub(new.data_count(), b.r.load().data_count())
        if unread < 0 {
            unread += b.data.length()
        }
        let wakeup_threshold = b.data.length() / 2
        if unread < wakeup_threshold {
            new |= old & PROF_READER_SLEEPING
        }
        if not b.w.cas(old, new) {
            continue
        }
        if unread >= wakeup_threshold and old & PROF_READER_SLEEPING != 0 {
            notewakeup(&b.wait)
        }
        break
    }
}

// ProfBuf.close_inner signals that there will be no more writes on the buffer.
// Once all the data has been read from the buffer, reads will return eof=true.
function (mutable b: &ProfBuf_inner).close_inner() {
    if b.eof.load() > 0 {
        throw("runtime: profBuf already closed")
    }
    b.eof.store(1)
    b.wakeup_extra()
}

// ProfBuf.wakeup_extra must be called after setting one of the "extra"
// atomic fields b.overflow or b.eof.
// It records the change in b.w and wakes up the reader if needed.
function (mutable b: &ProfBuf_inner).wakeup_extra() {
    loop {
        let old = b.w.load()
        let mutable new = old | PROF_WRITE_EXTRA
        new &= ~(PROF_READER_SLEEPING as ProfIndex)
        if not b.w.cas(old, new) {
            continue
        }
        if old & PROF_READER_SLEEPING != 0 {
            notewakeup(&b.wait)
        }
        break
    }
}

// ProfBufReadMode specifies whether to block when no data is available to read.
type ProfBufReadMode = integer

const PROF_BUF_BLOCKING_inner: ProfBufReadMode = 0

const PROF_BUF_NON_BLOCKING_inner: ProfBufReadMode = 1

//x:linkname overflow_tag runtime.overflowTag
let mutable overflow_tag: [unsafe::Pointer; 1]

function (mutable b: &ProfBuf_inner).read_inner(mode: ProfBufReadMode) -> ([uint64], [unsafe::Pointer], boolean) {
    let mutable data: [uint64] = nil
    let mutable tags: [unsafe::Pointer] = nil
    if b == nil {
        return (nil, nil, true)
    }
    let br = b.r_next
    let r_prev = b.r.load()
    if r_prev != br {
        let ntag = count_sub(br.tag_count(), r_prev.tag_count())
        let mutable ti = (r_prev.tag_count() % (b.tags.length() as uint32)) as integer
        {
            let mutable i = 0
            while i < ntag {
                b.tags[ti] = nil
                {
                    ti += 1
                    if ti == b.tags.length() {
                        ti = 0
                    }
                }
                i += 1
            }
        }
        b.r.store(br)
    }
    label 'read:
    let bw = b.w.load()
    let mutable num_data = count_sub(bw.data_count(), br.data_count())
    if num_data == 0 {
        if b.has_overflow() {
            let (count, time) = b.take_overflow()
            if count == 0 {
                jump 'read
            }
            let mutable dst = b.overflow_buf
            dst[0] = (2 + b.hdrsize + 1) as uint64
            dst[1] = time
            dst[2..<2 + b.hdrsize].clear()
            dst[2 + b.hdrsize] = count as uint64
            return (dst[..<2 + b.hdrsize + 1], overflow_tag[..<1], false)
        }
        if b.eof.load() > 0 {
            return (nil, nil, true)
        }
        if bw & PROF_WRITE_EXTRA != 0 {
            b.w.cas(bw, bw & ~(PROF_WRITE_EXTRA as ProfIndex))
            jump 'read
        }
        if mode == PROF_BUF_NON_BLOCKING_inner {
            return (nil, nil, false)
        }
        if not b.w.cas(bw, bw | PROF_READER_SLEEPING) {
            jump 'read
        }
        notetsleepg(&b.wait, -1)
        noteclear(&b.wait)
        jump 'read
    }
    data = b.data[br.data_count() % (b.data.length() as uint32)..]
    if data.length() > num_data {
        data = data[..<num_data]
    } else {
        num_data -= data.length()
    }
    let mutable skip = 0
    if data[0] == 0 {
        skip = data.length()
        data = b.data
        if data.length() > num_data {
            data = data[..<num_data]
        }
    }
    let ntag = count_sub(bw.tag_count(), br.tag_count())
    if ntag == 0 {
        throw("runtime: malformed profBuf buffer - tag and data out of sync")
    }
    tags = b.tags[br.tag_count() % (b.tags.length() as uint32)..]
    if tags.length() > ntag {
        tags = tags[..<ntag]
    }
    let mutable di = 0
    let mutable ti = 0
    while di < data.length() and data[di] != 0 and ti < tags.length() {
        if (di as uintptr) + (data[di] as uintptr) > data.length() as uintptr {
            throw("runtime: malformed profBuf buffer - invalid size")
        }
        di += data[di] as integer
        ti += 1
    }
    b.r_next = br.add_counts_and_clear_flags(skip + di, ti)
    if RACEENABLED_inner {
        raceacquire((&label_sync) as unsafe::Pointer)
    }
    return (data[..<di], tags[..<ti], false)
}
