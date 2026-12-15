// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains stub functions that are not meant to be called directly,
// but that will be assembled together using the inlining logic in runtime/_mkmalloc
// to produce a full mallocgc function that's specialized for a span class
// or specific size in the case of the tiny allocator.
//
// To generate the specialized mallocgc functions, do 'go run .' inside runtime/_mkmalloc.
//
// To assemble a mallocgc function, the mallocStub function is cloned, and the call to
// inlinedMalloc is replaced with the inlined body of smallStub or tinyStub,
// depending on the parameters being specialized.
//
// The size_ (for the tiny case) and elemsize_, sizeclass_, noscanint_, and isNoScan_ (for all
// three cases) identifiers are replaced with the value of the parameter in the specialized case.
// The nextFreeFastStub, nextFreeFastTiny, heapSetTypeNoHeaderStub, and writeHeapBitsSmallStub
// functions are also inlined by _mkmalloc.

// X 0.0.3 — src/runtime/malloc_stubs.x
module runtime

import internal.goarch
import internal.goexperiment
import internal.runtime.sys
import unsafe

// These identifiers will all be replaced by the inliner. So their values don't
// really matter: they just need to be set so that the stub functions, which
// will never be used on their own, can compile. elemsize_ can't be  set to
// zero because we divide by it in nextFreeFastTiny, and the compiler would
// complain about a division by zero. Its replaced value will always be greater
// than zero.
const ELEMSIZE_ = 8

const SIZECLASS_ = 0

const NOSCANINT_ = 0

const IS_NO_SCAN_ = false

const SIZE_ = 0

const IS_TINY_ = false

const IS_SLOW_PATH_ = false

function malloc0(size: uintptr, typ: &Type, needzero: boolean) -> unsafe::Pointer {
    if DOUBLE_CHECK_MALLOC {
        if gcphase == G_CMARKTERMINATION {
            throw("mallocgc called with gcphase == _GCmarktermination")
        }
    }
    return (&zerobase) as unsafe::Pointer
}

//x:linkname malloc_panic runtime.mallocPanic
function malloc_panic(size: uintptr, typ: &Type, needzero: boolean) -> unsafe::Pointer {
    panic("not defined for sizeclass")
}

//x:linkname mallocgc_slow_path_stub runtime.mallocgcSlowPathStub
function mallocgc_slow_path_stub(size: uintptr, typ: &Type, needzero: boolean, spc: SpanClass, elemsize: uintptr) -> unsafe::Pointer {
    return malloc_stub(size, typ, needzero)
}

//x:linkname malloc_stub runtime.mallocStub
// WARNING: mallocStub does not do any work for sanitizers so callers need
// to steer out of this codepath early if sanitizers are enabled.
function malloc_stub(size: uintptr, typ: &Type, needzero: boolean) -> unsafe::Pointer {
    if DOUBLE_CHECK_MALLOC {
        if gcphase == G_CMARKTERMINATION {
            throw("mallocgc called with gcphase == _GCmarktermination")
        }
    }
    let mutable mp: &M_inner = nil
    if not IS_SLOW_PATH_ {
        mp = acquirem_inner()
        let force_slow_path = debug.malloc or gc_blacken_enabled != 0 or (goexperiment::RUNTIME_SECRET and getg_inner().secret > 0)
        if force_slow_path {
            releasem_inner(mp)
            if IS_TINY_ {
                return mallocgc_tiny_slow_path(size, typ, needzero)
            } else {
                const SPC = ((SIZECLASS_ << 1) as SpanClass) | (NOSCANINT_ as SpanClass)
                const ELEMSIZE = ELEMSIZE_ as uintptr
                return mallocgc_slow_path_stub(size, typ, needzero, SPC, ELEMSIZE)
            }
        }
        lock_rank_may_queue_finalizer()
    } else {
        if IS_TINY_ {
            let gp = getg_inner()
            if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
                return mallocgc_small_no_scan_sc2(size, typ, needzero)
            }
        }
        lock_rank_may_queue_finalizer()
        if debug.malloc {
            {
                let x = pre_mallocgc_debug(size, typ)
                if x != nil {
                    return x
                }
            }
        }
        if gc_blacken_enabled != 0 {
            deduct_assist_credit(size)
        }
        mp = acquirem_inner()
    }
    return inlined_malloc(mp, size, typ, needzero)
}

