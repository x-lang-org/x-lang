// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Address range data structure.
//
// This file contains an implementation of a data structure which
// manages ordered address ranges.

// X 0.0.1 — src/runtime/mranges.x
module runtime

import internal.goarch
import internal.runtime.atomic
import unsafe

// AddrRange_inner represents a region of address space.
// An addrRange must never span a gap in the address space.
struct AddrRange_inner {
    base: OffAddr,
    limit: OffAddr,
}

//x:linkname make_addr_range_inner runtime.makeAddrRange
// make_addr_range_inner creates a new address range from two virtual addresses.
// Throws if the base and limit are not in the same memory segment.
function make_addr_range_inner(base: uintptr, limit: uintptr) -> AddrRange_inner {
    let r = AddrRange_inner { base: OffAddr { a: base }, limit: OffAddr { a: limit } }
    if (base - ARENA_BASE_OFFSET >= base) != (limit - ARENA_BASE_OFFSET >= limit) {
        throw("addr range base and limit are not in the same memory segment")
    }
    return r
}

// AddrRange.size returns the size of the range represented in bytes.
function (a: AddrRange_inner).size() -> uintptr {
    if not a.base.less_than(a.limit) {
        return 0
    }
    return a.limit.diff(a.base)
}

// AddrRange.contains returns whether or not the range contains a given address.
function (a: AddrRange_inner).contains(addr: uintptr) -> boolean {
    return a.base.less_equal(OffAddr { a: addr }) and OffAddr { a: addr }.less_than(a.limit)
}

// AddrRange.subtract takes the addrRange toPrune and cuts out any overlap with
// from, then returns the new range. subtract assumes that a and b
// either don't overlap at all, only overlap on one side, or are equal.
// If b is strictly contained in a, thus forcing a split, it will throw.
function (mutable a: AddrRange_inner).subtract(b: AddrRange_inner) -> AddrRange_inner {
    if b.base.less_equal(a.base) and a.limit.less_equal(b.limit) {
        return AddrRange_inner {}
    } else if a.base.less_than(b.base) and b.limit.less_than(a.limit) {
        throw("bad prune")
    } else if b.limit.less_than(a.limit) and a.base.less_than(b.limit) {
        a.base = b.limit
    } else if a.base.less_than(b.base) and b.base.less_than(a.limit) {
        a.limit = b.base
    }
    return a
}

// AddrRange.take_from_front takes len bytes from the front of the address range, aligning
// the base to align first. On success, returns the aligned start of the region
// taken and true.
function (mutable a: &AddrRange_inner).take_from_front(len: uintptr, align: uint8) -> (uintptr, boolean) {
    let base = align_up_inner(a.base.addr(), align as uintptr) + len
    if base > a.limit.addr() {
        return (0, false)
    }
    a.base = OffAddr { a: base }
    return (base - len, true)
}

// AddrRange.take_from_back takes len bytes from the end of the address range, aligning
// the limit to align after subtracting len. On success, returns the aligned
// start of the region taken and true.
function (mutable a: &AddrRange_inner).take_from_back(len: uintptr, align: uint8) -> (uintptr, boolean) {
    let limit = align_down(a.limit.addr() - len, align as uintptr)
    if a.base.addr() > limit {
        return (0, false)
    }
    a.limit = OffAddr { a: limit }
    return (limit, true)
}

// AddrRange.remove_greater_equal removes all addresses in a greater than or equal
// to addr and returns the new range.
function (a: AddrRange_inner).remove_greater_equal(addr: uintptr) -> AddrRange_inner {
    if OffAddr { a: addr }.less_equal(a.base) {
        return AddrRange_inner {}
    }
    if a.limit.less_equal(OffAddr { a: addr }) {
        return a
    }
    return make_addr_range_inner(a.base.addr(), addr)
}

