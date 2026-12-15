// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector: finalizers and block profiling.

// X 0.0.1 — src/runtime/mfinal.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import unsafe

const FIN_BLOCK_SIZE = 4 * 1024

// FinBlock is an block of finalizers to be executed. finBlocks
// are arranged in a linked list for the finalizer queue.
// finBlock is allocated from non-GC'd memory, so any heap pointers
// must be specially handled. GC currently assumes that the finalizer
// queue does not grow during marking (but it can shrink).
struct FinBlock {
    _: sys::NotInHeap,
    alllink: &FinBlock,
    next: &FinBlock,
    cnt: uint32,
    _: int32,
    fin: [Finalizer; (FIN_BLOCK_SIZE - 2 * goarch::PTR_SIZE - 2 * 4) / unsafe::sizeof(Finalizer {})],
}

//x:linkname fing_status runtime.fingStatus
let mutable fing_status: atomic::Uint32

const FING_UNINITIALIZED: uint32 = 0

const FING_CREATED: uint32 = 1

const FING_RUNNING_FINALIZER: uint32 = 2

const FING_WAIT: uint32 = 4

const FING_WAKE: uint32 = 8

let mutable finlock: Mutex_inner

let mutable fing: &G_inner

let mutable finq: &FinBlock

let mutable finc: &FinBlock

let mutable finptrmask: [byte; FIN_BLOCK_SIZE / goarch::PTR_SIZE / 8]

let mutable finqueued: uint64

let mutable finexecuted: uint64

let mutable allfin: &FinBlock

// NOTE: Layout known to queuefinalizer.
struct Finalizer {
    fn: &Funcval,
    arg: unsafe::Pointer,
    nret: uintptr,
    fint: &Type,
    ot: &Ptrtype,
}