//x:linkname post_mallocgc runtime.postMallocgc
function post_mallocgc(x: unsafe::Pointer, typ: &Type, size: uintptr, elemsize: uintptr) {
    if IS_SLOW_PATH_ and not IS_TINY_ {
        let gp = getg_inner()
        if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
            add_secret(x, size)
        }
    }
    if IS_SLOW_PATH_ and gc_blacken_enabled != 0 and elemsize != 0 {
        {
            let mutable assist_g = getg_inner().m.curg
            if assist_g != nil {
                assist_g.gc_assist_bytes -= (elemsize - size) as int64
            }
        }
    }
    if IS_SLOW_PATH_ and debug.malloc {
        post_mallocgc_debug(x, elemsize, typ)
    }
}

//x:linkname deduct_assist_credit runtime.deductAssistCredit
// deduct_assist_credit reduces the current G's GC assist credit
// by size bytes, and assists the GC if necessary.
// Caller must be preemptible.
// Defined here so it can be inlined by mkmalloc.
function deduct_assist_credit(size: uintptr) {
    let mutable assist_g = getg_inner()
    if assist_g.m.curg != nil {
        assist_g = assist_g.m.curg
    }
    assist_g.gc_assist_bytes -= size as int64
    if assist_g.gc_assist_bytes < 0 {
        gc_assist_alloc(assist_g)
    }
}

//x:linkname inlined_malloc runtime.inlinedMalloc
// inlined_malloc will never be called. It is defined just so that the compiler can compile
// the mallocStub function, which will also never be called, but instead used as a template
// to generate a size-specialized malloc function. The call to inlinedMalloc in mallocStub
// will be replaced with the inlined body of smallStub or tinyStub when generating the
// size-specialized malloc function. See the comment at the top of this file for more
// information.
// The caller must acquirem prior to calling inlinedMalloc, which will releasem
// before returning.
function inlined_malloc(mp: &M_inner, size: uintptr, typ: &Type, needzero: boolean) -> unsafe::Pointer {
    return 0 as uintptr as unsafe::Pointer
}

//x:linkname double_check_small_scan_no_header runtime.doubleCheckSmallScanNoHeader
function double_check_small_scan_no_header(size: uintptr, mutable typ: &Type, mp: &M_inner) {
    if mp.mallocing != 0 {
        throw("malloc deadlock")
    }
    if mp.gsignal == getg_inner() {
        throw("malloc during signal")
    }
    if typ == nil or not typ.pointers() {
        throw("noscan allocated in scan-only path")
    }
    if not heap_bits_in_span(size) {
        throw("heap bits in not in span for non-header-only path")
    }
}

//x:linkname small_stub runtime.smallStub
// The caller must acquirem prior to calling smallStub, which will releasem
// before returning.
function small_stub(mutable mp: &M_inner, size: uintptr, typ: &Type, needzero: boolean) -> unsafe::Pointer {
    const SIZECLASS = SIZECLASS_
    const ELEMSIZE = ELEMSIZE_
    if DOUBLE_CHECK_MALLOC {
        if IS_NO_SCAN_ {
            double_check_small_no_scan(typ, mp)
        }
        if not IS_NO_SCAN_ {
            double_check_small_scan_no_header(size, typ, mp)
        }
    }
    mp.mallocing = 1
    let mutable check_gc_trigger = false
    let mutable c = get_m_cache(mp)
    const SPC = ((SIZECLASS << 1) as SpanClass) | (NOSCANINT_ as SpanClass)
    let mutable span = c.alloc[SPC]
    let mutable v: Gclinkptr = 0
    let mutable x: unsafe::Pointer = nil
    if IS_NO_SCAN_ {
        if RUNTIME_FREEGC_ENABLED_inner and c.has_reusable_noscan(SPC) {
            x = mallocgc_small_noscan_reuse(c, span, SPC, ELEMSIZE, needzero)
            mp.mallocing = 0
            releasem_inner(mp)
            if IS_SLOW_PATH_ {
                jump 'post
            } else {
                return x
            }
        }
    }
    {
        v = next_free_fast_stub(span, ELEMSIZE)
        if v == 0 {
            (v, span, check_gc_trigger) = c.next_free(SPC)
        }
        x = v as unsafe::Pointer
    }
    if IS_NO_SCAN_ {
        if needzero and span.needzero != 0 {
            memclr_no_heap_pointers_inner(x, ELEMSIZE)
        }
    }
    if not IS_NO_SCAN_ {
        if span.needzero != 0 {
            memclr_no_heap_pointers_inner(x, ELEMSIZE)
        }
        if goarch::PTR_SIZE == 8 and ELEMSIZE == 8 {
            c.scan_alloc += 8
        } else {
            let data_size = size
            let x = x as uintptr
            let scan_size = heap_set_type_no_header_stub(x, data_size, typ, span)
            c.scan_alloc += scan_size
        }
    }
    publication_barrier()
    if IS_SLOW_PATH_ and write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= ELEMSIZE as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, ELEMSIZE)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    if check_gc_trigger {
        {
            let t = GcTrigger { kind: GC_TRIGGER_HEAP }
            if t.test() {
                gc_start(t)
            }
        }
    }
    label 'post:
    if IS_SLOW_PATH_ {
        post_mallocgc(x, typ, size, ELEMSIZE)
    }
    return x
}

