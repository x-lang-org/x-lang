// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.greenteagc

// Translated from go1.27.5 src/runtime/mgcmark_nogreenteagc.go
module runtime

import internal.goarch
import internal.runtime.gc
import internal.runtime.sys
import unsafe

function (s: &Mspan).mark_bits_for_index(obj_index: uintptr) -> MarkBits {
    let (bytep, mask) = s.gcmark_bits.bitp(obj_index)
    return MarkBits { bytep, mask, obj_index }
}

function (mutable s: &Mspan).mark_bits_for_base() -> MarkBits {
    return MarkBits { &s.gcmark_bits.x, 1 as uint8, 0 }
}

//go:linkname try_defer_to_span_scan runtime.tryDeferToSpanScan
function try_defer_to_span_scan(p: uintptr, gcw: &GcWork) -> boolean {
    return false
}

function (s: &Mspan).init_inline_mark_bits() {
}

function (s: &Mspan).move_inline_marks(to: &GcBits) {
    throw("unimplemented")
}

//go:linkname gc_uses_span_inline_mark_bits runtime.gcUsesSpanInlineMarkBits
function gc_uses_span_inline_mark_bits(_: uintptr) -> boolean {
    return false
}

function (s: &Mspan).inline_mark_bits() -> &SpanInlineMarkBits {
    return nil
}

function (s: &Mspan).scanned_bits_for_index(obj_index: uintptr) -> MarkBits {
    throw("unimplemented")
    return MarkBits {}
}

struct SpanInlineMarkBits {}

function (q: &SpanInlineMarkBits).try_acquire() -> boolean {
    return false
}

struct SpanQueue {}

function (q: &SpanQueue).flush() {
}

function (q: &SpanQueue).empty() -> boolean {
    return true
}

function (q: &SpanQueue).destroy() {
}

struct SpanSPMC {
    _not_in_heap: sys::NotInHeap,
    allnode: ListNodeManual,
}

//go:linkname free_dead_span_spm_cs runtime.freeDeadSpanSPMCs
function free_dead_span_spm_cs() {
    return
}

type Objptr = uintptr

function (w: &GcWork).try_get_span_fast() -> Objptr {
    return 0
}

function (w: &GcWork).try_get_span() -> Objptr {
    return 0
}

function (w: &GcWork).try_steal_span() -> Objptr {
    return 0
}

//go:linkname scan_span runtime.scanSpan
function scan_span(p: Objptr, gcw: &GcWork) {
    throw("unimplemented")
}

struct SizeClassScanStats {
    sparse_objs_scanned: uint64,
}

//go:linkname dump_scan_stats runtime.dumpScanStats
function dump_scan_stats() {
    let mutable sparse_objs_scanned: uint64 = 0
    for (_, stats) in memstats.last_scan_stats {
        sparse_objs_scanned += stats.sparse_objs_scanned
    }
    print("scan: total ", sparse_objs_scanned, " objs\n")
    for (i, stats) in memstats.last_scan_stats {
        if stats == SizeClassScanStats {} {
            continue
        }
        if i == 0 {
            print("scan: class L ")
        } else {
            print("scan: class ", gc::size_class_to_size[i], "B ")
        }
        print(stats.sparse_objs_scanned, " objs\n")
    }
}

function (w: &GcWork).flush_scan_stats(mutable dst: &[SizeClassScanStats; gc::NUM_SIZE_CLASSES]) {
    for i in w.stats {
        dst[i].sparse_objs_scanned += w.stats[i].sparse_objs_scanned
    }
    w.stats[..].clear()
}

//go:linkname gc_mark_work_available runtime.gcMarkWorkAvailable
// gc_mark_work_available reports whether there's any non-local work available to do.
function gc_mark_work_available() -> boolean {
    if not work.full.empty() {
        return true
    }
    if work.markroot_next.load() < work.markroot_jobs.load() {
        return true
    }
    return false
}

//go:linkname scan_object runtime.scanObject
// scan_object scans the object starting at b, adding pointers to gcw.
// b must point to the beginning of a heap object or an oblet.
// scanObject consults the GC bitmap for the pointer mask and the
// spans for the size of the object.
//go:nowritebarrier
function scan_object(b: uintptr, mutable gcw: &GcWork) {
    sys::prefetch(b)
    let s = span_of_unchecked(b)
    let mutable n = s.elemsize
    if n == 0 {
        throw("scanObject n == 0")
    }
    if s.spanclass.noscan() {
        throw("scanObject of a noscan object")
    }
    let mutable tp: TypePointers = any::zero()
    if n > max_oblet_bytes {
        if b == s.base() {
            {
                let mutable oblet = b + max_oblet_bytes
                while oblet < s.base() + s.elemsize {
                    if not gcw.put_obj_fast(oblet) {
                        gcw.put_obj(oblet)
                    }
                    oblet += max_oblet_bytes
                }
            }
        }
        n = s.base() + s.elemsize - b
        n = min(n, max_oblet_bytes)
        tp = s.type_pointers_of_unchecked(s.base())
        tp = tp.fast_forward(b - tp.addr, b + n)
    } else {
        tp = s.type_pointers_of_unchecked(b)
    }
    let mutable scan_size: uintptr = 0
    loop {
        let mutable addr: uintptr = 0
        {
            (tp, addr) = tp.next_fast()
            if addr == 0 {
                {
                    (tp, addr) = tp.next(b + n)
                    if addr == 0 {
                        break
                    }
                }
            }
        }
        scan_size = addr - b + goarch::PTR_SIZE
        let obj = *(addr as unsafe::Pointer as &uintptr)
        if obj != 0 and obj - b >= n {
            if not try_defer_to_span_scan(obj, gcw) {
                {
                    let (obj, span, obj_index) = find_object(obj, b, addr - b)
                    if obj != 0 {
                        greyobject(obj, b, addr - b, span, gcw, obj_index)
                    }
                }
            }
        }
    }
    gcw.bytes_marked += n as uint64
    gcw.heap_scan_work += scan_size as int64
    if debug.gctrace > 1 {
        gcw.stats[s.spanclass.sizeclass()].sparse_objs_scanned += 1
    }
}
