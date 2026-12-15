// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector: type and heap bitmaps.
//
// Stack, data, and bss bitmaps
//
// Stack frames and global variables in the data and bss sections are
// described by bitmaps with 1 bit per pointer-sized word. A "1" bit
// means the word is a live pointer to be visited by the GC (referred to
// as "pointer"). A "0" bit means the word should be ignored by GC
// (referred to as "scalar", though it could be a dead pointer value).
//
// Heap bitmaps
//
// The heap bitmap comprises 1 bit for each pointer-sized word in the heap,
// recording whether a pointer is stored in that word or not. This bitmap
// is stored at the end of a span for small objects and is unrolled at
// runtime from type metadata for all larger objects. Objects without
// pointers have neither a bitmap nor associated type metadata.
//
// Bits in all cases correspond to words in little-endian order.
//
// For small objects, if s is the mspan for the span starting at "start",
// then s.heapBits() returns a slice containing the bitmap for the whole span.
// That is, s.heapBits()[0] holds the goarch.PtrSize*8 bits for the first
// goarch.PtrSize*8 words from "start" through "start+63*ptrSize" in the span.
// On a related note, small objects are always small enough that their bitmap
// fits in goarch.PtrSize*8 bits, so writing out bitmap data takes two bitmap
// writes at most (because object boundaries don't generally lie on
// s.heapBits()[i] boundaries).
//
// For larger objects, if t is the type for the object starting at "start",
// within some span whose mspan is s, then the bitmap at t.GCData is "tiled"
// from "start" through "start+s.elemsize".
// Specifically, the first bit of t.GCData corresponds to the word at "start",
// the second to the word after "start", and so on up to t.PtrBytes. At t.PtrBytes,
// we skip to "start+t.Size_" and begin again from there. This process is
// repeated until we hit "start+s.elemsize".
// This tiling algorithm supports array data, since the type always refers to
// the element type of the array. Single objects are considered the same as
// single-element arrays.
// The tiling algorithm may scan data past the end of the compiler-recognized
// object, but any unused data within the allocation slot (i.e. within s.elemsize)
// is zeroed, so the GC just observes nil pointers.
// Note that this "tiled" bitmap isn't stored anywhere; it is generated on-the-fly.
//
// For objects without their own span, the type metadata is stored in the first
// word before the object at the beginning of the allocation slot. For objects
// with their own span, the type metadata is stored in the mspan.
//
// The bitmap for small unallocated objects in scannable spans is not maintained
// (can be junk).

// X 0.0.1 — src/runtime/mbitmap.x
module runtime

import internal.abi
import internal.goarch
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import unsafe

//x:linkname heap_bits_in_span runtime.heapBitsInSpan
// heap_bits_in_span returns true if the size of an object implies its ptr/scalar
// data is stored at the end of the span, and is accessible via span.heapBits.
// Note: this works for both rounded-up sizes (span.elemsize) and unrounded
// type sizes because gc.MinSizeForMallocHeader is guaranteed to be at a size
// class boundary.
//x:nosplit
function heap_bits_in_span(user_size: uintptr) -> boolean {
    return user_size <= gc_pkg::MIN_SIZE_FOR_MALLOC_HEADER
}

// TypePointers is an iterator over the pointers in a heap object.
// Iteration through this type implements the tiling algorithm described at the
// top of this file.
struct TypePointers {
    elem: uintptr,
    addr: uintptr,
    mask: uintptr,
    typ: &Type,
}

// Mspan.type_pointers_of returns an iterator over all heap pointers in the range [addr, addr+size).
// addr and addr+size must be in the range [span.base(), span.limit).
// Note: addr+size must be passed as the limit argument to the iterator's next method on
// each iteration. This slightly awkward API is to allow typePointers to be destructured
// by the compiler.
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function (mutable span: &Mspan).type_pointers_of(addr: uintptr, size: uintptr) -> TypePointers {
    let base = span.obj_base(addr)
    let tp = span.type_pointers_of_unchecked(base)
    if base == addr and size == span.elemsize {
        return tp
    }
    return tp.fast_forward(addr - tp.addr, addr + size)
}

// Mspan.type_pointers_of_unchecked is like typePointersOf, but assumes addr is the base
// of an allocation slot in a span (the start of the object if no header, the
// header otherwise). It returns an iterator that generates all pointers
// in the range [addr, addr+span.elemsize).
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function (mutable span: &Mspan).type_pointers_of_unchecked(mutable addr: uintptr) -> TypePointers {
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK and span.obj_base(addr) != addr {
        print("runtime: addr=", addr, " base=", span.obj_base(addr), "\n")
        throw("typePointersOfUnchecked consisting of non-base-address for object")
    }
    let spc = span.spanclass
    if spc.noscan() {
        return TypePointers {}
    }
    if heap_bits_in_span(span.elemsize) {
        return TypePointers { elem: addr, addr: addr, mask: span.heap_bits_small_for_addr(addr) }
    }
    let mutable typ: &Type = nil
    if spc.sizeclass() != 0 {
        typ = *(addr as unsafe::Pointer as &&Type)
        addr += gc_pkg::MALLOC_HEADER_SIZE
    } else {
        typ = atomic::loadp((&span.large_type) as unsafe::Pointer) as &Type
        if typ == nil {
            return TypePointers {}
        }
    }
    let gcmask = get_gc_mask(typ)
    return TypePointers { elem: addr, addr: addr, mask: read_uintptr(gcmask), typ: typ }
}

// Mspan.type_pointers_of_type is like typePointersOf, but assumes addr points to one or more
// contiguous instances of the provided type. The provided type must not be nil.
// It returns an iterator that tiles typ's gcmask starting from addr. It's the caller's
// responsibility to limit iteration.
// nosplit because its callers are nosplit and require all their callees to be nosplit.
//x:nosplit
function (span: &Mspan).type_pointers_of_type(typ: &abi::Type, addr: uintptr) -> TypePointers {
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK and typ == nil {
        throw("bad type passed to typePointersOfType")
    }
    if span.spanclass.noscan() {
        return TypePointers {}
    }
    let gcmask = get_gc_mask(typ)
    return TypePointers { elem: addr, addr: addr, mask: read_uintptr(gcmask), typ: typ }
}

// TypePointers.next_fast is the fast path of next. nextFast is written to be inlineable and,
// as the name implies, fast.
// Callers that are performance-critical should iterate using the following
// pattern:
// for {
// var addr uintptr
// if tp, addr = tp.nextFast(); addr == 0 {
// if tp, addr = tp.next(limit); addr == 0 {
// break
// }
// }
// // Use addr.
// ...
// }
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function (mutable tp: TypePointers).next_fast() -> (TypePointers, uintptr) {
    if tp.mask == 0 {
        return (tp, 0)
    }
    let mutable i: integer = 0
    if goarch::PTR_SIZE == 8 {
        i = sys::trailing_zeros64(tp.mask as uint64)
    } else {
        i = sys::trailing_zeros32(tp.mask as uint32)
    }
    if GOARCH == "amd64" {
        tp.mask ^= (1 as uintptr) << (i & (PTR_BITS - 1))
    } else {
        tp.mask &= tp.mask - 1
    }
    return (tp, tp.addr + (i as uintptr) * goarch::PTR_SIZE)
}

// TypePointers.next advances the pointers iterator, returning the updated iterator and
// the address of the next pointer.
// limit must be the same each time it is passed to next.
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function (mutable tp: TypePointers).next(limit: uintptr) -> (TypePointers, uintptr) {
    loop {
        if tp.mask != 0 {
            return tp.next_fast()
        }
        if tp.typ == nil {
            return (TypePointers {}, 0)
        }
        if tp.addr + goarch::PTR_SIZE * PTR_BITS >= tp.elem + tp.typ.ptr_bytes {
            tp.elem += tp.typ.size_
            tp.addr = tp.elem
        } else {
            tp.addr += PTR_BITS * goarch::PTR_SIZE
        }
        if tp.addr >= limit {
            return (TypePointers {}, 0)
        }
        tp.mask = read_uintptr(addb(get_gc_mask(tp.typ), (tp.addr - tp.elem) / goarch::PTR_SIZE / 8))
        if tp.addr + goarch::PTR_SIZE * PTR_BITS > limit {
            let bits = (tp.addr + goarch::PTR_SIZE * PTR_BITS - limit) / goarch::PTR_SIZE
            tp.mask &= ~(((1 << bits) - 1) << (PTR_BITS - bits))
        }
    }
}