//x:linkname double_check_small_no_scan runtime.doubleCheckSmallNoScan
function double_check_small_no_scan(mutable typ: &Type, mp: &M_inner) {
    if mp.mallocing != 0 {
        throw("malloc deadlock")
    }
    if mp.gsignal == getg_inner() {
        throw("malloc during signal")
    }
    if typ != nil and typ.pointers() {
        throw("expected noscan type for noscan alloc")
    }
}

//x:linkname double_check_tiny runtime.doubleCheckTiny
function double_check_tiny(size: uintptr, mutable typ: &Type, mp: &M_inner) {
    if mp.mallocing != 0 {
        throw("malloc deadlock")
    }
    if mp.gsignal == getg_inner() {
        throw("malloc during signal")
    }
    if typ != nil and typ.pointers() {
        throw("expected noscan for tiny alloc")
    }
}

//x:linkname tiny_stub runtime.tinyStub
// The caller must acquirem prior to calling tinyStub, which will releasem
// before returning.
function tiny_stub(mutable mp: &M_inner, size: uintptr, typ: &Type, needzero: boolean) -> unsafe::Pointer {
    const ELEMSIZE = ELEMSIZE_
    if DOUBLE_CHECK_MALLOC {
        double_check_tiny(size, typ, mp)
    }
    mp.mallocing = 1
    let mutable c = get_m_cache(mp)
    let mutable off = c.tinyoffset
    if size & 7 == 0 {
        off = align_up_inner(off, 8)
    } else if goarch::PTR_SIZE == 4 and size == 12 {
        off = align_up_inner(off, 8)
    } else if size & 3 == 0 {
        off = align_up_inner(off, 4)
    } else if size & 1 == 0 {
        off = align_up_inner(off, 2)
    }
    if off + size <= MAX_TINY_SIZE and c.tiny != 0 {
        let x = (c.tiny + off) as unsafe::Pointer
        c.tinyoffset = off + size
        c.tiny_allocs += 1
        mp.mallocing = 0
        releasem_inner(mp)
        const ELEMSIZE = 0
        post_mallocgc(x, typ, size, ELEMSIZE)
        return x
    }
    let mutable check_gc_trigger = false
    let mutable span = c.alloc[TINY_SPAN_CLASS]
    let mutable v = next_free_fast_tiny(span)
    if v == 0 {
        (v, span, check_gc_trigger) = c.next_free(TINY_SPAN_CLASS)
    }
    let x = v as unsafe::Pointer
    (x as &[uint64; 2])[0] = 0
    (x as &[uint64; 2])[1] = 0
    if not RACEENABLED_inner and (size < c.tinyoffset or c.tiny == 0) {
        c.tiny = x as uintptr
        c.tinyoffset = size
    }
    publication_barrier()
    if IS_SLOW_PATH_ and write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= ELEMSIZE as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, ELEMSIZE)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    if check_gc_trigger {
        {
            let t = GcTrigger { kind: GC_TRIGGER_HEAP }
            if t.test() {
                gc_start(t)
            }
        }
    }
    post_mallocgc(x, typ, size, ELEMSIZE)
    return x
}

//x:linkname next_free_fast_tiny runtime.nextFreeFastTiny
// TODO(matloob): Should we let the go compiler inline this instead of using mkmalloc?
// We won't be able to use elemsize_ but that's probably ok.
function next_free_fast_tiny(mutable span: &Mspan) -> Gclinkptr {
    const NBYTES = 8192
    const NELEMS = ((NBYTES - unsafe::sizeof(SpanInlineMarkBits {})) / ELEMSIZE_) as uint16
    let mutable next_free_fast_result: Gclinkptr = 0
    if span.alloc_cache != 0 {
        let the_bit = sys::trailing_zeros64(span.alloc_cache)
        let result = span.freeindex + (the_bit as uint16)
        if result < NELEMS {
            let freeidx = result + 1
            if not (freeidx % 64 == 0 and freeidx != NELEMS) {
                span.alloc_cache >>= (the_bit + 1) as uint
                span.freeindex = freeidx
                span.alloc_count += 1
                next_free_fast_result = ((result as uintptr) * ELEMSIZE_ + span.base()) as Gclinkptr
            }
        }
    }
    return next_free_fast_result
}