//x:linkname min_off_addr runtime.minOffAddr
// min_off_addr is the minimum address in the offset space, and
// it corresponds to the virtual address arenaBaseOffset.
let min_off_addr = OffAddr { a: ARENA_BASE_OFFSET }

//x:linkname max_off_addr runtime.maxOffAddr
// max_off_addr is the maximum address in the offset address
// space. It corresponds to the highest virtual address representable
// by the page alloc chunk and heap arena maps.
let max_off_addr = OffAddr { a: ((1 << HEAP_ADDR_BITS) - 1 + ARENA_BASE_OFFSET) & UINTPTR_MASK }

// OffAddr represents an address in a contiguous view
// of the address space on systems where the address space is
// segmented. On other systems, it's just a normal address.
struct OffAddr {
    a: uintptr,
}

// OffAddr.add adds a uintptr offset to the offAddr.
function (l: OffAddr).add(bytes: uintptr) -> OffAddr {
    return OffAddr { a: l.a + bytes }
}

// OffAddr.sub subtracts a uintptr offset from the offAddr.
function (l: OffAddr).sub(bytes: uintptr) -> OffAddr {
    return OffAddr { a: l.a - bytes }
}

// OffAddr.diff returns the amount of bytes in between the
// two offAddrs.
function (l1: OffAddr).diff(l2: OffAddr) -> uintptr {
    return l1.a - l2.a
}

// OffAddr.less_than returns true if l1 is less than l2 in the offset
// address space.
function (l1: OffAddr).less_than(l2: OffAddr) -> boolean {
    return l1.a - ARENA_BASE_OFFSET < l2.a - ARENA_BASE_OFFSET
}

// OffAddr.less_equal returns true if l1 is less than or equal to l2 in
// the offset address space.
function (l1: OffAddr).less_equal(l2: OffAddr) -> boolean {
    return l1.a - ARENA_BASE_OFFSET <= l2.a - ARENA_BASE_OFFSET
}

// OffAddr.equal returns true if the two offAddr values are equal.
function (l1: OffAddr).equal(l2: OffAddr) -> boolean {
    return l1 == l2
}

// OffAddr.addr returns the virtual address for this offset address.
function (l: OffAddr).addr() -> uintptr {
    return l.a
}

// AtomicOffAddr is like offAddr, but operations on it are atomic.
// It also contains operations to be able to store marked addresses
// to ensure that they're not overridden until they've been seen.
struct AtomicOffAddr {
    a: atomic::Int64,
}

// AtomicOffAddr.clear attempts to store minOffAddr in atomicOffAddr. It may fail
// if a marked value is placed in the box in the meanwhile.
export function (mutable b: &AtomicOffAddr).clear() {
    loop {
        let old = b.a.load()
        if old < 0 {
            return
        }
        if b.a.compare_and_swap(old, (min_off_addr.addr() - ARENA_BASE_OFFSET) as int64) {
            return
        }
    }
}

// AtomicOffAddr.store_min stores addr if it's less than the current value in the
// offset address space if the current value is not marked.
export function (mutable b: &AtomicOffAddr).store_min(addr: uintptr) {
    let new = (addr - ARENA_BASE_OFFSET) as int64
    loop {
        let old = b.a.load()
        if old < new {
            return
        }
        if b.a.compare_and_swap(old, new) {
            return
        }
    }
}

// AtomicOffAddr.store_unmark attempts to unmark the value in atomicOffAddr and
// replace it with newAddr. markedAddr must be a marked address
// returned by Load. This function will not store newAddr if the
// box no longer contains markedAddr.
export function (mutable b: &AtomicOffAddr).store_unmark(marked_addr: uintptr, new_addr: uintptr) {
    b.a.compare_and_swap(-((marked_addr - ARENA_BASE_OFFSET) as int64), (new_addr - ARENA_BASE_OFFSET) as int64)
}

// AtomicOffAddr.store_marked stores addr but first converted to the offset address
// space and then negated.
export function (mutable b: &AtomicOffAddr).store_marked(addr: uintptr) {
    b.a.store(-((addr - ARENA_BASE_OFFSET) as int64))
}

