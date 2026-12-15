// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/stack.x
module runtime

import internal.abi
import internal.cpu
import internal.goarch
import internal.goexperiment
import internal.goos
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import math.bits
import unsafe

// STACK_SYSTEM is a number of additional bytes to add
// to each stack below the usual guard area for OS-specific
// purposes like signal handling. Used on Windows, Plan 9,
// and iOS because they do not use a separate stack.
const STACK_SYSTEM = goos::IS_WINDOWS * 4096 + goos::IS_PLAN9 * 512 + goos::IS_IOS * goarch::IS_ARM64 * 1024

// The minimum size of stack used by Go code
const STACK_MIN = 2048

// The minimum stack size to allocate.
// The hackery here rounds fixedStack0 up to a power of 2.
const FIXED_STACK0 = STACK_MIN + STACK_SYSTEM

const FIXED_STACK1 = FIXED_STACK0 - 1

const FIXED_STACK2 = FIXED_STACK1 | (FIXED_STACK1 >> 1)

const FIXED_STACK3 = FIXED_STACK2 | (FIXED_STACK2 >> 2)

const FIXED_STACK4 = FIXED_STACK3 | (FIXED_STACK3 >> 4)

const FIXED_STACK5 = FIXED_STACK4 | (FIXED_STACK4 >> 8)

const FIXED_STACK6 = FIXED_STACK5 | (FIXED_STACK5 >> 16)

const FIXED_STACK = FIXED_STACK6 + 1

// STACK_NOSPLIT is the maximum number of bytes that a chain of NOSPLIT
// functions can use.
// This arithmetic must match that in cmd/internal/objabi/stack.go:StackNosplit.
const STACK_NOSPLIT = abi::STACK_NOSPLIT_BASE * sys::STACK_GUARD_MULTIPLIER

// The stack guard is a pointer this many bytes above the
// bottom of the stack.
// The guard leaves enough room for a stackNosplit chain of NOSPLIT calls
// plus one stackSmall frame plus stackSystem bytes for the OS.
// This arithmetic must match that in cmd/internal/objabi/stack.go:StackLimit.
const STACK_GUARD = STACK_NOSPLIT + STACK_SYSTEM + abi::STACK_SMALL

// STACK_DEBUG == 0: no logging
// == 1: logging of per-stack operations
// == 2: logging of per-frame operations
// == 3: logging of per-word updates
// == 4: logging of per-word reads
const STACK_DEBUG = 0

const STACK_FROM_SYSTEM = 0

const STACK_FAULT_ON_FREE = 0

const STACK_NO_CACHE = 0

// check the BP links during traceback.
const DEBUG_CHECK_BP = false

//x:linkname stack_poison_copy_inner runtime.stackPoisonCopy
let stack_poison_copy_inner = 0

const UINTPTR_MASK = (1 << (8 * goarch::PTR_SIZE)) - 1

// Goroutine preemption request.
// 0xfffffade in hex.
const STACK_PREEMPT = UINTPTR_MASK & -1314

// Thread is forking. Causes a split stack check failure.
// 0xfffffb2e in hex.
const STACK_FORK = UINTPTR_MASK & -1234

// Force a stack movement. Used for debugging.
// 0xfffffeed in hex.
const STACK_FORCE_MOVE = UINTPTR_MASK & -275

// STACK_POISON_MIN is the lowest allowed stack poison value.
const STACK_POISON_MIN = UINTPTR_MASK & -4096

// Global pool of spans that have free stacks.
// Stacks are assigned an order according to size.
// order = log_2(size/FixedStack)
// There is a free list for each order.
let mutable stackpool: [struct { item: StackpoolItem, _: [byte; (cpu::CACHE_LINE_PAD_SIZE - unsafe::sizeof(StackpoolItem {}) % cpu::CACHE_LINE_PAD_SIZE) % cpu::CACHE_LINE_PAD_SIZE] }; NUM_STACK_ORDERS]

struct StackpoolItem {
    _: sys::NotInHeap,
    mu: Mutex_inner,
    span: MSpanList,
}

//x:linkname stack_large runtime.stackLarge
// Global pool of large stack spans.
let mutable stack_large: struct { lock: Mutex_inner, free: [MSpanList; HEAP_ADDR_BITS - gc_pkg::PAGE_SHIFT] }

function stackinit() {
    if STACK_CACHE_SIZE & PAGE_MASK != 0 {
        throw("cache size must be a multiple of page size")
    }
    for i in 0..<stackpool.length() {
        stackpool[i].item.span.init()
        lock_init(&stackpool[i].item.mu, LOCK_RANK_STACKPOOL)
    }
    for i in 0..<stack_large.free.length() {
        stack_large.free[i].init()
        lock_init(&stack_large.lock, LOCK_RANK_STACK_LARGE)
    }
}

// stacklog2 returns ⌊log_2(n)⌋.
function stacklog2(n: uintptr) -> integer {
    if n == 0 {
        return 0
    }
    return bits::len64(n as uint64)
}