let finalizer1 = ([byte; 5]) { (1 << 0) | (1 << 1) | (0 << 2) | (1 << 3) | (1 << 4) | (1 << 5) | (1 << 6) | (0 << 7), (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (0 << 4) | (1 << 5) | (1 << 6) | (1 << 7), (1 << 0) | (0 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5) | (0 << 6) | (1 << 7), (1 << 0) | (1 << 1) | (1 << 2) | (0 << 3) | (1 << 4) | (1 << 5) | (1 << 6) | (1 << 7), (0 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (0 << 5) | (1 << 6) | (1 << 7) }

//x:linkname lock_rank_may_queue_finalizer runtime.lockRankMayQueueFinalizer
// lock_rank_may_queue_finalizer records the lock ranking effects of a
// function that may call queuefinalizer.
function lock_rank_may_queue_finalizer() {
    lock_with_rank_may_acquire(&finlock, get_lock_rank(&finlock))
}

function queuefinalizer(p: unsafe::Pointer, fn: &Funcval, nret: uintptr, fint: &Type, ot: &Ptrtype) {
    if gcphase != G_COFF {
        throw("queuefinalizer during GC")
    }
    lock_inner(&finlock)
    if finq == nil or finq.cnt == finq.fin.length() as uint32 {
        if finc == nil {
            finc = persistentalloc(FIN_BLOCK_SIZE, 0, &memstats.gc_misc_sys) as &FinBlock
            finc.alllink = allfin
            allfin = finc
            if finptrmask[0] == 0 {
                if unsafe::sizeof(Finalizer {}) != 5 * goarch::PTR_SIZE or unsafe::offsetof(Finalizer {}.fn) != 0 or unsafe::offsetof(Finalizer {}.arg) != goarch::PTR_SIZE or unsafe::offsetof(Finalizer {}.nret) != 2 * goarch::PTR_SIZE or unsafe::offsetof(Finalizer {}.fint) != 3 * goarch::PTR_SIZE or unsafe::offsetof(Finalizer {}.ot) != 4 * goarch::PTR_SIZE {
                    throw("finalizer out of sync")
                }
                for i in 0..<finptrmask.length() {
                    finptrmask[i] = finalizer1[i % finalizer1.length()]
                }
            }
        }
        let mutable block = finc
        finc = block.next
        block.next = finq
        finq = block
    }
    let mutable f = &finq.fin[finq.cnt]
    atomic::xadd(&finq.cnt, +1)
    f.fn = fn
    f.nret = nret
    f.fint = fint
    f.ot = ot
    f.arg = p
    finqueued += 1
    unlock_inner(&finlock)
    fing_status.or(FING_WAKE)
}

//x:nowritebarrier
function iterate_finq(callback: (&Funcval, unsafe::Pointer, uintptr, &Type, &Ptrtype) -> unit) {
    {
        let mutable fb = allfin
        while fb != nil {
            {
                let mutable i = 0 as uint32
                while i < fb.cnt {
                    let f = &fb.fin[i]
                    callback(f.fn, f.arg, f.nret, f.fint, f.ot)
                    i += 1
                }
            }
            fb = fb.alllink
        }
    }
}

function wakefing() -> &G_inner {
    {
        let ok = fing_status.compare_and_swap(FING_CREATED | FING_WAIT | FING_WAKE, FING_CREATED)
        if ok {
            return fing
        }
    }
    return nil
}

function createfing() {
    if fing_status.load() == FING_UNINITIALIZED and fing_status.compare_and_swap(FING_UNINITIALIZED, FING_CREATED) {
        concurrently { run_finalizers() }
    }
}

function finalizercommit(gp: &G_inner, lock: unsafe::Pointer) -> boolean {
    unlock_inner(lock as &Mutex_inner)
    fing_status.or(FING_WAIT)
    return true
}

//x:linkname fin_read_queue_stats runtime.finReadQueueStats
function fin_read_queue_stats() -> (uint64, uint64) {
    let mutable queued: uint64 = 0
    let mutable executed: uint64 = 0
    lock_inner(&finlock)
    queued = finqueued
    executed = finexecuted
    unlock_inner(&finlock)
    return (queued, executed)
}

//x:linkname run_finalizers runtime.runFinalizers
// This is the task that runs all of the finalizers.
function run_finalizers() {
    let mutable frame: unsafe::Pointer = nil
    let mutable framecap: uintptr = 0
    let mutable arg_regs: integer = 0
    let gp = getg_inner()
    lock_inner(&finlock)
    fing = gp
    unlock_inner(&finlock)
    loop {
        lock_inner(&finlock)
        let mutable fb = finq
        finq = nil
        if fb == nil {
            gopark(finalizercommit, (&finlock) as unsafe::Pointer, WAIT_REASON_FINALIZER_WAIT, TRACE_BLOCK_SYSTEM_GOROUTINE, 1)
            continue
        }
        arg_regs = int_arg_regs
        unlock_inner(&finlock)
        if RACEENABLED_inner {
            racefingo()
        }
        while fb != nil {
            let n = fb.cnt
            {
                let mutable i = n
                while i > 0 {
                    let mutable f = &fb.fin[i - 1]
                    let mutable regs = abi::RegArgs {}
                    let framesz = unsafe::sizeof(nil as any) + f.nret
                    if framecap < framesz {
                        frame = mallocgc(framesz, nil, true)
                        framecap = framesz
                    }
                    if f.fint == nil {
                        throw("missing type in finalizer")
                    }
                    let mutable r = frame
                    if arg_regs > 0 {
                        r = (&regs.ints) as unsafe::Pointer
                    } else {
                        *(frame as &[uintptr; 2]) = ([uintptr; 2])::zero()
                    }
                    when f.fint.kind() is {
                        abi::POINTER => {
                            *(r as &unsafe::Pointer) = f.arg
                        }
                        abi::INTERFACE => {
                            let ityp = f.fint as unsafe::Pointer as &Interfacetype
                            (r as &Eface).type = &f.ot.type
                            (r as &Eface).data = f.arg
                            if ityp.methods.length() != 0 {
                                (r as &Iface).tab = assert_e2_i(ityp, (r as &Eface).type)
                            }
                        }
                        _ => {
                            throw("bad type kind in finalizer")
                        }
                    }
                    fing_status.or(FING_RUNNING_FINALIZER)
                    reflectcall(nil, f.fn as unsafe::Pointer, frame, framesz as uint32, framesz as uint32, framesz as uint32, &regs)
                    fing_status.and(~FING_RUNNING_FINALIZER)
                    f.fn = nil
                    f.arg = nil
                    f.ot = nil
                    atomic::store(&fb.cnt, i - 1)
                    i -= 1
                }
            }
            let next = fb.next
            lock_inner(&finlock)
            finexecuted += n as uint64
            fb.next = finc
            finc = fb
            unlock_inner(&finlock)
            fb = next
        }
    }
}

//x:linkname is_go_pointer_without_span runtime.isGoPointerWithoutSpan
function is_go_pointer_without_span(p: unsafe::Pointer) -> boolean {
    if p == (&zerobase) as unsafe::Pointer {
        return true
    }
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            if (datap.noptrdata <= p as uintptr and p as uintptr < datap.enoptrdata) or (datap.data <= p as uintptr and p as uintptr < datap.edata) or (datap.bss <= p as uintptr and p as uintptr < datap.ebss) or (datap.noptrbss <= p as uintptr and p as uintptr < datap.enoptrbss) {
                return true
            }
            datap = datap.next
        }
    }
    return false
}