// TypePointers.fast_forward moves the iterator forward by n bytes. n must be a multiple
// of goarch.PtrSize. limit must be the same limit passed to next for this
// iterator.
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function (mutable tp: TypePointers).fast_forward(n: uintptr, limit: uintptr) -> TypePointers {
    let target = tp.addr + n
    if target >= limit {
        return TypePointers {}
    }
    if tp.typ == nil {
        tp.mask &= ~((1 << ((target - tp.addr) / goarch::PTR_SIZE)) - 1)
        if tp.addr + goarch::PTR_SIZE * PTR_BITS > limit {
            let bits = (tp.addr + goarch::PTR_SIZE * PTR_BITS - limit) / goarch::PTR_SIZE
            tp.mask &= ~(((1 << bits) - 1) << (PTR_BITS - bits))
        }
        return tp
    }
    if n >= tp.typ.size_ {
        let oldelem = tp.elem
        tp.elem += (tp.addr - tp.elem + n) / tp.typ.size_ * tp.typ.size_
        tp.addr = tp.elem + align_down(n - (tp.elem - oldelem), PTR_BITS * goarch::PTR_SIZE)
    } else {
        tp.addr += align_down(n, PTR_BITS * goarch::PTR_SIZE)
    }
    if tp.addr - tp.elem >= tp.typ.ptr_bytes {
        tp.elem += tp.typ.size_
        tp.addr = tp.elem
        tp.mask = read_uintptr(get_gc_mask(tp.typ))
        if tp.addr >= limit {
            return TypePointers {}
        }
    } else {
        tp.mask = read_uintptr(addb(get_gc_mask(tp.typ), (tp.addr - tp.elem) / goarch::PTR_SIZE / 8))
        tp.mask &= ~((1 << ((target - tp.addr) / goarch::PTR_SIZE)) - 1)
    }
    if tp.addr + goarch::PTR_SIZE * PTR_BITS > limit {
        let bits = (tp.addr + goarch::PTR_SIZE * PTR_BITS - limit) / goarch::PTR_SIZE
        tp.mask &= ~(((1 << bits) - 1) << (PTR_BITS - bits))
    }
    return tp
}

// Mspan.obj_base returns the base pointer for the object containing addr in span.
// Assumes that addr points into a valid part of span (span.base() <= addr < span.limit).
//x:nosplit
function (mutable span: &Mspan).obj_base(addr: uintptr) -> uintptr {
    return span.base() + span.obj_index(addr) * span.elemsize
}

//x:linkname bulk_barrier_pre_write runtime.bulkBarrierPreWrite
// bulk_barrier_pre_write executes a write barrier
// for every pointer slot in the memory range [src, src+size),
// using pointer/scalar information from [dst, dst+size).
// This executes the write barriers necessary before a memmove.
// src, dst, and size must be pointer-aligned.
// The range [dst, dst+size) must lie within a single object.
// It does not perform the actual writes.
// As a special case, src == 0 indicates that this is being used for a
// memclr. bulkBarrierPreWrite will pass 0 for the src of each write
// barrier.
// Callers should call bulkBarrierPreWrite immediately before
// calling memmove(dst, src, size). This function is marked nosplit
// to avoid being preempted; the GC must not stop the task
// between the memmove and the execution of the barriers.
// The caller is also responsible for cgo pointer checks if this
// may be writing Go pointers into non-Go memory.
// Pointer data is not maintained for allocations containing
// no pointers at all; any caller of bulkBarrierPreWrite must first
// make sure the underlying allocation contains pointers, usually
// by checking typ.PtrBytes.
// The typ argument is the type of the space at src and dst (and the
// element type if src and dst refer to arrays) and it is optional.
// If typ is nil, the barrier will still behave as expected and typ
// is used purely as an optimization. However, it must be used with
// care.
// If typ is not nil, then src and dst must point to one or more values
// of type typ. The caller must ensure that the ranges [src, src+size)
// and [dst, dst+size) refer to one or more whole values of type src and
// dst (leaving off the pointerless tail of the space is OK). If this
// precondition is not followed, this function will fail to scan the
// right pointers.
// When in doubt, pass nil for typ. That is safe and will always work.
// Callers must perform cgo checks if goexperiment.CgoCheck2.
//x:nosplit
function bulk_barrier_pre_write(dst: uintptr, src: uintptr, size: uintptr, typ: &abi::Type) {
    if (dst | src | size) & (goarch::PTR_SIZE - 1) != 0 {
        throw("bulkBarrierPreWrite: unaligned arguments")
    }
    if not write_barrier.enabled {
        return
    }
    let mutable s = span_of(dst)
    if s == nil {
        for datap in active_modules() {
            if datap.data <= dst and dst < datap.edata {
                bulk_barrier_bitmap(dst, src, size, dst - datap.data, datap.gcdatamask.bytedata)
                return
            }
        }
        for datap in active_modules() {
            if datap.bss <= dst and dst < datap.ebss {
                bulk_barrier_bitmap(dst, src, size, dst - datap.bss, datap.gcbssmask.bytedata)
                return
            }
        }
        return
    } else if s.state.get() != M_SPAN_IN_USE or dst < s.base() or s.limit <= dst {
        return
    }
    let mutable buf = &getg_inner().m.p.ptr().wb_buf
    // Double-check that the bitmaps generated in the two possible paths match.
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK {
        double_check_type_pointers_of_type(s, typ, dst, size)
    }
    let mutable tp = TypePointers {}
    if typ != nil {
        tp = s.type_pointers_of_type(typ, dst)
    } else {
        tp = s.type_pointers_of(dst, size)
    }
    if src == 0 {
        loop {
            let mutable addr: uintptr = 0
            {
                (tp, addr) = tp.next(dst + size)
                if addr == 0 {
                    break
                }
            }
            let dstx = addr as unsafe::Pointer as &uintptr
            let mutable p = buf.get1()
            p[0] = *dstx
        }
    } else {
        loop {
            let mutable addr: uintptr = 0
            {
                (tp, addr) = tp.next(dst + size)
                if addr == 0 {
                    break
                }
            }
            let dstx = addr as unsafe::Pointer as &uintptr
            let srcx = (src + (addr - dst)) as unsafe::Pointer as &uintptr
            let mutable p = buf.get2()
            p[0] = *dstx
            p[1] = *srcx
        }
    }
}

//x:linkname bulk_barrier_pre_write_src_only runtime.bulkBarrierPreWriteSrcOnly
// bulk_barrier_pre_write_src_only is like bulkBarrierPreWrite but
// does not execute write barriers for [dst, dst+size).
// In addition to the requirements of bulkBarrierPreWrite
// callers need to ensure [dst, dst+size) is zeroed.
// This is used for special cases where e.g. dst was just
// created and zeroed with malloc.
// The type of the space can be provided purely as an optimization.
// See bulkBarrierPreWrite's comment for more details -- use this
// optimization with great care.
//x:nosplit
function bulk_barrier_pre_write_src_only(dst: uintptr, src: uintptr, size: uintptr, typ: &abi::Type) {
    if (dst | src | size) & (goarch::PTR_SIZE - 1) != 0 {
        throw("bulkBarrierPreWrite: unaligned arguments")
    }
    if not write_barrier.enabled {
        return
    }
    let mutable buf = &getg_inner().m.p.ptr().wb_buf
    let mutable s = span_of(dst)
    // Double-check that the bitmaps generated in the two possible paths match.
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK {
        double_check_type_pointers_of_type(s, typ, dst, size)
    }
    let mutable tp = TypePointers {}
    if typ != nil {
        tp = s.type_pointers_of_type(typ, dst)
    } else {
        tp = s.type_pointers_of(dst, size)
    }
    loop {
        let mutable addr: uintptr = 0
        {
            (tp, addr) = tp.next(dst + size)
            if addr == 0 {
                break
            }
        }
        let srcx = (addr - dst + src) as unsafe::Pointer as &uintptr
        let mutable p = buf.get1()
        p[0] = *srcx
    }
}