// Allocates a stack from the free pool. Must be called with
// stackpool[order].item.mu held.
function stackpoolalloc(order: uint8) -> Gclinkptr {
    let mutable list = &stackpool[order].item.span
    let mutable s = list.first
    lock_with_rank_may_acquire(&mheap_.lock, LOCK_RANK_MHEAP)
    if s == nil {
        s = mheap_.alloc_manual(STACK_CACHE_SIZE >> gc_pkg::PAGE_SHIFT, SPAN_ALLOC_STACK)
        if s == nil {
            throw("out of memory")
        }
        if s.alloc_count != 0 {
            throw("bad allocCount")
        }
        if s.manual_free_list.ptr() != nil {
            throw("bad manualFreeList")
        }
        os_stack_alloc(s)
        s.elemsize = FIXED_STACK << order
        {
            let mutable i = 0 as uintptr
            while i < STACK_CACHE_SIZE {
                let x = (s.base() + i) as Gclinkptr
                if VALGRINDENABLED {
                    valgrind_malloc(x.ptr() as unsafe::Pointer, unsafe::sizeof(x.ptr()))
                }
                x.ptr().next = s.manual_free_list
                s.manual_free_list = x
                i += s.elemsize
            }
        }
        list.insert(s)
    }
    let x = s.manual_free_list
    if x.ptr() == nil {
        throw("span has no free stacks")
    }
    s.manual_free_list = x.ptr().next
    s.alloc_count += 1
    if s.manual_free_list.ptr() == nil {
        list.remove(s)
    }
    return x
}

// Adds stack x to the free pool. Must be called with stackpool[order].item.mu held.
function stackpoolfree(x: Gclinkptr, order: uint8) {
    let mutable s = span_of_unchecked(x as uintptr)
    if s.state.get() != M_SPAN_MANUAL {
        throw("freeing stack not in a stack span")
    }
    if s.manual_free_list.ptr() == nil {
        stackpool[order].item.span.insert(s)
    }
    x.ptr().next = s.manual_free_list
    s.manual_free_list = x
    s.alloc_count -= 1
    if gcphase == G_COFF and s.alloc_count == 0 {
        stackpool[order].item.span.remove(s)
        s.manual_free_list = 0
        os_stack_free(s)
        mheap_.free_manual(s, SPAN_ALLOC_STACK)
    }
}

// stackcacherefill/stackcacherelease implement a global pool of stack segments.
// The pool is required to prevent unlimited growth of per-thread caches.
//x:systemstack
function stackcacherefill(mutable c: &Mcache, order: uint8) {
    if STACK_DEBUG >= 1 {
        print("stackcacherefill order=", order, "\n")
    }
    let mutable list: Gclinkptr = 0
    let mutable size: uintptr = 0
    lock_inner(&stackpool[order].item.mu)
    while size < STACK_CACHE_SIZE / 2 {
        let x = stackpoolalloc(order)
        x.ptr().next = list
        list = x
        size += FIXED_STACK << order
    }
    unlock_inner(&stackpool[order].item.mu)
    c.stackcache[order].list = list
    c.stackcache[order].size = size
}

//x:systemstack
function stackcacherelease(mutable c: &Mcache, order: uint8) {
    if STACK_DEBUG >= 1 {
        print("stackcacherelease order=", order, "\n")
    }
    let mutable x = c.stackcache[order].list
    let mutable size = c.stackcache[order].size
    lock_inner(&stackpool[order].item.mu)
    while size > STACK_CACHE_SIZE / 2 {
        let y = x.ptr().next
        stackpoolfree(x, order)
        x = y
        size -= FIXED_STACK << order
    }
    unlock_inner(&stackpool[order].item.mu)
    c.stackcache[order].list = x
    c.stackcache[order].size = size
}

//x:systemstack
function stackcache_clear(mutable c: &Mcache) {
    if STACK_DEBUG >= 1 {
        print("stackcache clear\n")
    }
    {
        let mutable order = 0 as uint8
        while order < NUM_STACK_ORDERS {
            lock_inner(&stackpool[order].item.mu)
            let mutable x = c.stackcache[order].list
            while x.ptr() != nil {
                let y = x.ptr().next
                stackpoolfree(x, order)
                x = y
            }
            c.stackcache[order].list = 0
            c.stackcache[order].size = 0
            unlock_inner(&stackpool[order].item.mu)
            order += 1
        }
    }
}

