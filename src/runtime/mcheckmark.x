// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// GC checkmarks
//
// In a concurrent garbage collector, one worries about failing to mark
// a live object due to mutations without write barriers or bugs in the
// collector implementation. As a sanity check, the GC has a 'checkmark'
// mode that retraverses the object graph with the world stopped, to make
// sure that everything that should be marked is marked.

// Translated from go1.27.5 src/runtime/mcheckmark.go
module runtime

import internal.goarch
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// A checkmarksMap stores the GC marks in "checkmarks" mode. It is a
// per-arena bitmap with a bit for every word in the arena. The mark
// is stored on the bit corresponding to the first word of the marked
// allocation.
struct CheckmarksMap {
    _not_in_heap: sys::NotInHeap,
    b: [uint8; HEAP_ARENA_BYTES / goarch::PTR_SIZE / 8],
}

//go:linkname use_checkmark runtime.useCheckmark
// If useCheckmark is true, marking of an object uses the checkmark
// bits instead of the standard mark bits.
let mutable use_checkmark = false

//go:linkname start_checkmarks runtime.startCheckmarks
// start_checkmarks prepares for the checkmarks phase.
// The world must be stopped.
function start_checkmarks() {
    assert_world_stopped()
    let clear_checkmarks = function(ai: ArenaIdx) {
        let mutable arena = mheap_.arenas[ai.l1()][ai.l2()]
        let mutable bitmap = arena.checkmarks
        if bitmap == nil {
            bitmap = persistentalloc(unsafe::sizeof(*bitmap), 0, &memstats.gc_misc_sys) as &CheckmarksMap
            if bitmap == nil {
                throw("out of memory allocating checkmarks bitmap")
            }
            arena.checkmarks = bitmap
        } else {
            bitmap.b[..].clear()
        }
    }
    for ai in mheap_.heap_arenas {
        clear_checkmarks(ai)
    }
    for ai in mheap_.user_arena_arenas {
        clear_checkmarks(ai)
    }
    use_checkmark = true
}

//go:linkname end_checkmarks runtime.endCheckmarks
// end_checkmarks ends the checkmarks phase.
function end_checkmarks() {
    if not gc_is_mark_done() {
        throw("GC work not flushed")
    }
    use_checkmark = false
}

//go:linkname set_checkmark runtime.setCheckmark
// set_checkmark throws if marking object is a checkmarks violation,
// and otherwise sets obj's checkmark. It returns true if obj was
// already checkmarked.
function set_checkmark(obj: uintptr, base: uintptr, off: uintptr, mbits: MarkBits) -> boolean {
    if not mbits.is_marked() {
        printlock()
        print("runtime: checkmarks found unexpected unmarked object obj=", obj as Hex, "\n")
        print("runtime: found obj at *(", base as Hex, "+", off as Hex, ")\n")
        gc_dump_object("base", base, off)
        gc_dump_object("obj", obj, ~(0 as uintptr))
        getg().m.traceback = 2
        throw("checkmark found unmarked object")
    }
    let (bytep, mask) = get_checkmark(obj)
    if bytep == nil {
        return false
    }
    if atomic::load8(bytep) & mask != 0 {
        return true
    }
    atomic::or8(bytep, mask)
    return false
}

//go:linkname get_checkmark runtime.getCheckmark
function get_checkmark(obj: uintptr) -> (&byte, uint8) {
    let mutable bytep: &byte = nil
    let mutable mask: uint8 = 0
    let ai = arena_index(obj)
    let mutable arena = mheap_.arenas[ai.l1()][ai.l2()]
    if arena == nil {
        return (nil, 0)
    }
    let word_idx = (obj - align_down(obj, HEAP_ARENA_BYTES)) / goarch::PTR_SIZE
    let arena_word = word_idx / 8
    mask = (1 << (word_idx % 8)) as byte
    bytep = &arena.checkmarks.b[arena_word]
    return (bytep, mask)
}

//go:linkname run_checkmark runtime.runCheckmark
// run_checkmark runs a full non-parallel, stop-the-world mark using
// checkmark bits, to check that we didn't forget to mark anything
// during the concurrent mark process.
// The world must be stopped to call runCheckmark.
function run_checkmark(prepare_root_set: (&GcWork) -> unit) {
    assert_world_stopped()
    sched.gcwaiting.store(false)
    start_checkmarks()
    gc_reset_mark_state()
    let mutable gcw = &getg().m.p.ptr().gcw
    prepare_root_set(gcw)
    gc_drain(gcw, 0)
    wb_buf_flush1(getg().m.p.ptr())
    gcw.dispose()
    end_checkmarks()
    sched.gcwaiting.store(true)
}