//x:linkname next_free_fast_stub runtime.nextFreeFastStub
function next_free_fast_stub(mutable span: &Mspan, elemsize: uintptr) -> Gclinkptr {
    let mutable next_free_fast_result: Gclinkptr = 0
    if span.alloc_cache != 0 {
        let the_bit = sys::trailing_zeros64(span.alloc_cache)
        let result = span.freeindex + (the_bit as uint16)
        if result < span.nelems {
            let freeidx = result + 1
            if not (freeidx % 64 == 0 and freeidx != span.nelems) {
                span.alloc_cache >>= (the_bit + 1) as uint
                span.freeindex = freeidx
                span.alloc_count += 1
                next_free_fast_result = ((result as uintptr) * elemsize + span.base()) as Gclinkptr
            }
        }
    }
    return next_free_fast_result
}

//x:linkname heap_set_type_no_header_stub runtime.heapSetTypeNoHeaderStub
function heap_set_type_no_header_stub(x: uintptr, data_size: uintptr, typ: &Type, span: &Mspan) -> uintptr {
    if DOUBLE_CHECK_HEAP_SET_TYPE and (not heap_bits_in_span(data_size) or not heap_bits_in_span(ELEMSIZE_)) {
        throw("tried to write heap bits, but no heap bits in span")
    }
    let scan_size = write_heap_bits_small_stub(span, x, data_size, typ)
    if DOUBLE_CHECK_HEAP_SET_TYPE {
        double_check_heap_type(x, data_size, typ, nil, span)
    }
    return scan_size
}

//x:linkname write_heap_bits_small_stub runtime.writeHeapBitsSmallStub
// write_heap_bits_small_stub writes the heap bits for small objects whose ptr/scalar data is
// stored as a bitmap at the end of the span.
// Assumes dataSize is <= ptrBits*goarch.PtrSize. x must be a pointer into the span.
// heapBitsInSpan(dataSize) must be true. dataSize must be >= typ.Size_.
//x:nosplit
function write_heap_bits_small_stub(mutable span: &Mspan, x: uintptr, data_size: uintptr, typ: &Type) -> uintptr {
    let src0 = read_uintptr(get_gc_mask(typ))
    const ELEMSIZE = ELEMSIZE_
    let mutable scan_size: uintptr = 0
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
    }
    let (dst_base, _) = span_heap_bits_range(span.base(), PAGE_SIZE_inner_2, ELEMSIZE)
    let dst = dst_base as unsafe::Pointer
    let o = (x - span.base()) / goarch::PTR_SIZE
    let i = o / PTR_BITS
    let j = o % PTR_BITS
    let bits: uintptr = ELEMSIZE / goarch::PTR_SIZE
    let bits_is_power_of_two = bits & (bits - 1) == 0
    if bits > PTR_BITS or (not bits_is_power_of_two and j + bits > PTR_BITS) {
        let bits0 = PTR_BITS - j
        let bits1 = bits - bits0
        let mutable dst0 = add(dst, (i + 0) * goarch::PTR_SIZE) as &uintptr
        let mutable dst1 = add(dst, (i + 1) * goarch::PTR_SIZE) as &uintptr
        *dst0 = (*dst0 & (~(0 as uintptr) >> bits0)) | (src << j)
        *dst1 = (*dst1 & ~((1 << bits1) - 1)) | (src >> bits0)
    } else {
        let mutable dst = add(dst, i * goarch::PTR_SIZE) as &uintptr
        *dst = (*dst & ~(((1 << min(bits, PTR_BITS)) - 1) << j)) | (src << j)
    }
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK {
        write_heap_bits_double_check(span, x, data_size, src, src0, i, j, bits, typ)
    }
    return scan_size
}

//x:linkname write_heap_bits_double_check runtime.writeHeapBitsDoubleCheck
function write_heap_bits_double_check(mutable span: &Mspan, x: uintptr, data_size: uintptr, src: uintptr, src0: uintptr, i: uintptr, j: uintptr, bits: uintptr, typ: &Type) {
    let src_read = span.heap_bits_small_for_addr(x)
    if src_read != src {
        print("runtime: x=", x as hex, " i=", i, " j=", j, " bits=", bits, "\n")
        print("runtime: dataSize=", data_size, " typ.Size_=", typ.size_, " typ.PtrBytes=", typ.ptr_bytes, "\n")
        print("runtime: src0=", src0 as hex, " src=", src as hex, " srcRead=", src_read as hex, "\n")
        throw("bad pointer bits written for small object")
    }
}