// stackalloc allocates an n byte stack.
// stackalloc must run on the system stack because it uses per-P
// resources and must not split the stack.
//x:systemstack
function stackalloc(mutable n: uint32) -> Stack {
    let thisg = getg_inner()
    if thisg != thisg.m.g0 {
        throw("stackalloc not on scheduler stack")
    }
    if n & (n - 1) != 0 {
        throw("stack size not a power of 2")
    }
    if STACK_DEBUG >= 1 {
        print("stackalloc ", n, "\n")
    }
    if debug.efence != 0 or STACK_FROM_SYSTEM != 0 {
        n = align_up_inner(n as uintptr, phys_page_size_inner) as uint32
        let v = sys_alloc(n as uintptr, &memstats.stacks_sys, "goroutine stack (system)")
        if v == nil {
            throw("out of memory (stackalloc)")
        }
        return Stack { lo: v as uintptr, hi: (v as uintptr) + (n as uintptr) }
    }
    let mutable v: unsafe::Pointer = nil
    if n < FIXED_STACK << NUM_STACK_ORDERS and n < STACK_CACHE_SIZE {
        let mutable order = 0 as uint8
        let mutable n2 = n
        while n2 > FIXED_STACK {
            order += 1
            n2 >>= 1
        }
        let mutable x: Gclinkptr = 0
        if STACK_NO_CACHE != 0 or thisg.m.p == 0 or thisg.m.preemptoff != "" {
            lock_inner(&stackpool[order].item.mu)
            x = stackpoolalloc(order)
            unlock_inner(&stackpool[order].item.mu)
        } else {
            let mutable c = thisg.m.p.ptr().mcache
            x = c.stackcache[order].list
            if x.ptr() == nil {
                stackcacherefill(c, order)
                x = c.stackcache[order].list
            }
            c.stackcache[order].list = x.ptr().next
            c.stackcache[order].size -= n as uintptr
        }
        if VALGRINDENABLED {
            valgrind_free(x.ptr() as unsafe::Pointer)
        }
        v = x as unsafe::Pointer
    } else {
        let mutable s: &Mspan = nil
        let npage = (n as uintptr) >> gc_pkg::PAGE_SHIFT
        let log2npage = stacklog2(npage)
        lock_inner(&stack_large.lock)
        if not stack_large.free[log2npage].is_empty() {
            s = stack_large.free[log2npage].first
            stack_large.free[log2npage].remove(s)
        }
        unlock_inner(&stack_large.lock)
        lock_with_rank_may_acquire(&mheap_.lock, LOCK_RANK_MHEAP)
        if s == nil {
            s = mheap_.alloc_manual(npage, SPAN_ALLOC_STACK)
            if s == nil {
                throw("out of memory")
            }
            os_stack_alloc(s)
            s.elemsize = n as uintptr
        }
        v = s.base() as unsafe::Pointer
    }
    if trace_alloc_free_enabled() {
        let trace = trace_acquire()
        if trace.ok() {
            trace.goroutine_stack_alloc(v as uintptr, n as uintptr)
            trace_release(trace)
        }
    }
    if RACEENABLED_inner {
        racemalloc(v, n as uintptr)
    }
    if MSANENABLED {
        msanmalloc(v, n as uintptr)
    }
    if ASANENABLED {
        asanunpoison(v, n as uintptr)
    }
    if VALGRINDENABLED {
        valgrind_malloc(v, n as uintptr)
    }
    if STACK_DEBUG >= 1 {
        print("  allocated ", v, "\n")
    }
    return Stack { lo: v as uintptr, hi: (v as uintptr) + (n as uintptr) }
}

// stackfree frees an n byte stack allocation at stk.
// stackfree must run on the system stack because it uses per-P
// resources and must not split the stack.
//x:systemstack
function stackfree(stk: Stack) {
    let gp = getg_inner()
    let v = stk.lo as unsafe::Pointer
    let n = stk.hi - stk.lo
    if n & (n - 1) != 0 {
        throw("stack not a power of 2")
    }
    if stk.lo + n < stk.hi {
        throw("bad stack size")
    }
    if STACK_DEBUG >= 1 {
        println("stackfree", v, n)
        memclr_no_heap_pointers_inner(v, n)
    }
    if debug.efence != 0 or STACK_FROM_SYSTEM != 0 {
        if debug.efence != 0 or STACK_FAULT_ON_FREE != 0 {
            sys_fault(v, n)
        } else {
            sys_free(v, n, &memstats.stacks_sys)
        }
        return
    }
    if trace_alloc_free_enabled() {
        let trace = trace_acquire()
        if trace.ok() {
            trace.goroutine_stack_free(v as uintptr)
            trace_release(trace)
        }
    }
    if MSANENABLED {
        msanfree(v, n)
    }
    if ASANENABLED {
        asanpoison(v, n)
    }
    if VALGRINDENABLED {
        valgrind_free(v)
    }
    if n < FIXED_STACK << NUM_STACK_ORDERS and n < STACK_CACHE_SIZE {
        let mutable order = 0 as uint8
        let mutable n2 = n
        while n2 > FIXED_STACK {
            order += 1
            n2 >>= 1
        }
        let x = v as Gclinkptr
        if STACK_NO_CACHE != 0 or gp.m.p == 0 or gp.m.preemptoff != "" {
            lock_inner(&stackpool[order].item.mu)
            if VALGRINDENABLED {
                valgrind_malloc(x.ptr() as unsafe::Pointer, unsafe::sizeof(x.ptr()))
            }
            stackpoolfree(x, order)
            unlock_inner(&stackpool[order].item.mu)
        } else {
            let mutable c = gp.m.p.ptr().mcache
            if c.stackcache[order].size >= STACK_CACHE_SIZE {
                stackcacherelease(c, order)
            }
            if VALGRINDENABLED {
                valgrind_malloc(x.ptr() as unsafe::Pointer, unsafe::sizeof(x.ptr()))
            }
            x.ptr().next = c.stackcache[order].list
            c.stackcache[order].list = x
            c.stackcache[order].size += n
        }
    } else {
        let mutable s = span_of_unchecked(v as uintptr)
        if s.state.get() != M_SPAN_MANUAL {
            println(s.base() as hex, v)
            throw("bad span state")
        }
        if gcphase == G_COFF {
            os_stack_free(s)
            mheap_.free_manual(s, SPAN_ALLOC_STACK)
        } else {
            let log2npage = stacklog2(s.npages)
            lock_inner(&stack_large.lock)
            stack_large.free[log2npage].insert(s)
            unlock_inner(&stack_large.lock)
        }
    }
}