// AtomicOffAddr.load returns the address in the box as a virtual address. It also
// returns if the value was marked or not.
export function (mutable b: &AtomicOffAddr).load() -> (uintptr, boolean) {
    let mutable v = b.a.load()
    let mutable was_marked = false
    if v < 0 {
        was_marked = true
        v = -v
    }
    return ((v as uintptr) + ARENA_BASE_OFFSET, was_marked)
}

// AddrRanges_inner is a data structure holding a collection of ranges of
// address space.
// The ranges are coalesced eagerly to reduce the
// number ranges it holds.
// The slice backing store for this field is persistentalloc'd
// and thus there is no way to free it.
// addrRanges is not thread-safe.
struct AddrRanges_inner {
    ranges: [AddrRange_inner],
    total_bytes: uintptr,
    sys_stat: &SysMemStat,
}

function (mutable a: &AddrRanges_inner).init(sys_stat: &SysMemStat) {
    let mutable ranges = (&a.ranges) as unsafe::Pointer as &NotInHeapSlice
    ranges.len = 0
    ranges.cap = 16
    ranges.array = persistentalloc(unsafe::sizeof(AddrRange_inner {}) * (ranges.cap as uintptr), goarch::PTR_SIZE, sys_stat) as &NotInHeap
    a.sys_stat = sys_stat
    a.total_bytes = 0
}

// AddrRanges.find_succ returns the first index in a such that addr is
// less than the base of the addrRange at that index.
function (a: &AddrRanges_inner).find_succ(addr: uintptr) -> integer {
    let base = OffAddr { a: addr }
    // Narrow down the search space via a binary search
    // for large addrRanges until we have at most iterMax
    // candidates left.
    const ITER_MAX = 8
    let mutable bot = 0
    let mutable top = a.ranges.length()
    while top - bot > ITER_MAX {
        let i = (((bot + top) as uint) >> 1) as integer
        if a.ranges[i].contains(base.addr()) {
            return i + 1
        }
        if base.less_than(a.ranges[i].base) {
            top = i
        } else {
            bot = i + 1
        }
    }
    {
        let mutable i = bot
        while i < top {
            if base.less_than(a.ranges[i].base) {
                return i
            }
            i += 1
        }
    }
    return top
}

// AddrRanges.find_addr_greater_equal returns the smallest address represented by a
// that is >= addr. Thus, if the address is represented by a,
// then it returns addr. The second return value indicates whether
// such an address exists for addr in a. That is, if addr is larger than
// any address known to a, the second return value will be false.
function (mutable a: &AddrRanges_inner).find_addr_greater_equal(addr: uintptr) -> (uintptr, boolean) {
    let i = a.find_succ(addr)
    if i == 0 {
        return (a.ranges[0].base.addr(), true)
    }
    if a.ranges[i - 1].contains(addr) {
        return (addr, true)
    }
    if i < a.ranges.length() {
        return (a.ranges[i].base.addr(), true)
    }
    return (0, false)
}

// AddrRanges.contains returns true if a covers the address addr.
function (mutable a: &AddrRanges_inner).contains(addr: uintptr) -> boolean {
    let i = a.find_succ(addr)
    if i == 0 {
        return false
    }
    return a.ranges[i - 1].contains(addr)
}