//go:linkname check_finalizers_and_cleanups runtime.checkFinalizersAndCleanups
// check_finalizers_and_cleanups uses checkmarks to check for potential issues
// with the program's use of cleanups and finalizers.
function check_finalizers_and_cleanups() {
    assert_world_stopped()
    const REPORT_CYCLE = 1
    const REPORT_TINY = 2
    // Find the arena and page index into that arena for this shard.
    struct Report {
        issues: integer,
        ptr: uintptr,
        sp: &Special,
    }
    let mutable reports: [Report; 50] = ([Report; 50])::zero()
    let mutable nreports: integer = 0
    let mutable more: boolean = false
    let mutable last_tiny_block: uintptr = 0
    for_each_special(function(p: uintptr, mutable s: &Mspan, sp: &Special) -> boolean {
        if sp.kind == KIND_SPECIAL_TINY_BLOCK {
            last_tiny_block = s.base() + sp.offset
            return true
        }
        if sp.kind != KIND_SPECIAL_FINALIZER and sp.kind != KIND_SPECIAL_CLEANUP {
            return true
        }
        if debug.checkfinalizers > 1 {
            print("Scan trace for cleanup/finalizer on ", p as Hex, ":\n")
        }
        run_checkmark(function(gcw: &GcWork) {
            when sp.kind is {
                KIND_SPECIAL_FINALIZER => {
                    gc_scan_finalizer(sp as unsafe::Pointer as &Specialfinalizer, s, gcw)
                }
                KIND_SPECIAL_CLEANUP => {
                    gc_scan_cleanup(sp as unsafe::Pointer as &SpecialCleanup, gcw)
                }
            }
        })
        if debug.checkfinalizers > 1 {
            println()
        }
        let (bytep, mask) = get_checkmark(p)
        if bytep == nil {
            return true
        }
        let mutable issues: integer = 0
        if atomic::load8(bytep) & mask != 0 {
            issues |= REPORT_CYCLE
        }
        if p >= last_tiny_block and p < last_tiny_block + MAX_TINY_SIZE {
            issues |= REPORT_TINY
        }
        if issues != 0 {
            if nreports >= reports.length() {
                more = true
                return false
            }
            reports[nreports] = Report { issues: issues, ptr: p, sp: sp }
            nreports += 1
        }
        return true
    })
    if nreports > 0 {
        let mutable last_ptr = 0 as uintptr
        println("WARNING: LIKELY CLEANUP/FINALIZER ISSUES")
        println()
        for r in reports[..<nreports] {
            let mutable ctx: &SpecialCheckFinalizer = nil
            let mutable kind: string = ""
            if r.sp.kind == KIND_SPECIAL_FINALIZER {
                kind = "finalizer"
                ctx = get_cleanup_context(r.ptr, 0)
            } else {
                kind = "cleanup"
                ctx = get_cleanup_context(r.ptr, (r.sp as unsafe::Pointer as &SpecialCleanup).id)
            }
            if last_ptr != r.ptr {
                if last_ptr != 0 {
                    println()
                }
                print("Value of type ", to_r_type(ctx.ptr_type).string(), " at ", r.ptr as Hex, "\n")
                if r.issues & REPORT_CYCLE != 0 {
                    if r.sp.kind == KIND_SPECIAL_FINALIZER {
                        println("  is reachable from finalizer")
                    } else {
                        println("  is reachable from cleanup or cleanup argument")
                    }
                }
                if r.issues & REPORT_TINY != 0 {
                    println("  is in a tiny block with other (possibly long-lived) values")
                }
                if r.issues & REPORT_TINY != 0 and r.issues & REPORT_CYCLE != 0 {
                    if r.sp.kind == KIND_SPECIAL_FINALIZER {
                        println("  may be in the same tiny block as finalizer")
                    } else {
                        println("  may be in the same tiny block as cleanup or cleanup argument")
                    }
                }
            }
            println()
            println("Has", kind, "at", r.sp as unsafe::Pointer as uintptr as Hex)
            let func_info = findfunc(ctx.func_pc)
            if func_info.valid() {
                let (file, line) = funcline(func_info, ctx.func_pc)
                print("  ", funcname(func_info), "()\n")
                print("      ", file, ":", line, " +", (ctx.func_pc - func_info.entry()) as Hex, "\n")
            } else {
                print("  <bad pc ", ctx.func_pc as Hex, ">\n")
            }
            println("created at: ")
            let create_info = findfunc(ctx.create_pc)
            if create_info.valid() {
                let (file, line) = funcline(create_info, ctx.create_pc)
                print("  ", funcname(create_info), "()\n")
                print("      ", file, ":", line, " +", (ctx.create_pc - create_info.entry()) as Hex, "\n")
            } else {
                print("  <bad pc ", ctx.create_pc as Hex, ">\n")
            }
            last_ptr = r.ptr
        }
        println()
        if more {
            println("... too many potential issues ...")
        }
        throw("detected possible issues with cleanups and/or finalizers")
    }
}

//go:linkname for_each_special runtime.forEachSpecial
// for_each_special is an iterator over all specials.
// Used by debug.checkfinalizers.
// The world must be stopped.
function for_each_special(yield: (uintptr, &Mspan, &Special) -> boolean) {
    assert_world_stopped()
    for ai in mheap_.mark_arenas {
        let mutable ha = mheap_.arenas[ai.l1()][ai.l2()]
        for i in 0..<ha.page_specials[..].length() {
            let specials = atomic::load8(&ha.page_specials[i])
            if specials == 0 {
                continue
            }
            {
                let mutable j = 0 as uint
                while j < 8 {
                    if specials & (1 << j) == 0 {
                        j += 1
                        continue
                    }
                    let mutable s = ha.spans[(i as uint) * 8 + j]
                    {
                        let mutable sp = s.specials
                        while sp != nil {
                            if not yield(s.base() + sp.offset, s, sp) {
                                return
                            }
                            sp = sp.next
                        }
                    }
                    j += 1
                }
            }
        }
    }
}