let mutable maxstacksize: uintptr = 1 << 20

let mutable maxstackceiling = maxstacksize

let ptrnames = ["scalar", "ptr"]

struct Adjustinfo {
    old: Stack,
    delta: uintptr,
    sghi: uintptr,
}

// adjustpointer checks whether *vpp is in the old stack described by adjinfo.
// If so, it rewrites *vpp to point into the new stack.
function adjustpointer(adjinfo: &Adjustinfo, vpp: unsafe::Pointer) {
    let mutable pp = vpp as &uintptr
    let mutable p = *pp
    if STACK_DEBUG >= 4 {
        print("        ", pp, ":", p as hex, "\n")
    }
    if VALGRINDENABLED {
        valgrind_make_mem_defined((&p) as unsafe::Pointer, unsafe::sizeof(&p))
    }
    if adjinfo.old.lo <= p and p < adjinfo.old.hi {
        *pp = p + adjinfo.delta
        if STACK_DEBUG >= 3 {
            print("        adjust ptr ", pp, ":", p as hex, " -> ", (*pp) as hex, "\n")
        }
    }
}

// Information from the compiler about the layout of stack frames.
// Note: this type must agree with reflect.bitVector.
struct Bitvector {
    n: int32,
    bytedata: &uint8,
}

// Bitvector.ptrbit returns the i'th bit in bv.
// ptrbit is less efficient than iterating directly over bitvector bits,
// and should only be used in non-performance-critical code.
// See adjustpointers for an example of a high-efficiency walk of a bitvector.
function (bv: &Bitvector).ptrbit(i: uintptr) -> uint8 {
    let b = *addb(bv.bytedata, i / 8)
    return (b >> (i % 8)) & 1
}

// bv describes the memory starting at address scanp.
// Adjust any pointers contained therein.
function adjustpointers(scanp: unsafe::Pointer, mutable bv: &Bitvector, adjinfo: &Adjustinfo, f: FuncInfo) {
    let minp = adjinfo.old.lo
    let maxp = adjinfo.old.hi
    let delta = adjinfo.delta
    let num = bv.n as uintptr
    let use_cas = scanp as uintptr < adjinfo.sghi
    {
        let mutable i = 0 as uintptr
        while i < num {
            if STACK_DEBUG >= 4 {
                {
                    let mutable j = 0 as uintptr
                    while j < 8 {
                        print("        ", add(scanp, (i + j) * goarch::PTR_SIZE), ":", ptrnames[bv.ptrbit(i + j)], ":", (*(add(scanp, (i + j) * goarch::PTR_SIZE) as &uintptr)) as hex, " # ", i, " ", *addb(bv.bytedata, i / 8), "\n")
                        j += 1
                    }
                }
            }
            let mutable b = *addb(bv.bytedata, i / 8)
            while b != 0 {
                let j = sys::trailing_zeros8(b) as uintptr
                b &= b - 1
                let mutable pp = add(scanp, (i + j) * goarch::PTR_SIZE) as &uintptr
                label 'retry:
                let p = *pp
                if f.valid() and 0 < p and p < MIN_LEGAL_POINTER and debug.invalidptr != 0 {
                    getg_inner().m.traceback = 2
                    print("runtime: bad pointer in frame ", funcname(f), " at ", pp, ": ", p as hex, "\n")
                    throw("invalid pointer found on stack")
                }
                if minp <= p and p < maxp {
                    if STACK_DEBUG >= 3 {
                        print("adjust ptr ", p as hex, " ", funcname(f), "\n")
                    }
                    if use_cas {
                        let ppu = pp as unsafe::Pointer as &unsafe::Pointer
                        if not atomic::casp1(ppu, p as unsafe::Pointer, (p + delta) as unsafe::Pointer) {
                            jump 'retry
                        }
                    } else {
                        *pp = p + delta
                    }
                }
            }
            i += 8
        }
    }
}