// AddrRanges.add inserts a new address range to a.
// r must not overlap with any address range in a and r.size() must be > 0.
function (mutable a: &AddrRanges_inner).add(r: AddrRange_inner) {
    if r.size() == 0 {
        print("runtime: range = {", r.base.addr() as Hex, ", ", r.limit.addr() as Hex, "}\n")
        throw("attempted to add zero-sized address range")
    }
    let i = a.find_succ(r.base.addr())
    let coalesces_down = i > 0 and a.ranges[i - 1].limit.equal(r.base)
    let coalesces_up = i < a.ranges.length() and r.limit.equal(a.ranges[i].base)
    if coalesces_up and coalesces_down {
        a.ranges[i - 1].limit = a.ranges[i].limit
        a.ranges[i..].copy_from(a.ranges[i + 1..])
        a.ranges = a.ranges[..<a.ranges.length() - 1]
    } else if coalesces_down {
        a.ranges[i - 1].limit = r.limit
    } else if coalesces_up {
        a.ranges[i].base = r.base
    } else {
        if a.ranges.length() + 1 > a.ranges.capacity() {
            let old_ranges = a.ranges
            let mutable ranges = (&a.ranges) as unsafe::Pointer as &NotInHeapSlice
            ranges.len = old_ranges.length() + 1
            ranges.cap = old_ranges.capacity() * 2
            ranges.array = persistentalloc(unsafe::sizeof(AddrRange_inner {}) * (ranges.cap as uintptr), goarch::PTR_SIZE, a.sys_stat) as &NotInHeap
            a.ranges[..<i].copy_from(old_ranges[..<i])
            a.ranges[i + 1..].copy_from(old_ranges[i..])
        } else {
            a.ranges = a.ranges[..<a.ranges.length() + 1]
            a.ranges[i + 1..].copy_from(a.ranges[i..])
        }
        a.ranges[i] = r
    }
    a.total_bytes += r.size()
}

// AddrRanges.remove_last removes and returns the highest-addressed contiguous range
// of a, or the last nBytes of that range, whichever is smaller. If a is
// empty, it returns an empty range.
function (mutable a: &AddrRanges_inner).remove_last(n_bytes: uintptr) -> AddrRange_inner {
    if a.ranges.length() == 0 {
        return AddrRange_inner {}
    }
    let r = a.ranges[a.ranges.length() - 1]
    let size = r.size()
    if size > n_bytes {
        let new_end = r.limit.sub(n_bytes)
        a.ranges[a.ranges.length() - 1].limit = new_end
        a.total_bytes -= n_bytes
        return AddrRange_inner { base: new_end, limit: r.limit }
    }
    a.ranges = a.ranges[..<a.ranges.length() - 1]
    a.total_bytes -= size
    return r
}

// AddrRanges.remove_greater_equal removes the ranges of a which are above addr, and additionally
// splits any range containing addr.
function (mutable a: &AddrRanges_inner).remove_greater_equal(addr: uintptr) {
    let mutable pivot = a.find_succ(addr)
    if pivot == 0 {
        a.total_bytes = 0
        a.ranges = a.ranges[..<0]
        return
    }
    let mutable removed = 0 as uintptr
    for r in a.ranges[pivot..] {
        removed += r.size()
    }
    {
        let mutable r = a.ranges[pivot - 1]
        if r.contains(addr) {
            removed += r.size()
            r = r.remove_greater_equal(addr)
            if r.size() == 0 {
                pivot -= 1
            } else {
                removed -= r.size()
                a.ranges[pivot - 1] = r
            }
        }
    }
    a.ranges = a.ranges[..<pivot]
    a.total_bytes -= removed
}

// AddrRanges.clone_into makes a deep clone of a's state into b, re-using
// b's ranges if able.
function (a: &AddrRanges_inner).clone_into(mutable b: &AddrRanges_inner) {
    if a.ranges.length() > b.ranges.capacity() {
        let mutable ranges = (&b.ranges) as unsafe::Pointer as &NotInHeapSlice
        ranges.len = 0
        ranges.cap = a.ranges.capacity()
        ranges.array = persistentalloc(unsafe::sizeof(AddrRange_inner {}) * (ranges.cap as uintptr), goarch::PTR_SIZE, b.sys_stat) as &NotInHeap
    }
    b.ranges = b.ranges[..<a.ranges.length()]
    b.total_bytes = a.total_bytes
    b.ranges.copy_from(a.ranges)
}