// block_until_empty_finalizer_queue_inner blocks until either the finalizer
// queue is emptied (and the finalizers have executed) or the timeout
// is reached. Returns true if the finalizer queue was emptied.
// This is used by the runtime, sync, and unique tests.
function block_until_empty_finalizer_queue_inner(timeout: int64) -> boolean {
    let start = nanotime_inner()
    while nanotime_inner() - start < timeout {
        lock_inner(&finlock)
        let mutable empty = finq == nil
        empty = empty and readgstatus(fing) == GWAITING and fing.waitreason == WAIT_REASON_FINALIZER_WAIT
        unlock_inner(&finlock)
        if empty {
            return true
        }
        gosched()
    }
    return false
}

//x:linkname set_finalizer runtime.SetFinalizer
// set_finalizer sets the finalizer associated with obj to the provided
// finalizer function. When the garbage collector finds an unreachable block
// with an associated finalizer, it clears the association and runs
// finalizer(obj) in a separate task. This makes obj reachable again,
// but now without an associated finalizer. Assuming that SetFinalizer
// is not called again, the next time the garbage collector sees
// that obj is unreachable, it will free obj.
// SetFinalizer(obj, nil) clears any finalizer associated with obj.
// New Go code should consider using `add_cleanup` instead, which is much
// less error-prone than SetFinalizer.
// The argument obj must be a pointer to an object allocated by calling
// new, by taking the address of a composite literal, or by taking the
// address of a local variable.
// The argument finalizer must be a function that takes a single argument
// to which obj's type can be assigned, and can have arbitrary ignored return
// values. If either of these is not true, SetFinalizer may abort the
// program.
// Finalizers are run in dependency order: if A points at B, both have
// finalizers, and they are otherwise unreachable, only the finalizer
// for A runs; once A is freed, the finalizer for B can run.
// If a cyclic structure includes a block with a finalizer, that
// cycle is not guaranteed to be garbage collected and the finalizer
// is not guaranteed to run, because there is no ordering that
// respects the dependencies.
// The finalizer is scheduled to run at some arbitrary time after the
// program can no longer reach the object to which obj points.
// There is no guarantee that finalizers will run before a program exits,
// so typically they are useful only for releasing non-memory resources
// associated with an object during a long-running program.
// For example, an [os.File] object could use a finalizer to close the
// associated operating system file descriptor when a program discards
// an os.File without calling Close, but it would be a mistake
// to depend on a finalizer to flush an in-memory I/O buffer such as a
// [bufio.Writer], because the buffer would not be flushed at program exit.
// It is not guaranteed that a finalizer will run if the size of *obj is
// zero bytes, because it may share same address with other zero-size
// objects in memory. See https://go.dev/ref/spec#Size_and_alignment_guarantees.
// It is not guaranteed that a finalizer will run for objects allocated
// in initializers for package-level variables. Such objects may be
// linker-allocated, not heap-allocated.
// Note that because finalizers may execute arbitrarily far into the future
// after an object is no longer referenced, the runtime is allowed to perform
// a space-saving optimization that batches objects together in a single
// allocation slot. The finalizer for an unreferenced object in such an
// allocation may never run if it always exists in the same batch as a
// referenced object. Typically, this batching only happens for tiny
// (on the order of 16 bytes or less) and pointer-free objects.
// A finalizer may run as soon as an object becomes unreachable.
// In order to use finalizers correctly, the program must ensure that
// the object is reachable until it is no longer required.
// Objects stored in global variables, or that can be found by tracing
// pointers from a global variable, are reachable. A function argument or
// receiver may become unreachable at the last point where the function
// mentions it. To make an unreachable object reachable, pass the object
// to a call of the `keep_alive` function to mark the last point in the
// function where the object must be reachable.
// For example, if p points to a struct, such as os.File, that contains
// a file descriptor d, and p has a finalizer that closes that file
// descriptor, and if the last use of p in a function is a call to
// syscall.Write(p.d, buf, size), then p may be unreachable as soon as
// the program enters [syscall.Write]. The finalizer may run at that moment,
// closing p.d, causing syscall.Write to fail because it is writing to
// a closed file descriptor (or, worse, to an entirely different
// file descriptor opened by a different task). To avoid this problem,
// call KeepAlive(p) after the call to syscall.Write.
// A single task runs all finalizers for a program, sequentially.
// If a finalizer must run for a long time, it should do so by starting
// a new task.
// In the terminology of the Go memory model, a call
// SetFinalizer(x, f) “synchronizes before” the finalization call f(x).
// However, there is no guarantee that KeepAlive(x) or any other use of x
// “synchronizes before” f(x), so in general a finalizer should use a mutex
// or other synchronization mechanism if it needs to access mutable state in x.
// For example, consider a finalizer that inspects a mutable field in x
// that is modified from time to time in the main program before x
// becomes unreachable and the finalizer is invoked.
// The modifications in the main program and the inspection in the finalizer
// need to use appropriate synchronization, such as mutexes or atomic updates,
// to avoid read-write races.
export function set_finalizer(mutable obj: any, mutable finalizer: any) {
    let e = eface_of(&obj)
    let mutable etyp = e.type
    if etyp == nil {
        throw("runtime.SetFinalizer: first argument is nil")
    }
    if etyp.kind() != abi::POINTER {
        throw("runtime.SetFinalizer: first argument is " + to_r_type(etyp).string() + ", not pointer")
    }
    let mutable ot = etyp as unsafe::Pointer as &Ptrtype
    if ot.elem == nil {
        throw("nil elem type!")
    }
    if in_user_arena_chunk(e.data as uintptr) {
        throw("runtime.SetFinalizer: first argument was allocated into an arena")
    }
    if debug.sbrk != 0 {
        return
    }
    let (mutable base, span, _) = find_object(e.data as uintptr, 0, 0)
    if base == 0 {
        if is_go_pointer_without_span(e.data) {
            return
        }
        throw("runtime.SetFinalizer: pointer not in allocated block")
    }
    if not span.spanclass.noscan() and not heap_bits_in_span(span.elemsize) and span.spanclass.sizeclass() != 0 {
        base += gc_pkg::MALLOC_HEADER_SIZE
    }
    if e.data as uintptr != base {
        if ot.elem == nil or ot.elem.pointers() or ot.elem.size_ >= MAX_TINY_SIZE {
            throw("runtime.SetFinalizer: pointer not at beginning of allocated block")
        }
    }
    let f = eface_of(&finalizer)
    let mutable ftyp = f.type
    if ftyp == nil {
        systemstack(function() {
            removefinalizer(e.data)
            if debug.checkfinalizers != 0 {
                clear_finalizer_context(e.data as uintptr)
                keep_alive(e.data)
            }
        })
        return
    }
    if ftyp.kind() != abi::FUNC {
        throw("runtime.SetFinalizer: second argument is " + to_r_type(ftyp).string() + ", not a function")
    }
    let mutable ft = ftyp as unsafe::Pointer as &Functype
    if ft.is_variadic() {
        throw("runtime.SetFinalizer: cannot pass " + to_r_type(etyp).string() + " to finalizer " + to_r_type(ftyp).string() + " because dotdotdot")
    }
    if ft.in_count != 1 {
        throw("runtime.SetFinalizer: cannot pass " + to_r_type(etyp).string() + " to finalizer " + to_r_type(ftyp).string())
    }
    let mutable fint = ft.in_slice()[0]
    when {
        fint == etyp => {
            jump 'okarg
        }
        fint.kind() == abi::POINTER => {
            if (fint.uncommon() == nil or etyp.uncommon() == nil) and (fint as unsafe::Pointer as &Ptrtype).elem == ot.elem {
                jump 'okarg
            }
        }
        fint.kind() == abi::INTERFACE => {
            let ityp = fint as unsafe::Pointer as &Interfacetype
            if ityp.methods.length() == 0 {
                jump 'okarg
            }
            {
                let itab = assert_e2_i2(ityp, eface_of(&obj).type)
                if itab != nil {
                    jump 'okarg
                }
            }
        }
    }
    throw("runtime.SetFinalizer: cannot pass " + to_r_type(etyp).string() + " to finalizer " + to_r_type(ftyp).string())
    label 'okarg:
    let mutable nret = 0 as uintptr
    let outs = ft.out_slice()
    for t in outs {
        nret = align_up_inner(nret, t.align_ as uintptr) + t.size_
    }
    nret = align_up_inner(nret, goarch::PTR_SIZE)
    createfing()
    let callerpc = sys::get_caller_pc()
    systemstack(function() {
        if not addfinalizer(e.data, f.data as &Funcval, nret, fint, ot) {
            throw("runtime.SetFinalizer: finalizer already set")
        }
        if debug.checkfinalizers != 0 {
            set_finalizer_context(e.data, ot.elem, callerpc, (f.data as &Funcval).fn)
        }
    })
}

//x:linkname keep_alive runtime.KeepAlive
// keep_alive marks its argument as currently reachable.
// This ensures that the object is not freed, and its finalizer is not run,
// before the point in the program where KeepAlive is called.
// A very simplified example showing where KeepAlive is required:
// type File struct { d int }
// d, err := syscall.Open("/file/path", syscall.O_RDONLY, 0)
// // ... do something if err != nil ...
// p := &File{d}
// runtime.SetFinalizer(p, func(p *File) { syscall.Close(p.d) })
// var buf [10]byte
// n, err := syscall.Read(p.d, buf[:])
// // Ensure p is not finalized until Read returns.
// runtime.KeepAlive(p)
// // No more uses of p after this point.
// Without the KeepAlive call, the finalizer could run at the start of
// [syscall.Read], closing the file descriptor before syscall.Read makes
// the actual system call.
// Note: KeepAlive should only be used to prevent finalizers from
// running prematurely. In particular, when used with `unsafe::Pointer`,
// the rules for valid uses of unsafe.Pointer still apply.
export function keep_alive(x: any) {
    if cgo_always_false {
        println(x)
    }
}