// Note: the argument/return area is adjusted by the callee.
function adjustframe(mutable frame: &Stkframe, adjinfo: &Adjustinfo) {
    if (goarch::ARCH_FAMILY == goarch::AMD64 or goarch::ARCH_FAMILY == goarch::ARM64) and frame.argp - frame.varp == 2 * goarch::PTR_SIZE {
        if STACK_DEBUG >= 3 {
            print("      saved bp\n")
        }
        if DEBUG_CHECK_BP {
            let bp = *(frame.varp as unsafe::Pointer as &uintptr)
            if bp != 0 and (bp < adjinfo.old.lo or bp >= adjinfo.old.hi) {
                println("runtime: found invalid frame pointer")
                print("bp=", bp as hex, " min=", adjinfo.old.lo as hex, " max=", adjinfo.old.hi as hex, "\n")
                throw("bad frame pointer")
            }
        }
        adjustpointer(adjinfo, frame.varp as unsafe::Pointer)
    }
    if goarch::ARCH_FAMILY == goarch::ARM64 and is_injected_call(frame.fn.func_field.func_id) {
        adjustpointer(adjinfo, (frame.fp + goarch::PTR_SIZE) as unsafe::Pointer)
    }
    if frame.continpc == 0 {
        return
    }
    let f = frame.fn
    if STACK_DEBUG >= 2 {
        print("    adjusting ", funcname(f), " frame=[", frame.sp as hex, ",", frame.fp as hex, "] pc=", frame.pc as hex, " continpc=", frame.continpc as hex, "\n")
    }
    let (mutable locals, mutable args, mutable objs) = frame.get_stack_map(true)
    if locals.n > 0 {
        let size = (locals.n as uintptr) * goarch::PTR_SIZE
        adjustpointers((frame.varp - size) as unsafe::Pointer, &locals, adjinfo, f)
    }
    if args.n > 0 {
        if STACK_DEBUG >= 3 {
            print("      args\n")
        }
        adjustpointers(frame.argp as unsafe::Pointer, &args, adjinfo, FuncInfo {})
    }
    if frame.varp != 0 {
        for i in 0..<objs.length() {
            let mutable obj = &objs[i]
            let off = obj.off
            let mutable base = frame.varp
            if off >= 0 {
                base = frame.argp
            }
            let p = base + (off as uintptr)
            if p < frame.sp {
                continue
            }
            let (ptr_bytes, gc_data) = obj.gcdata()
            {
                let mutable i = 0 as uintptr
                while i < ptr_bytes {
                    if (*addb(gc_data, i / (8 * goarch::PTR_SIZE)) >> ((i / goarch::PTR_SIZE) & 7)) & 1 != 0 {
                        adjustpointer(adjinfo, (p + i) as unsafe::Pointer)
                    }
                    i += goarch::PTR_SIZE
                }
            }
        }
    }
}

function adjustctxt(mutable gp: &G_inner, adjinfo: &Adjustinfo) {
    adjustpointer(adjinfo, (&gp.sched.ctxt) as unsafe::Pointer)
    if not FRAMEPOINTER_ENABLED {
        return
    }
    if DEBUG_CHECK_BP {
        let bp = gp.sched.bp
        if bp != 0 and (bp < adjinfo.old.lo or bp >= adjinfo.old.hi) {
            println("runtime: found invalid top frame pointer")
            print("bp=", bp as hex, " min=", adjinfo.old.lo as hex, " max=", adjinfo.old.hi as hex, "\n")
            throw("bad top frame pointer")
        }
    }
    let oldfp = gp.sched.bp
    adjustpointer(adjinfo, (&gp.sched.bp) as unsafe::Pointer)
    if GOARCH == "arm64" {
        if oldfp == gp.sched.sp - goarch::PTR_SIZE {
            memmove_inner(gp.sched.bp as unsafe::Pointer, oldfp as unsafe::Pointer, goarch::PTR_SIZE)
            adjustpointer(adjinfo, gp.sched.bp as unsafe::Pointer)
        }
    }
}

function adjustdefers(mutable gp: &G_inner, adjinfo: &Adjustinfo) {
    adjustpointer(adjinfo, (&gp.defer) as unsafe::Pointer)
    {
        let mutable d = gp.defer
        while d != nil {
            adjustpointer(adjinfo, (&d.fn) as unsafe::Pointer)
            adjustpointer(adjinfo, (&d.sp) as unsafe::Pointer)
            adjustpointer(adjinfo, (&d.link) as unsafe::Pointer)
            d = d.link
        }
    }
}

function adjustpanics(mutable gp: &G_inner, adjinfo: &Adjustinfo) {
    adjustpointer(adjinfo, (&gp.panic) as unsafe::Pointer)
}

function adjustsudogs(gp: &G_inner, adjinfo: &Adjustinfo) {
    {
        let mutable s = gp.waiting
        while s != nil {
            adjustpointer(adjinfo, (&s.elem.vu) as unsafe::Pointer)
            adjustpointer(adjinfo, (&s.elem.vp) as unsafe::Pointer)
            s = s.waitlink
        }
    }
}

function fillstack(stk: Stack, b: byte) {
    {
        let mutable p = stk.lo
        while p < stk.hi {
            *(p as unsafe::Pointer as &byte) = b
            p += 1
        }
    }
}

function findsghi(gp: &G_inner, stk: Stack) -> uintptr {
    let mutable sghi: uintptr = 0
    {
        let mutable sg = gp.waiting
        while sg != nil {
            let p = sg.elem.uintptr() + (sg.c.get().elemsize as uintptr)
            if stk.lo <= p and p < stk.hi and p > sghi {
                sghi = p
            }
            sg = sg.waitlink
        }
    }
    return sghi
}

// syncadjustsudogs adjusts gp's sudogs and copies the part of gp's
// stack they refer to while synchronizing with concurrent channel
// operations. It returns the number of bytes of stack copied.
function syncadjustsudogs(gp: &G_inner, used: uintptr, adjinfo: &Adjustinfo) -> uintptr {
    if gp.waiting == nil {
        return 0
    }
    let mutable lastc: &Hchan = nil
    {
        let mutable sg = gp.waiting
        while sg != nil {
            if sg.c.get() != lastc {
                lock_with_rank(&sg.c.get().lock, LOCK_RANK_HCHAN_LEAF)
            }
            lastc = sg.c.get()
            sg = sg.waitlink
        }
    }
    adjustsudogs(gp, adjinfo)
    let mutable sgsize: uintptr = 0
    if adjinfo.sghi != 0 {
        let old_bot = adjinfo.old.hi - used
        let new_bot = old_bot + adjinfo.delta
        sgsize = adjinfo.sghi - old_bot
        memmove_inner(new_bot as unsafe::Pointer, old_bot as unsafe::Pointer, sgsize)
    }
    lastc = nil
    {
        let mutable sg = gp.waiting
        while sg != nil {
            if sg.c.get() != lastc {
                unlock_inner(&sg.c.get().lock)
            }
            lastc = sg.c.get()
            sg = sg.waitlink
        }
    }
    return sgsize
}