// Mspan.init_heap_bits initializes the heap bitmap for a span.
function (mutable s: &Mspan).init_heap_bits() {
    if goarch::PTR_SIZE == 8 and not s.spanclass.noscan() and s.spanclass.sizeclass() == 1 {
        let mutable b = s.heap_bits()
        for i in 0..<b.length() {
            b[i] = ~(0 as uintptr)
        }
    } else if (not s.spanclass.noscan() and heap_bits_in_span(s.elemsize)) or s.is_user_arena_chunk {
        let b = s.heap_bits()
        b.clear()
    }
    if goexperiment::GREEN_TEA_GC and gc_uses_span_inline_mark_bits(s.elemsize) {
        s.init_inline_mark_bits()
    }
}

// Mspan.heap_bits returns the heap ptr/scalar bits stored at the end of the span for
// small object spans and heap arena spans.
// Note that the uintptr of each element means something different for small object
// spans and for heap arena spans. Small object spans are easy: they're never interpreted
// as anything but uintptr, so they're immune to differences in endianness. However, the
// heapBits for user arena spans is exposed through a dummy type descriptor, so the byte
// ordering needs to match the same byte ordering the compiler would emit. The compiler always
// emits the bitmap data in little endian byte ordering, so on big endian platforms these
// uintptrs will have their byte orders swapped from what they normally would be.
// heapBitsInSpan(span.elemsize) or span.isUserArenaChunk must be true.
//x:nosplit
function (mutable span: &Mspan).heap_bits() -> [uintptr] {
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK and not span.is_user_arena_chunk {
        if span.spanclass.noscan() {
            throw("heapBits called for noscan")
        }
        if span.elemsize > gc_pkg::MIN_SIZE_FOR_MALLOC_HEADER {
            throw("heapBits called for span class that should have a malloc header")
        }
    }
    if span.npages == 1 {
        return heap_bits_slice(span.base(), PAGE_SIZE_inner_2, span.elemsize)
    }
    return heap_bits_slice(span.base(), span.npages * PAGE_SIZE_inner_2, span.elemsize)
}

//x:linkname heap_bits_slice runtime.heapBitsSlice
// Helper for constructing a slice for the span's heap bits.
//x:nosplit
function heap_bits_slice(span_base: uintptr, span_size: uintptr, elemsize: uintptr) -> [uintptr] {
    let (base, bitmap_size) = span_heap_bits_range(span_base, span_size, elemsize)
    let elems = (bitmap_size / goarch::PTR_SIZE) as integer
    let mutable sl = NotInHeapSlice {}
    sl = NotInHeapSlice { array: base as unsafe::Pointer as &NotInHeap, len: elems, cap: elems }
    return *((&sl) as unsafe::Pointer as &[uintptr])
}

//x:linkname span_heap_bits_range runtime.spanHeapBitsRange
//x:nosplit
function span_heap_bits_range(span_base: uintptr, span_size: uintptr, elemsize: uintptr) -> (uintptr, uintptr) {
    let mutable base: uintptr = 0
    let mutable size: uintptr = 0
    size = span_size / goarch::PTR_SIZE / 8
    base = span_base + span_size - size
    if goexperiment::GREEN_TEA_GC and gc_uses_span_inline_mark_bits(elemsize) {
        base -= unsafe::sizeof(SpanInlineMarkBits {})
    }
    return (base, size)
}

// Mspan.heap_bits_small_for_addr loads the heap bits for the object stored at addr from span.heapBits.
// addr must be the base pointer of an object in the span. heapBitsInSpan(span.elemsize)
// must be true.
//x:nosplit
function (mutable span: &Mspan).heap_bits_small_for_addr(addr: uintptr) -> uintptr {
    let (hbits_base, _) = span_heap_bits_range(span.base(), span.npages * PAGE_SIZE_inner_2, span.elemsize)
    let hbits = hbits_base as unsafe::Pointer as &byte
    let i = (addr - span.base()) / goarch::PTR_SIZE / PTR_BITS
    let j = (addr - span.base()) / goarch::PTR_SIZE % PTR_BITS
    let bits = span.elemsize / goarch::PTR_SIZE
    let word0 = addb(hbits, goarch::PTR_SIZE * (i + 0)) as unsafe::Pointer as &uintptr
    let word1 = addb(hbits, goarch::PTR_SIZE * (i + 1)) as unsafe::Pointer as &uintptr
    let mutable read: uintptr = 0
    if j + bits > PTR_BITS {
        let bits0 = PTR_BITS - j
        let bits1 = bits - bits0
        read = *word0 >> j
        read |= (*word1 & ((1 << bits1) - 1)) << bits0
    } else {
        read = (*word0 >> j) & ((1 << bits) - 1)
    }
    return read
}

// Mspan.write_heap_bits_small writes the heap bits for small objects whose ptr/scalar data is
// stored as a bitmap at the end of the span.
// Assumes dataSize is <= ptrBits*goarch.PtrSize. x must be a pointer into the span.
// heapBitsInSpan(dataSize) must be true. dataSize must be >= typ.Size_.
//x:nosplit
function (mutable span: &Mspan).write_heap_bits_small(x: uintptr, data_size: uintptr, typ: &Type) -> uintptr {
    let mutable scan_size: uintptr = 0
    let src0 = read_uintptr(get_gc_mask(typ))
    let mutable src = src0
    if typ.size_ == goarch::PTR_SIZE {
        src = (1 << (data_size / goarch::PTR_SIZE)) - 1
        scan_size = data_size
    } else {
        if DOUBLE_CHECK_HEAP_SET_TYPE and not ASANENABLED and data_size % typ.size_ != 0 {
            throw("runtime: (*mspan).writeHeapBitsSmall: dataSize is not a multiple of typ.Size_")
        }
        scan_size = typ.ptr_bytes
        {
            let mutable i = typ.size_
            while i < data_size {
                src |= src0 << (i / goarch::PTR_SIZE)
                scan_size += typ.size_
                i += typ.size_
            }
        }
        if ASANENABLED {
            src &= (1 << (data_size / goarch::PTR_SIZE)) - 1
        }
    }
    let (dst_base, _) = span_heap_bits_range(span.base(), PAGE_SIZE_inner_2, span.elemsize)
    let dst = dst_base as unsafe::Pointer
    let o = (x - span.base()) / goarch::PTR_SIZE
    let i = o / PTR_BITS
    let j = o % PTR_BITS
    let bits = span.elemsize / goarch::PTR_SIZE
    if j + bits > PTR_BITS {
        let bits0 = PTR_BITS - j
        let bits1 = bits - bits0
        let mutable dst0 = add(dst, (i + 0) * goarch::PTR_SIZE) as &uintptr
        let mutable dst1 = add(dst, (i + 1) * goarch::PTR_SIZE) as &uintptr
        *dst0 = (*dst0 & (~(0 as uintptr) >> bits0)) | (src << j)
        *dst1 = (*dst1 & ~((1 << bits1) - 1)) | (src >> bits0)
    } else {
        let mutable dst = add(dst, i * goarch::PTR_SIZE) as &uintptr
        *dst = (*dst & ~(((1 << bits) - 1) << j)) | (src << j)
    }
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK {
        let src_read = span.heap_bits_small_for_addr(x)
        if src_read != src {
            print("runtime: x=", x as hex, " i=", i, " j=", j, " bits=", bits, "\n")
            print("runtime: dataSize=", data_size, " typ.Size_=", typ.size_, " typ.PtrBytes=", typ.ptr_bytes, "\n")
            print("runtime: src0=", src0 as hex, " src=", src as hex, " srcRead=", src_read as hex, "\n")
            throw("bad pointer bits written for small object")
        }
    }
    return scan_size
}