// Copies gp's stack to a new stack of a different size.
// Caller must have changed gp status to Gcopystack.
function copystack(mutable gp: &G_inner, newsize: uintptr) {
    if gp.syscallsp != 0 {
        throw("stack growth not allowed in system call")
    }
    let old = gp.stack
    if old.lo == 0 {
        throw("nil stackbase")
    }
    let used = old.hi - gp.sched.sp
    gc_controller.add_scannable_stack(getg_inner().m.p.ptr(), (newsize as int64) - ((old.hi - old.lo) as int64))
    let new = stackalloc(newsize as uint32)
    if stack_poison_copy_inner != 0 {
        fillstack(new, 0xfd)
    }
    if STACK_DEBUG >= 1 {
        print("copystack gp=", gp, " [", old.lo as hex, " ", (old.hi - used) as hex, " ", old.hi as hex, "]", " -> [", new.lo as hex, " ", (new.hi - used) as hex, " ", new.hi as hex, "]/", newsize, "\n")
    }
    let mutable adjinfo = Adjustinfo {}
    adjinfo.old = old
    adjinfo.delta = new.hi - old.hi
    let mutable ncopy = used
    if not gp.active_stack_chans {
        if newsize < old.hi - old.lo and gp.parking_on_chan.load() {
            throw("racy sudog adjustment due to parking on channel")
        }
        adjustsudogs(gp, &adjinfo)
    } else {
        adjinfo.sghi = findsghi(gp, old)
        ncopy -= syncadjustsudogs(gp, used, &adjinfo)
    }
    memmove_inner((new.hi - ncopy) as unsafe::Pointer, (old.hi - ncopy) as unsafe::Pointer, ncopy)
    adjustctxt(gp, &adjinfo)
    adjustdefers(gp, &adjinfo)
    adjustpanics(gp, &adjinfo)
    if adjinfo.sghi != 0 {
        adjinfo.sghi += adjinfo.delta
    }
    gp.stack = new
    gp.stackguard0 = new.lo + STACK_GUARD
    gp.sched.sp = new.hi - used
    gp.stktopsp += adjinfo.delta
    let mutable u = Unwinder {}
    {
        u.init(gp, 0)
        while u.valid() {
            adjustframe(&u.frame, &adjinfo)
            u.next()
        }
    }
    if VALGRINDENABLED {
        if gp.valgrind_stack_id == 0 {
            gp.valgrind_stack_id = valgrind_register_stack(new.lo as unsafe::Pointer, new.hi as unsafe::Pointer)
        } else {
            valgrind_change_stack(gp.valgrind_stack_id, new.lo as unsafe::Pointer, new.hi as unsafe::Pointer)
        }
    }
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        memclr_no_heap_pointers_inner(old.lo as unsafe::Pointer, old.hi - old.lo)
        secret_erase_registers()
    }
    if stack_poison_copy_inner != 0 {
        fillstack(old, 0xfc)
    }
    stackfree(old)
}

// round x up to a power of 2.
function round2(x: int32) -> int32 {
    let mutable s = 0 as uint
    while 1 << s < x {
        s += 1
    }
    return 1 << s
}

// Called from runtime·morestack when more stack is needed.
// Allocate larger stack and relocate to new stack.
// Stack growth is multiplicative, for constant amortized cost.
// g->atomicstatus will be Grunning or Gscanrunning upon entry.
// If the scheduler is trying to stop this g, then it will set preemptStop.
// This must be nowritebarrierrec because it can be called as part of
// stack growth from other nowritebarrierrec functions, but the
// compiler doesn't check this.
//x:nowritebarrierrec
function newstack() {
    let mutable thisg = getg_inner()
    if thisg.m.morebuf.g.ptr().stackguard0 == STACK_FORK {
        throw("stack growth after fork")
    }
    if thisg.m.morebuf.g.ptr() != thisg.m.curg {
        print("runtime: newstack called from g=", thisg.m.morebuf.g as hex, "\n" + "\tm=", thisg.m, " m->curg=", thisg.m.curg, " m->g0=", thisg.m.g0, " m->gsignal=", thisg.m.gsignal, "\n")
        let morebuf = thisg.m.morebuf
        traceback(morebuf.pc, morebuf.sp, morebuf.lr, morebuf.g.ptr())
        throw("runtime: wrong goroutine in newstack")
    }
    let mutable gp = thisg.m.curg
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        secret_erase_registers()
    }
    if thisg.m.curg.throwsplit {
        let morebuf = thisg.m.morebuf
        gp.syscallsp = morebuf.sp
        gp.syscallpc = morebuf.pc
        let mutable pcname = "(unknown)"
        let mutable pcoff = 0 as uintptr
        let f = findfunc(gp.sched.pc)
        if f.valid() {
            pcname = funcname(f)
            pcoff = gp.sched.pc - f.entry()
        }
        print("runtime: newstack at ", pcname, "+", pcoff as hex, " sp=", gp.sched.sp as hex, " stack=[", gp.stack.lo as hex, ", ", gp.stack.hi as hex, "]\n", "\tmorebuf={pc:", morebuf.pc as hex, " sp:", morebuf.sp as hex, " lr:", morebuf.lr as hex, "}\n", "\tsched={pc:", gp.sched.pc as hex, " sp:", gp.sched.sp as hex, " lr:", gp.sched.lr as hex, " ctxt:", gp.sched.ctxt, "}\n")
        thisg.m.traceback = 2
        traceback(morebuf.pc, morebuf.sp, morebuf.lr, gp)
        throw("runtime: stack split at bad time")
    }
    let morebuf = thisg.m.morebuf
    thisg.m.morebuf.pc = 0
    thisg.m.morebuf.lr = 0
    thisg.m.morebuf.sp = 0
    thisg.m.morebuf.g = 0
    let stackguard0 = atomic::loaduintptr(&gp.stackguard0)
    let preempt = stackguard0 == STACK_PREEMPT
    if preempt {
        if not can_preempt_m(thisg.m) {
            gp.stackguard0 = gp.stack.lo + STACK_GUARD
            gogo(&gp.sched)
        }
    }
    if gp.stack.lo == 0 {
        throw("missing stack in newstack")
    }
    let mutable sp = gp.sched.sp
    if goarch::ARCH_FAMILY == goarch::AMD64 or goarch::ARCH_FAMILY == goarch::I386 or goarch::ARCH_FAMILY == goarch::WASM {
        sp -= goarch::PTR_SIZE
    }
    if STACK_DEBUG >= 1 or sp < gp.stack.lo {
        print("runtime: newstack sp=", sp as hex, " stack=[", gp.stack.lo as hex, ", ", gp.stack.hi as hex, "]\n", "\tmorebuf={pc:", morebuf.pc as hex, " sp:", morebuf.sp as hex, " lr:", morebuf.lr as hex, "}\n", "\tsched={pc:", gp.sched.pc as hex, " sp:", gp.sched.sp as hex, " lr:", gp.sched.lr as hex, " ctxt:", gp.sched.ctxt, "}\n")
    }
    if sp < gp.stack.lo {
        print("runtime: gp=", gp, ", goid=", gp.goid, ", gp->status=", readgstatus(gp) as hex, "\n ")
        print("runtime: split stack overflow: ", sp as hex, " < ", gp.stack.lo as hex, "\n")
        throw("runtime: split stack overflow")
    }
    if preempt {
        if gp == thisg.m.g0 {
            throw("runtime: preempt g0")
        }
        if thisg.m.p == 0 and thisg.m.locks == 0 {
            throw("runtime: g is running but p is not")
        }
        if gp.preempt_shrink {
            gp.preempt_shrink = false
            shrinkstack(gp)
        }
        gp.sync_safe_point = true
        if gp.preempt_stop {
            preempt_park(gp)
        }
        gopreempt_m(gp)
    }
    let oldsize = gp.stack.hi - gp.stack.lo
    let mutable newsize = oldsize * 2
    {
        let f = findfunc(gp.sched.pc)
        if f.valid() {
            let max = func_max_sp_delta(f) as uintptr
            let needed = max + STACK_GUARD
            let used = gp.stack.hi - gp.sched.sp
            while newsize - used < needed {
                newsize *= 2
            }
        }
    }
    if stackguard0 == STACK_FORCE_MOVE {
        newsize = oldsize
    }
    if newsize > maxstacksize or newsize > maxstackceiling {
        if maxstacksize < maxstackceiling {
            print("runtime: goroutine stack exceeds ", maxstacksize, "-byte limit\n")
        } else {
            print("runtime: goroutine stack exceeds ", maxstackceiling, "-byte limit\n")
        }
        print("runtime: sp=", sp as hex, " stack=[", gp.stack.lo as hex, ", ", gp.stack.hi as hex, "]\n")
        throw("stack overflow")
    }
    casgstatus(gp, GRUNNING, GCOPYSTACK)
    copystack(gp, newsize)
    if STACK_DEBUG >= 1 {
        print("stack grow done\n")
    }
    casgstatus(gp, GCOPYSTACK, GRUNNING)
    gogo(&gp.sched)
}

//x:nosplit
function nilfunc() {
    *(nil as &uint8) = 0
}

// adjust Gobuf as if it executed a call to fn
// and then stopped before the first instruction in fn.
function gostartcallfn(gobuf: &Gobuf, fv: &Funcval) {
    let mutable fn: unsafe::Pointer = nil
    if fv != nil {
        fn = fv.fn as unsafe::Pointer
    } else {
        fn = abi::func_pcabi_internal(nilfunc) as unsafe::Pointer
    }
    gostartcall(gobuf, fn, fv as unsafe::Pointer)
}

//x:linkname is_shrink_stack_safe runtime.isShrinkStackSafe
// is_shrink_stack_safe returns whether it's safe to attempt to shrink
// gp's stack. Shrinking the stack is only safe when we have precise
// pointer maps for all frames on the stack. The caller must hold the
// _Gscan bit for gp or must be running gp itself.
function is_shrink_stack_safe(mutable gp: &G_inner) -> boolean {
    if gp.syscallsp != 0 {
        return false
    }
    if gp.async_safe_point {
        return false
    }
    if gp.parking_on_chan.load() {
        return false
    }
    if readgstatus(gp) & ~(GSCAN as uint32) == GWAITING and gp.waitreason.is_waiting_for_suspend_g() {
        return false
    }
    return true
}