const DOUBLE_CHECK_HEAP_SET_TYPE = DOUBLE_CHECK_MALLOC

//x:linkname heap_set_type_no_header runtime.heapSetTypeNoHeader
function heap_set_type_no_header(x: uintptr, data_size: uintptr, typ: &Type, mutable span: &Mspan) -> uintptr {
    if DOUBLE_CHECK_HEAP_SET_TYPE and (not heap_bits_in_span(data_size) or not heap_bits_in_span(span.elemsize)) {
        throw("tried to write heap bits, but no heap bits in span")
    }
    let scan_size = span.write_heap_bits_small(x, data_size, typ)
    if DOUBLE_CHECK_HEAP_SET_TYPE {
        double_check_heap_type(x, data_size, typ, nil, span)
    }
    return scan_size
}

//x:linkname heap_set_type_small_header runtime.heapSetTypeSmallHeader
function heap_set_type_small_header(x: uintptr, data_size: uintptr, typ: &Type, mutable header: &&Type, span: &Mspan) -> uintptr {
    if header == nil {
        throw("runtime: pointer to heap type header nil?")
    }
    *header = typ
    if DOUBLE_CHECK_HEAP_SET_TYPE {
        double_check_heap_type(x, data_size, typ, header, span)
    }
    return span.elemsize
}

//x:linkname heap_set_type_large runtime.heapSetTypeLarge
function heap_set_type_large(x: uintptr, data_size: uintptr, typ: &Type, mutable span: &Mspan) -> uintptr {
    let gctyp = typ
    atomic::storep_no_wb((&span.large_type) as unsafe::Pointer, gctyp as unsafe::Pointer)
    if DOUBLE_CHECK_HEAP_SET_TYPE {
        double_check_heap_type(x, data_size, typ, &span.large_type, span)
    }
    return span.elemsize
}

//x:linkname double_check_heap_type runtime.doubleCheckHeapType
function double_check_heap_type(x: uintptr, data_size: uintptr, gctyp: &Type, header: &&Type, span: &Mspan) {
    double_check_heap_pointers(x, data_size, gctyp, header, span)
    let mutable max_iter_bytes = span.elemsize
    if header == nil {
        max_iter_bytes = data_size
    }
    let mutable off = align_up_inner((cheaprand_inner() as uintptr) % data_size, goarch::PTR_SIZE)
    let mutable size = data_size - off
    if size == 0 {
        off -= goarch::PTR_SIZE
        size += goarch::PTR_SIZE
    }
    let interior = x + off
    size -= align_down((cheaprand_inner() as uintptr) % size, goarch::PTR_SIZE)
    if size == 0 {
        size = goarch::PTR_SIZE
    }
    size = (size + gctyp.size_ - 1) / gctyp.size_ * gctyp.size_
    if interior + size > x + max_iter_bytes {
        size = x + max_iter_bytes - interior
    }
    double_check_heap_pointers_interior(x, interior, size, data_size, gctyp, header, span)
}

//x:linkname double_check_heap_pointers runtime.doubleCheckHeapPointers
function double_check_heap_pointers(x: uintptr, data_size: uintptr, typ: &Type, header: &&Type, mutable span: &Mspan) {
    let mutable tp = span.type_pointers_of_unchecked(span.obj_base(x))
    let mutable max_iter_bytes = span.elemsize
    if header == nil {
        max_iter_bytes = data_size
    }
    let mutable bad = false
    {
        let mutable i = 0 as uintptr
        while i < max_iter_bytes {
            let mutable want = false
            if i < span.elemsize {
                let off = i % typ.size_
                if off < typ.ptr_bytes {
                    let j = off / goarch::PTR_SIZE
                    want = (*addb(get_gc_mask(typ), j / 8) >> (j % 8)) & 1 != 0
                }
            }
            if want {
                let mutable addr: uintptr = 0
                (tp, addr) = tp.next(x + span.elemsize)
                if addr == 0 {
                    println("runtime: found bad iterator")
                }
                if addr != x + i {
                    print("runtime: addr=", addr as hex, " x+i=", (x + i) as hex, "\n")
                    bad = true
                }
            }
            i += goarch::PTR_SIZE
        }
    }
    if not bad {
        let mutable addr: uintptr = 0
        (tp, addr) = tp.next(x + span.elemsize)
        if addr == 0 {
            return
        }
        println("runtime: extra pointer:", addr as hex)
    }
    print("runtime: hasHeader=", header != nil, " typ.Size_=", typ.size_, " TFlagGCMaskOnDemaind=", typ.t_flag & abi::T_FLAG_GC_MASK_ON_DEMAND != 0, "\n")
    print("runtime: x=", x as hex, " dataSize=", data_size, " elemsize=", span.elemsize, "\n")
    print("runtime: typ=", typ as unsafe::Pointer, " typ.PtrBytes=", typ.ptr_bytes, "\n")
    print("runtime: limit=", (x + span.elemsize) as hex, "\n")
    tp = span.type_pointers_of_unchecked(x)
    dump_type_pointers(tp)
    loop {
        let mutable addr: uintptr = 0
        {
            (tp, addr) = tp.next(x + span.elemsize)
            if addr == 0 {
                println("runtime: would've stopped here")
                dump_type_pointers(tp)
                break
            }
        }
        print("runtime: addr=", addr as hex, "\n")
        dump_type_pointers(tp)
    }
    throw("heapSetType: pointer entry not correct")
}

//x:linkname double_check_heap_pointers_interior runtime.doubleCheckHeapPointersInterior
function double_check_heap_pointers_interior(x: uintptr, interior: uintptr, size: uintptr, data_size: uintptr, typ: &Type, header: &&Type, mutable span: &Mspan) {
    let mutable bad = false
    if interior < x {
        print("runtime: interior=", interior as hex, " x=", x as hex, "\n")
        throw("found bad interior pointer")
    }
    let off = interior - x
    let mutable tp = span.type_pointers_of(interior, size)
    {
        let mutable i = off
        while i < off + size {
            let mutable want = false
            if i < span.elemsize {
                let off = i % typ.size_
                if off < typ.ptr_bytes {
                    let j = off / goarch::PTR_SIZE
                    want = (*addb(get_gc_mask(typ), j / 8) >> (j % 8)) & 1 != 0
                }
            }
            if want {
                let mutable addr: uintptr = 0
                (tp, addr) = tp.next(interior + size)
                if addr == 0 {
                    println("runtime: found bad iterator")
                    bad = true
                }
                if addr != x + i {
                    print("runtime: addr=", addr as hex, " x+i=", (x + i) as hex, "\n")
                    bad = true
                }
            }
            i += goarch::PTR_SIZE
        }
    }
    if not bad {
        let mutable addr: uintptr = 0
        (tp, addr) = tp.next(interior + size)
        if addr == 0 {
            return
        }
        println("runtime: extra pointer:", addr as hex)
    }
    print("runtime: hasHeader=", header != nil, " typ.Size_=", typ.size_, "\n")
    print("runtime: x=", x as hex, " dataSize=", data_size, " elemsize=", span.elemsize, " interior=", interior as hex, " size=", size, "\n")
    print("runtime: limit=", (interior + size) as hex, "\n")
    tp = span.type_pointers_of(interior, size)
    dump_type_pointers(tp)
    loop {
        let mutable addr: uintptr = 0
        {
            (tp, addr) = tp.next(interior + size)
            if addr == 0 {
                println("runtime: would've stopped here")
                dump_type_pointers(tp)
                break
            }
        }
        print("runtime: addr=", addr as hex, "\n")
        dump_type_pointers(tp)
    }
    print("runtime: want: ")
    {
        let mutable i = off
        while i < off + size {
            let mutable want = false
            if i < data_size {
                let off = i % typ.size_
                if off < typ.ptr_bytes {
                    let j = off / goarch::PTR_SIZE
                    want = (*addb(get_gc_mask(typ), j / 8) >> (j % 8)) & 1 != 0
                }
            }
            if want {
                print("1")
            } else {
                print("0")
            }
            i += goarch::PTR_SIZE
        }
    }
    println()
    throw("heapSetType: pointer entry not correct")
}

//x:linkname double_check_type_pointers_of_type runtime.doubleCheckTypePointersOfType
//x:nosplit
function double_check_type_pointers_of_type(mutable s: &Mspan, mutable typ: &Type, addr: uintptr, size: uintptr) {
    if typ == nil {
        return
    }
    if typ.kind() == abi::INTERFACE {
        return
    }
    let mutable tp0 = s.type_pointers_of_type(typ, addr)
    let mutable tp1 = s.type_pointers_of(addr, size)
    let mutable failed = false
    loop {
        let mutable addr0: uintptr = 0
        let mutable addr1: uintptr = 0
        (tp0, addr0) = tp0.next(addr + size)
        (tp1, addr1) = tp1.next(addr + size)
        if addr0 != addr1 {
            failed = true
            break
        }
        if addr0 == 0 {
            break
        }
    }
    if failed {
        let mutable tp0 = s.type_pointers_of_type(typ, addr)
        let mutable tp1 = s.type_pointers_of(addr, size)
        print("runtime: addr=", addr as hex, " size=", size, "\n")
        print("runtime: type=", to_r_type(typ).string(), "\n")
        dump_type_pointers(tp0)
        dump_type_pointers(tp1)
        loop {
            let mutable addr0: uintptr = 0
            let mutable addr1: uintptr = 0
            (tp0, addr0) = tp0.next(addr + size)
            (tp1, addr1) = tp1.next(addr + size)
            print("runtime: ", addr0 as hex, " ", addr1 as hex, "\n")
            if addr0 == 0 and addr1 == 0 {
                break
            }
        }
        throw("mismatch between typePointersOfType and typePointersOf")
    }
}

//x:linkname dump_type_pointers runtime.dumpTypePointers
function dump_type_pointers(tp: TypePointers) {
    print("runtime: tp.elem=", tp.elem as hex, " tp.typ=", tp.typ as unsafe::Pointer, "\n")
    print("runtime: tp.addr=", tp.addr as hex, " tp.mask=")
    {
        let mutable i = 0 as uintptr
        while i < PTR_BITS {
            if tp.mask & ((1 as uintptr) << i) != 0 {
                print("1")
            } else {
                print("0")
            }
            i += 1
        }
    }
    println()
}

// addb returns the byte pointer p+n.
//x:nowritebarrier
//x:nosplit
function addb(p: &byte, n: uintptr) -> &byte {
    return ((p as unsafe::Pointer as uintptr) + n) as unsafe::Pointer as &byte
}

// subtractb returns the byte pointer p-n.
//x:nowritebarrier
//x:nosplit
function subtractb(p: &byte, n: uintptr) -> &byte {
    return ((p as unsafe::Pointer as uintptr) - n) as unsafe::Pointer as &byte
}

// add1 returns the byte pointer p+1.
//x:nowritebarrier
//x:nosplit
function add1(p: &byte) -> &byte {
    return ((p as unsafe::Pointer as uintptr) + 1) as unsafe::Pointer as &byte
}

// subtract1 returns the byte pointer p-1.
// nosplit because it is used during write barriers and must not be preempted.
//x:nowritebarrier
//x:nosplit
function subtract1(p: &byte) -> &byte {
    return ((p as unsafe::Pointer as uintptr) - 1) as unsafe::Pointer as &byte
}

// MarkBits provides access to the mark bit for an object in the heap.
// bytep points to the byte holding the mark bit.
// mask is a byte with a single bit set that can be &ed with *bytep
// to see if the bit has been set.
// *m.byte&m.mask != 0 indicates the mark bit is set.
// index can be used along with span information to generate
// the address of the object in the heap.
// We maintain one set of mark bits for allocation and one for
// marking purposes.
struct MarkBits {
    bytep: &uint8,
    mask: uint8,
    index: uintptr,
}

//x:nosplit
function (mutable s: &Mspan).alloc_bits_for_index(alloc_bit_index: uintptr) -> MarkBits {
    let (bytep, mask) = s.alloc_bits.bitp(alloc_bit_index)
    return MarkBits { bytep: bytep, mask: mask, index: alloc_bit_index }
}

// Mspan.refill_alloc_cache takes 8 bytes s.allocBits starting at whichByte
// and negates them so that ctz (count trailing zeros) instructions
// can be used. It then places these 8 bytes into the cached 64 bit
// s.allocCache.
function (mutable s: &Mspan).refill_alloc_cache(which_byte: uint16) {
    let bytes = s.alloc_bits.bytep(which_byte as uintptr) as unsafe::Pointer as &[uint8; 8]
    let mutable a_cache = 0 as uint64
    a_cache |= bytes[0] as uint64
    a_cache |= (bytes[1] as uint64) << (1 * 8)
    a_cache |= (bytes[2] as uint64) << (2 * 8)
    a_cache |= (bytes[3] as uint64) << (3 * 8)
    a_cache |= (bytes[4] as uint64) << (4 * 8)
    a_cache |= (bytes[5] as uint64) << (5 * 8)
    a_cache |= (bytes[6] as uint64) << (6 * 8)
    a_cache |= (bytes[7] as uint64) << (7 * 8)
    s.alloc_cache = ~a_cache
}

// Mspan.next_free_index returns the index of the next free object in s at
// or after s.freeindex.
// There are hardware instructions that can be used to make this
// faster if profiling warrants it.
function (mutable s: &Mspan).next_free_index() -> uint16 {
    let mutable sfreeindex = s.freeindex
    let snelems = s.nelems
    if sfreeindex == snelems {
        return sfreeindex
    }
    if sfreeindex > snelems {
        throw("s.freeindex > s.nelems")
    }
    let mutable a_cache = s.alloc_cache
    let mutable bit_index = sys::trailing_zeros64(a_cache)
    while bit_index == 64 {
        sfreeindex = (sfreeindex + 64) & ~((64 - 1) as uint16)
        if sfreeindex >= snelems {
            s.freeindex = snelems
            return snelems
        }
        let which_byte = sfreeindex / 8
        s.refill_alloc_cache(which_byte)
        a_cache = s.alloc_cache
        bit_index = sys::trailing_zeros64(a_cache)
    }
    let result = sfreeindex + (bit_index as uint16)
    if result >= snelems {
        s.freeindex = snelems
        return snelems
    }
    s.alloc_cache >>= (bit_index + 1) as uint
    sfreeindex = result + 1
    if sfreeindex % 64 == 0 and sfreeindex != snelems {
        let which_byte = sfreeindex / 8
        s.refill_alloc_cache(which_byte)
    }
    s.freeindex = sfreeindex
    return result
}

// Mspan.is_free reports whether the index'th object in s is unallocated.
// The caller must ensure s.state is mSpanInUse, and there must have
// been no preemption points since ensuring this (which could allow a
// GC transition, which would allow the state to change).
// Callers must ensure that the index passed here must not have been
// produced from a pointer that came from 'thin air', as might happen
// with conservative scanning.
function (mutable s: &Mspan).is_free(index: uintptr) -> boolean {
    if index < s.freeindex as uintptr {
        return false
    }
    let (bytep, mask) = s.alloc_bits.bitp(index)
    return *bytep & mask == 0
}