// Maybe shrink the stack being used by gp.
// gp must be stopped and we must own its stack. It may be in
// _Grunning, but only if this is our own user G.
function shrinkstack(gp: &G_inner) {
    if gp.stack.lo == 0 {
        throw("missing stack in shrinkstack")
    }
    {
        let s = readgstatus(gp)
        if s & GSCAN == 0 {
            if not (gp == getg_inner().m.curg and getg_inner() != getg_inner().m.curg and s == GRUNNING) {
                throw("bad status in shrinkstack")
            }
        }
    }
    if not is_shrink_stack_safe(gp) {
        throw("shrinkstack at bad time")
    }
    if gp == getg_inner().m.curg and gp.m.libcallsp != 0 {
        throw("shrinking stack in libcall")
    }
    if debug.gcshrinkstackoff > 0 {
        return
    }
    let oldsize = gp.stack.hi - gp.stack.lo
    let newsize = oldsize / 2
    if newsize < FIXED_STACK {
        return
    }
    let avail = gp.stack.hi - gp.stack.lo
    {
        let used = gp.stack.hi - gp.sched.sp + STACK_NOSPLIT
        if used >= avail / 4 {
            return
        }
    }
    if STACK_DEBUG > 0 {
        print("shrinking stack ", oldsize, "->", newsize, "\n")
    }
    copystack(gp, newsize)
}

//x:linkname free_stack_spans runtime.freeStackSpans
// free_stack_spans frees unused stack spans at the end of GC.
function free_stack_spans() {
    for order in 0..<stackpool.length() {
        lock_inner(&stackpool[order].item.mu)
        let mutable list = &stackpool[order].item.span
        {
            let mutable s = list.first
            while s != nil {
                let next = s.next
                if s.alloc_count == 0 {
                    list.remove(s)
                    s.manual_free_list = 0
                    os_stack_free(s)
                    mheap_.free_manual(s, SPAN_ALLOC_STACK)
                }
                s = next
            }
        }
        unlock_inner(&stackpool[order].item.mu)
    }
    lock_inner(&stack_large.lock)
    for i in 0..<stack_large.free.length() {
        {
            let mutable s = stack_large.free[i].first
            while s != nil {
                let next = s.next
                stack_large.free[i].remove(s)
                os_stack_free(s)
                mheap_.free_manual(s, SPAN_ALLOC_STACK)
                s = next
            }
        }
    }
    unlock_inner(&stack_large.lock)
}

// A stackObjectRecord is generated by the compiler for each stack object in a stack frame.
// This record must match the generator code in cmd/compile/internal/liveness/plive.go:emitStackObjects.
struct StackObjectRecord {
    off: int32,
    size: int32,
    ptr_bytes: int32,
    gcdataoff: uint32,
}

// StackObjectRecord.gcdata returns the number of bytes that contain pointers, and
// a ptr/nonptr bitmask covering those bytes.
// Note that this bitmask might be larger than internal/abi.MaxPtrmaskBytes.
function (r: &StackObjectRecord).gcdata() -> (uintptr, &byte) {
    let ptr = r as unsafe::Pointer as uintptr
    let mutable mod: &Moduledata = nil
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            if datap.gofunc <= ptr and ptr < datap.epclntab {
                mod = datap
                break
            }
            if datap.noptrbss <= ptr and ptr < datap.enoptrbss {
                mod = datap
                break
            }
            datap = datap.next
        }
    }
    let res = mod.rodata + (r.gcdataoff as uintptr)
    return (r.ptr_bytes as uintptr, res as unsafe::Pointer as &byte)
}

// This is exported as ABI0 via linkname so obj can call it.
//x:nosplit
//x:linkname morestackc runtime.morestackc
function morestackc() {
    throw("attempt to execute system stack code on user stack")
}

//x:linkname starting_stack_size runtime.startingStackSize
// starting_stack_size is the amount of stack that new tasks start with.
// It is a power of 2, and between fixedStack and maxstacksize, inclusive.
// startingStackSize is updated every GC by tracking the average size of
// stacks scanned during the GC.
let mutable starting_stack_size: uint32 = FIXED_STACK

//x:linkname gc_compute_starting_stack_size runtime.gcComputeStartingStackSize
function gc_compute_starting_stack_size() {
    if debug.adaptivestackstart == 0 {
        return
    }
    let mutable scanned_stack_size: uint64 = 0
    let mutable scanned_stacks: uint64 = 0
    for p in allp {
        scanned_stack_size += p.scanned_stack_size
        scanned_stacks += p.scanned_stacks
        p.scanned_stack_size = 0
        p.scanned_stacks = 0
    }
    if scanned_stacks == 0 {
        starting_stack_size = FIXED_STACK
        return
    }
    let mutable avg = scanned_stack_size / scanned_stacks + STACK_GUARD
    if avg > maxstacksize as uint64 {
        avg = maxstacksize as uint64
    }
    if avg < FIXED_STACK {
        avg = FIXED_STACK
    }
    starting_stack_size = round2(avg as int32) as uint32
}