// Mspan.is_free_or_newly_allocated reports whether the index'th object in s is
// either unallocated or has been allocated since the beginning of the
// last mark phase.
// The caller must ensure s.state is mSpanInUse, and there must have
// been no preemption points since ensuring this (which could allow a
// GC transition, which would allow the state to change).
// Callers must ensure that the index passed here must not have been
// produced from a pointer that came from 'thin air', as might happen
// with conservative scanning, unless the GC is currently in the mark
// phase. If the GC is currently in the mark phase, this function is
// safe to call for out-of-thin-air pointers.
function (mutable s: &Mspan).is_free_or_newly_allocated(index: uintptr) -> boolean {
    if index < s.free_index_for_scan as uintptr {
        return false
    }
    let (bytep, mask) = s.alloc_bits.bitp(index)
    return *bytep & mask == 0
}

// Mspan.divide_by_elem_size returns n/s.elemsize.
// n must be within [0, s.npages*_PageSize),
// or may be exactly s.npages*_PageSize
// if s.elemsize is from sizeclasses.go.
// nosplit, because it is called by objIndex, which is nosplit
//x:nosplit
function (s: &Mspan).divide_by_elem_size(n: uintptr) -> uintptr {
    const DOUBLE_CHECK = false
    let q = (((n as uint64) * (s.div_mul as uint64)) >> 32) as uintptr
    if DOUBLE_CHECK and q != n / s.elemsize {
        println(n, "/", s.elemsize, "should be", n / s.elemsize, "but got", q)
        throw("bad magic division")
    }
    return q
}

// nosplit, because it is called by other nosplit code like findObject
//x:nosplit
function (mutable s: &Mspan).obj_index(p: uintptr) -> uintptr {
    return s.divide_by_elem_size(p - s.base())
}

//x:linkname mark_bits_for_addr runtime.markBitsForAddr
function mark_bits_for_addr(p: uintptr) -> MarkBits {
    let mutable s = span_of(p)
    let obj_index = s.obj_index(p)
    return s.mark_bits_for_index(obj_index)
}

// MarkBits.is_marked reports whether mark bit m is set.
function (m: MarkBits).is_marked() -> boolean {
    return *m.bytep & m.mask != 0
}

// MarkBits.set_marked sets the marked bit in the markbits, atomically.
function (m: MarkBits).set_marked() {
    atomic::or8(m.bytep, m.mask)
}

// MarkBits.set_marked_non_atomic sets the marked bit in the markbits, non-atomically.
function (mutable m: MarkBits).set_marked_non_atomic() {
    *m.bytep |= m.mask
}

// MarkBits.clear_marked clears the marked bit in the markbits, atomically.
function (m: MarkBits).clear_marked() {
    atomic::and8(m.bytep, ~m.mask)
}

//x:linkname mark_bits_for_span runtime.markBitsForSpan
// mark_bits_for_span returns the markBits for the span base address base.
function mark_bits_for_span(base: uintptr) -> MarkBits {
    let mutable mbits = MarkBits {}
    mbits = mark_bits_for_addr(base)
    if mbits.mask != 1 {
        throw("markBitsForSpan: unaligned start")
    }
    return mbits
}

//x:linkname is_marked_or_not_in_heap runtime.isMarkedOrNotInHeap
// is_marked_or_not_in_heap returns true if a pointer is in the heap and marked,
// or if the pointer is not in the heap. Used by task leak detection
// to determine if concurrency resources are reachable in memory.
function is_marked_or_not_in_heap(p: unsafe::Pointer) -> boolean {
    let (obj, mutable span, obj_index) = find_object(p as uintptr, 0, 0)
    if obj != 0 {
        let mbits = span.mark_bits_for_index(obj_index)
        return mbits.is_marked()
    }
    return true
}

// MarkBits.advance advances the markBits to the next object in the span.
function (mutable m: &MarkBits).advance() {
    if m.mask == 1 << 7 {
        m.bytep = ((m.bytep as unsafe::Pointer as uintptr) + 1) as unsafe::Pointer as &uint8
        m.mask = 1
    } else {
        m.mask = m.mask << 1
    }
    m.index += 1
}

// CLOBBERDEAD_PTR_inner is a special value that is used by the compiler to
// clobber dead stack slots, when -clobberdead flag is set.
const CLOBBERDEAD_PTR_inner = (0xdeaddead | (0xdeaddead << ((~(0 as uintptr) >> 63) * 32))) as uintptr

//x:linkname bad_pointer runtime.badPointer
// bad_pointer throws bad pointer in heap panic.
function bad_pointer(mutable s: &Mspan, p: uintptr, ref_base: uintptr, ref_off: uintptr) {
    printlock()
    print("runtime: pointer ", p as hex)
    if s != nil {
        let state = s.state.get()
        if state != M_SPAN_IN_USE {
            print(" to unallocated span")
        } else {
            print(" to unused region of span")
        }
        print(" span.base()=", s.base() as hex, " span.limit=", s.limit as hex, " span.state=", state)
    }
    print("\n")
    if ref_base != 0 {
        print("runtime: found in object at *(", ref_base as hex, "+", ref_off as hex, ")\n")
        gc_dump_object("object", ref_base, ref_off)
    }
    getg_inner().m.traceback = 2
    throw("found bad pointer in Go heap (incorrect use of unsafe or cgo?)")
}

// find_object returns the base address for the heap object containing
// the address p, the object's span, and the index of the object in s.
// If p does not point into a heap object, it returns base == 0.
// If p points is an invalid heap pointer and debug.invalidptr != 0,
// findObject panics.
// refBase and refOff optionally give the base address of the object
// in which the pointer p was found and the byte offset at which it
// was found. These are used for error reporting.
// It is nosplit so it is safe for p to be a pointer to the current task's stack.
// Since p is a uintptr, it would not be adjusted if the stack were to move.
// findObject should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname find_object runtime.findObject
//x:nosplit
function find_object(p: uintptr, ref_base: uintptr, ref_off: uintptr) -> (uintptr, &Mspan, uintptr) {
    let mutable base: uintptr = 0
    let mutable s: &Mspan = nil
    let mutable obj_index: uintptr = 0
    s = span_of(p)
    if s == nil {
        if (GOARCH == "amd64" or GOARCH == "arm64") and p == CLOBBERDEAD_PTR_inner and debug.invalidptr != 0 {
            bad_pointer(s, p, ref_base, ref_off)
        }
        return (base, s, obj_index)
    }
    {
        let state = s.state.get()
        if state != M_SPAN_IN_USE or p < s.base() or p >= s.limit {
            if state == M_SPAN_MANUAL {
                return (base, s, obj_index)
            }
            if debug.invalidptr != 0 {
                bad_pointer(s, p, ref_base, ref_off)
            }
            return (base, s, obj_index)
        }
    }
    obj_index = s.obj_index(p)
    base = s.base() + obj_index * s.elemsize
    return (base, s, obj_index)
}

// reflect_verify_not_in_heap_ptr reports whether converting the not-in-heap pointer into a unsafe.Pointer is ok.
//x:linkname reflect_verify_not_in_heap_ptr reflect.verifyNotInHeapPtr
function reflect_verify_not_in_heap_ptr(p: uintptr) -> boolean {
    return span_of(p) == nil and p != CLOBBERDEAD_PTR_inner
}

const PTR_BITS = 8 * goarch::PTR_SIZE

//x:linkname bulk_barrier_bitmap runtime.bulkBarrierBitmap
// bulk_barrier_bitmap executes write barriers for copying from [src,
// src+size) to [dst, dst+size) using a 1-bit pointer bitmap. src is
// assumed to start maskOffset bytes into the data covered by the
// bitmap in bits (which may not be a multiple of 8).
// This is used by bulkBarrierPreWrite for writes to data and BSS.
//x:nosplit
function bulk_barrier_bitmap(dst: uintptr, src: uintptr, size: uintptr, mask_offset: uintptr, mutable bits: &uint8) {
    let word = mask_offset / goarch::PTR_SIZE
    bits = addb(bits, word / 8)
    let mutable mask = (1 as uint8) << (word % 8)
    let mutable buf = &getg_inner().m.p.ptr().wb_buf
    {
        let mutable i = 0 as uintptr
        while i < size {
            if mask == 0 {
                bits = addb(bits, 1)
                if *bits == 0 {
                    i += 7 * goarch::PTR_SIZE
                    i += goarch::PTR_SIZE
                    continue
                }
                mask = 1
            }
            if *bits & mask != 0 {
                let dstx = (dst + i) as unsafe::Pointer as &uintptr
                if src == 0 {
                    let mutable p = buf.get1()
                    p[0] = *dstx
                } else {
                    let srcx = (src + i) as unsafe::Pointer as &uintptr
                    let mutable p = buf.get2()
                    p[0] = *dstx
                    p[1] = *srcx
                }
            }
            mask <<= 1
            i += goarch::PTR_SIZE
        }
    }
}

//x:linkname type_bits_bulk_barrier runtime.typeBitsBulkBarrier
// type_bits_bulk_barrier executes a write barrier for every
// pointer that would be copied from [src, src+size) to [dst,
// dst+size) by a memmove using the type bitmap to locate those
// pointer slots.
// The type typ must correspond exactly to [src, src+size) and [dst, dst+size).
// dst, src, and size must be pointer-aligned.
// Must not be preempted because it typically runs right before memmove,
// and the GC must observe them as an atomic action.
// Callers must perform cgo checks if goexperiment.CgoCheck2.
//x:nosplit
function type_bits_bulk_barrier(typ: &Type, dst: uintptr, src: uintptr, size: uintptr) {
    if typ == nil {
        throw("runtime: typeBitsBulkBarrier without type")
    }
    if typ.size_ != size {
        println("runtime: typeBitsBulkBarrier with type ", to_r_type(typ).string(), " of size ", typ.size_, " but memory size", size)
        throw("runtime: invalid typeBitsBulkBarrier")
    }
    if not write_barrier.enabled {
        return
    }
    let mutable ptrmask = get_gc_mask(typ)
    let mutable buf = &getg_inner().m.p.ptr().wb_buf
    let mutable bits: uint32 = 0
    {
        let mutable i = 0 as uintptr
        while i < typ.ptr_bytes {
            if i & (goarch::PTR_SIZE * 8 - 1) == 0 {
                bits = (*ptrmask) as uint32
                ptrmask = addb(ptrmask, 1)
            } else {
                bits = bits >> 1
            }
            if bits & 1 != 0 {
                let dstx = (dst + i) as unsafe::Pointer as &uintptr
                let srcx = (src + i) as unsafe::Pointer as &uintptr
                let mutable p = buf.get2()
                p[0] = *dstx
                p[1] = *srcx
            }
            i += goarch::PTR_SIZE
        }
    }
}

// Mspan.count_alloc returns the number of objects allocated in span s by
// scanning the mark bitmap.
function (mutable s: &Mspan).count_alloc() -> integer {
    let mutable count = 0
    let bytes = div_round_up(s.nelems as uintptr, 8)
    {
        let mutable i = 0 as uintptr
        while i < bytes {
            let mrk_bits = *(s.gcmark_bits.bytep(i) as unsafe::Pointer as &uint64)
            count += sys::ones_count64(mrk_bits)
            i += 8
        }
    }
    return count
}

//x:linkname read_uintptr runtime.readUintptr
// Read the bytes starting at the aligned pointer p into a uintptr.
// Read is little-endian.
function read_uintptr(p: &byte) -> uintptr {
    let x = *(p as unsafe::Pointer as &uintptr)
    if goarch::BIG_ENDIAN {
        if goarch::PTR_SIZE == 8 {
            return sys::bswap64(x as uint64) as uintptr
        }
        return sys::bswap32(x as uint32) as uintptr
    }
    return x
}

//x:linkname debug_ptrmask runtime.debugPtrmask
let mutable debug_ptrmask: struct { lock: Mutex_inner, data: &byte }

//x:linkname prog_to_pointer_mask runtime.progToPointerMask
// prog_to_pointer_mask returns the 1-bit pointer mask output by the GC program prog.
// size the size of the region described by prog, in bytes.
// The resulting bitvector will have no more than size/goarch.PtrSize bits.
function prog_to_pointer_mask(prog: &byte, size: uintptr) -> Bitvector {
    let mutable n = (size / goarch::PTR_SIZE + 7) / 8
    let mutable x = (persistentalloc(n + 1, 1, &memstats.buckhash_sys) as &[byte; 1 << 30])[..<n + 1]
    x[x.length() - 1] = 0xa1
    n = run_gc_prog(prog, &x[0])
    if x[x.length() - 1] != 0xa1 {
        throw("progToPointerMask: overflow")
    }
    return Bitvector { n: n as int32, bytedata: &x[0] }
}

//x:linkname run_gc_prog runtime.runGCProg
// run_gc_prog returns the number of 1-bit entries written to memory.
function run_gc_prog(prog: &byte, mutable dst: &byte) -> uintptr {
    let dst_start = dst
    let mutable bits: uintptr = 0
    let mutable nbits: uintptr = 0
    let mutable p = prog
    label 'run:
    loop {
        while nbits >= 8 {
            *dst = bits as uint8
            dst = add1(dst)
            bits >>= 8
            nbits -= 8
        }
        let inst = (*p) as uintptr
        p = add1(p)
        let mutable n = inst & 0x7F
        if inst & 0x80 == 0 {
            if n == 0 {
                break 'run
            }
            let nbyte = n / 8
            {
                let mutable i = 0 as uintptr
                while i < nbyte {
                    bits |= ((*p) as uintptr) << nbits
                    p = add1(p)
                    *dst = bits as uint8
                    dst = add1(dst)
                    bits >>= 8
                    i += 1
                }
            }
            {
                n %= 8
                if n > 0 {
                    bits |= ((*p) as uintptr) << nbits
                    p = add1(p)
                    nbits += n
                }
            }
            continue 'run
        }
        if n == 0 {
            {
                let mutable off = 0 as uint
                loop {
                    let x = (*p) as uintptr
                    p = add1(p)
                    n |= (x & 0x7F) << off
                    if x & 0x80 == 0 {
                        break
                    }
                    off += 7
                }
            }
        }
        let mutable c = 0 as uintptr
        {
            let mutable off = 0 as uint
            loop {
                let x = (*p) as uintptr
                p = add1(p)
                c |= (x & 0x7F) << off
                if x & 0x80 == 0 {
                    break
                }
                off += 7
            }
        }
        c *= n
        let mutable src = dst
        const MAX_BITS = goarch::PTR_SIZE * 8 - 7
        if n <= MAX_BITS {
            let mutable pattern = bits
            let mutable npattern = nbits
            src = subtract1(src)
            while npattern < n {
                pattern <<= 8
                pattern |= (*src) as uintptr
                src = subtract1(src)
                npattern += 8
            }
            if npattern > n {
                pattern >>= npattern - n
                npattern = n
            }
            if npattern == 1 {
                if pattern == 1 {
                    pattern = (1 << MAX_BITS) - 1
                    npattern = MAX_BITS
                } else {
                    npattern = c
                }
            } else {
                let mutable b = pattern
                let mutable nb = npattern
                if nb + nb <= MAX_BITS {
                    while nb <= goarch::PTR_SIZE * 8 {
                        b |= b << nb
                        nb += nb
                    }
                    nb = MAX_BITS / npattern * npattern
                    b &= (1 << nb) - 1
                    pattern = b
                    npattern = nb
                }
            }
            while c >= npattern {
                bits |= pattern << nbits
                nbits += npattern
                while nbits >= 8 {
                    *dst = bits as uint8
                    dst = add1(dst)
                    bits >>= 8
                    nbits -= 8
                }
                c -= npattern
            }
            if c > 0 {
                pattern &= (1 << c) - 1
                bits |= pattern << nbits
                nbits += c
            }
            continue 'run
        }
        let off = n - nbits
        src = subtractb(src, (off + 7) / 8)
        {
            let frag = off & 7
            if frag != 0 {
                bits |= (((*src) as uintptr) >> (8 - frag)) << nbits
                src = add1(src)
                nbits += frag
                c -= frag
            }
        }
        {
            let mutable i = c / 8
            while i > 0 {
                bits |= ((*src) as uintptr) << nbits
                src = add1(src)
                *dst = bits as uint8
                dst = add1(dst)
                bits >>= 8
                i -= 1
            }
        }
        {
            c %= 8
            if c > 0 {
                bits |= (((*src) as uintptr) & ((1 << c) - 1)) << nbits
                nbits += c
            }
        }
    }
    let total_bits = ((dst as unsafe::Pointer as uintptr) - (dst_start as unsafe::Pointer as uintptr)) * 8 + nbits
    nbits += -nbits & 7
    while nbits > 0 {
        *dst = bits as uint8
        dst = add1(dst)
        bits >>= 8
        nbits -= 8
    }
    return total_bits
}

//x:linkname dump_gc_prog runtime.dumpGCProg
function dump_gc_prog(mutable p: &byte) {
    let mutable nptr = 0
    loop {
        let x = *p
        p = add1(p)
        if x == 0 {
            print("\t", nptr, " end\n")
            break
        }
        if x & 0x80 == 0 {
            print("\t", nptr, " lit ", x, ":")
            let n = ((x + 7) as integer) / 8
            {
                let mutable i = 0
                while i < n {
                    print(" ", (*p) as hex)
                    p = add1(p)
                    i += 1
                }
            }
            print("\n")
            nptr += x as integer
        } else {
            let mutable nbit = (x & ~(0x80 as byte)) as integer
            if nbit == 0 {
                {
                    let mutable nb = 0 as uint
                    loop {
                        let x = *p
                        p = add1(p)
                        nbit |= ((x & 0x7f) as integer) << nb
                        if x & 0x80 == 0 {
                            break
                        }
                        nb += 7
                    }
                }
            }
            let mutable count = 0
            {
                let mutable nb = 0 as uint
                loop {
                    let x = *p
                    p = add1(p)
                    count |= ((x & 0x7f) as integer) << nb
                    if x & 0x80 == 0 {
                        break
                    }
                    nb += 7
                }
            }
            print("\t", nptr, " repeat ", nbit, " × ", count, "\n")
            nptr += nbit * count
        }
    }
}

// reflect_gcbits returns the GC type info for x, for testing.
// The result is the bitmap entries (0 or 1), one entry per byte.
//x:linkname reflect_gcbits reflect.gcbits
function reflect_gcbits(x: any) -> [byte] {
    return pointer_mask_inner(x)
}

//x:linkname pointer_mask_inner runtime.pointerMask
// Returns GC type info for the pointer stored in ep for testing.
// If ep points to the stack, only static live information will be returned
// (i.e. not for objects which are only dynamically live stack objects).
function pointer_mask_inner(mutable ep: any) -> [byte] {
    let mutable mask: [byte] = nil
    let e = *eface_of(&ep)
    let p = e.data
    let mutable t = e.type
    let mutable et: &Type = nil
    if t.kind() != abi::POINTER {
        throw("bad argument to getgcmask: expected type to be a pointer to the value type whose mask is being queried")
    }
    et = (t as unsafe::Pointer as &Ptrtype).elem
    for datap in active_modules() {
        if datap.data <= p as uintptr and p as uintptr < datap.edata {
            let bitmap = datap.gcdatamask.bytedata
            let n = et.size_
            mask = ([byte])::with_length(n / goarch::PTR_SIZE)
            {
                let mutable i = 0 as uintptr
                while i < n {
                    let off = ((p as uintptr) + i - datap.data) / goarch::PTR_SIZE
                    mask[i / goarch::PTR_SIZE] = (*addb(bitmap, off / 8) >> (off % 8)) & 1
                    i += goarch::PTR_SIZE
                }
            }
            return mask
        }
        if datap.bss <= p as uintptr and p as uintptr < datap.ebss {
            let bitmap = datap.gcbssmask.bytedata
            let n = et.size_
            mask = ([byte])::with_length(n / goarch::PTR_SIZE)
            {
                let mutable i = 0 as uintptr
                while i < n {
                    let off = ((p as uintptr) + i - datap.bss) / goarch::PTR_SIZE
                    mask[i / goarch::PTR_SIZE] = (*addb(bitmap, off / 8) >> (off % 8)) & 1
                    i += goarch::PTR_SIZE
                }
            }
            return mask
        }
    }
    {
        let (mutable base, mutable s, _) = find_object(p as uintptr, 0, 0)
        if base != 0 {
            if s.spanclass.noscan() {
                return nil
            }
            let limit = base + s.elemsize
            let mutable tp = s.type_pointers_of_unchecked(base)
            base = tp.addr
            let mutable mask_from_heap = ([byte])::with_length((limit - base) / goarch::PTR_SIZE)
            loop {
                let mutable addr: uintptr = 0
                {
                    (tp, addr) = tp.next(limit)
                    if addr == 0 {
                        break
                    }
                }
                mask_from_heap[(addr - base) / goarch::PTR_SIZE] = 1
            }
            {
                let mutable i = limit
                while i < s.elemsize {
                    if *(i as unsafe::Pointer as &byte) != 0 {
                        throw("found non-zeroed tail of allocation")
                    }
                    i += 1
                }
            }
            while mask_from_heap.length() > 0 and mask_from_heap[mask_from_heap.length() - 1] == 0 {
                mask_from_heap = mask_from_heap[..<mask_from_heap.length() - 1]
            }
            let mutable mask_from_type = ([byte])::with_length((limit - base) / goarch::PTR_SIZE)
            tp = s.type_pointers_of_type(et, base)
            loop {
                let mutable addr: uintptr = 0
                {
                    (tp, addr) = tp.next(limit)
                    if addr == 0 {
                        break
                    }
                }
                mask_from_type[(addr - base) / goarch::PTR_SIZE] = 1
            }
            let mutable differs = false
            for i in 0..<mask_from_heap.length() {
                if mask_from_heap[i] != mask_from_type[i] {
                    differs = true
                    break
                }
            }
            if differs {
                print("runtime: heap mask=")
                for b in mask_from_heap {
                    print(b)
                }
                println()
                print("runtime: type mask=")
                for b in mask_from_type {
                    print(b)
                }
                println()
                print("runtime: type=", to_r_type(et).string(), "\n")
                throw("found two different masks from two different methods")
            }
            mask = mask_from_heap
            keep_alive(ep)
            return mask
        }
    }
    {
        let gp = getg_inner()
        if gp.m.curg.stack.lo <= p as uintptr and p as uintptr < gp.m.curg.stack.hi {
            let mutable found = false
            let mutable u = Unwinder {}
            {
                u.init_at(gp.m.curg.sched.pc, gp.m.curg.sched.sp, 0, gp.m.curg, 0)
                while u.valid() {
                    if u.frame.sp <= p as uintptr and p as uintptr < u.frame.varp {
                        found = true
                        break
                    }
                    u.next()
                }
            }
            if found {
                let (mutable locals, _, _) = u.frame.get_stack_map(false)
                if locals.n == 0 {
                    return mask
                }
                let size = (locals.n as uintptr) * goarch::PTR_SIZE
                let n = (t as unsafe::Pointer as &Ptrtype).elem.size_
                mask = ([byte])::with_length(n / goarch::PTR_SIZE)
                {
                    let mutable i = 0 as uintptr
                    while i < n {
                        let off = ((p as uintptr) + i - u.frame.varp + size) / goarch::PTR_SIZE
                        mask[i / goarch::PTR_SIZE] = locals.ptrbit(off)
                        i += goarch::PTR_SIZE
                    }
                }
            }
            return mask
        }
    }
    return mask
}
