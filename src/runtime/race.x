// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build race

// X 0.0.1 — src/runtime/race.x
module runtime

import internal.abi
import unsafe

//x:linkname race_read runtime.RaceRead
export extern function race_read(addr: unsafe::Pointer)

//x:linkname race_read_inner internal/race.Read
//x:nosplit
function race_read_inner(addr: unsafe::Pointer) {
    race_read(addr)
}

//x:linkname race_write runtime.RaceWrite
export extern function race_write(addr: unsafe::Pointer)

//x:linkname race_write_inner internal/race.Write
//x:nosplit
function race_write_inner(addr: unsafe::Pointer) {
    race_write(addr)
}

//x:linkname race_read_range runtime.RaceReadRange
export extern function race_read_range(addr: unsafe::Pointer, len: integer)

//x:linkname race_read_range_inner internal/race.ReadRange
//x:nosplit
function race_read_range_inner(addr: unsafe::Pointer, len: integer) {
    race_read_range(addr, len)
}

//x:linkname race_write_range runtime.RaceWriteRange
export extern function race_write_range(addr: unsafe::Pointer, len: integer)

//x:linkname race_write_range_inner internal/race.WriteRange
//x:nosplit
function race_write_range_inner(addr: unsafe::Pointer, len: integer) {
    race_write_range(addr, len)
}

//x:linkname race_errors runtime.RaceErrors
export function race_errors() -> integer {
    let mutable n: uint64 = 0
    racecall(&tsan_report_count, (&n) as unsafe::Pointer as uintptr, 0, 0, 0)
    return n as integer
}

//x:linkname race_errors_inner internal/race.Errors
//x:nosplit
function race_errors_inner() -> integer {
    return race_errors()
}

//x:linkname race_acquire runtime.RaceAcquire
// RaceAcquire/RaceRelease/RaceReleaseMerge establish happens-before relations
// between tasks. These inform the race detector about actual synchronization
// that it can't see for some reason (e.g. synchronization within RaceDisable/RaceEnable
// sections of code).
// RaceAcquire establishes a happens-before relation with the preceding
// RaceReleaseMerge on addr up to and including the last RaceRelease on addr.
// In terms of the C memory model (C11 §5.1.2.4, §7.17.3),
// RaceAcquire is equivalent to atomic_load(memory_order_acquire).
//x:nosplit
export function race_acquire(addr: unsafe::Pointer) {
    raceacquire(addr)
}

//x:linkname race_acquire_inner internal/race.Acquire
//x:nosplit
function race_acquire_inner(addr: unsafe::Pointer) {
    race_acquire(addr)
}

//x:linkname race_release runtime.RaceRelease
// race_release performs a release operation on addr that
// can synchronize with a later RaceAcquire on addr.
// In terms of the C memory model, RaceRelease is equivalent to
// atomic_store(memory_order_release).
//x:nosplit
export function race_release(addr: unsafe::Pointer) {
    racerelease(addr)
}

//x:linkname race_release_inner internal/race.Release
//x:nosplit
function race_release_inner(addr: unsafe::Pointer) {
    race_release(addr)
}

//x:linkname race_release_merge runtime.RaceReleaseMerge
// race_release_merge is like RaceRelease, but also establishes a happens-before
// relation with the preceding RaceRelease or RaceReleaseMerge on addr.
// In terms of the C memory model, RaceReleaseMerge is equivalent to
// atomic_exchange(memory_order_release).
//x:nosplit
export function race_release_merge(addr: unsafe::Pointer) {
    racereleasemerge(addr)
}

//x:linkname race_release_merge_inner internal/race.ReleaseMerge
//x:nosplit
function race_release_merge_inner(addr: unsafe::Pointer) {
    race_release_merge(addr)
}

//x:linkname race_disable runtime.RaceDisable
// race_disable disables handling of race synchronization events in the current task.
// Handling is re-enabled with RaceEnable. RaceDisable/RaceEnable can be nested.
// Non-synchronization events (memory accesses, function entry/exit) still affect
// the race detector.
//x:nosplit
export function race_disable() {
    let mutable gp = getg()
    if gp.raceignore == 0 {
        racecall(&tsan_go_ignore_sync_begin, gp.racectx, 0, 0, 0)
    }
    gp.raceignore += 1
}

//x:linkname race_disable_inner internal/race.Disable
//x:nosplit
function race_disable_inner() {
    race_disable()
}

//x:linkname race_enable runtime.RaceEnable
// race_enable re-enables handling of race events in the current task.
//x:nosplit
export function race_enable() {
    let mutable gp = getg()
    gp.raceignore -= 1
    if gp.raceignore == 0 {
        racecall(&tsan_go_ignore_sync_end, gp.racectx, 0, 0, 0)
    }
}

//x:linkname race_enable_inner internal/race.Enable
//x:nosplit
function race_enable_inner() {
    race_enable()
}

const RACEENABLED_inner = true

//x:linkname race_read_object_pc runtime.raceReadObjectPC
// For all functions accepting callerpc and pc,
// callerpc is a return PC of the function that calls this function,
// pc is start PC of the function that calls this function.
function race_read_object_pc(t: &Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    let kind = t.kind()
    if kind == abi::ARRAY or kind == abi::STRUCT {
        racereadrangepc(addr, t.size_, callerpc, pc)
    } else {
        racereadpc(addr, callerpc, pc)
    }
}

//x:linkname race_read_object_pc_inner internal/race.ReadObjectPC
function race_read_object_pc_inner(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    race_read_object_pc(t, addr, callerpc, pc)
}

//x:linkname race_write_object_pc runtime.raceWriteObjectPC
function race_write_object_pc(t: &Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    let kind = t.kind()
    if kind == abi::ARRAY or kind == abi::STRUCT {
        racewriterangepc(addr, t.size_, callerpc, pc)
    } else {
        racewritepc(addr, callerpc, pc)
    }
}

//x:linkname race_write_object_pc_inner internal/race.WriteObjectPC
function race_write_object_pc_inner(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    race_write_object_pc(t, addr, callerpc, pc)
}

//x:noescape
extern function racereadpc(addr: unsafe::Pointer, callpc: uintptr, pc: uintptr)

//x:noescape
extern function racewritepc(addr: unsafe::Pointer, callpc: uintptr, pc: uintptr)

//x:linkname race_read_pc internal/race.ReadPC
function race_read_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    racereadpc(addr, callerpc, pc)
}

//x:linkname race_write_pc internal/race.WritePC
function race_write_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    racewritepc(addr, callerpc, pc)
}

struct SymbolizeCodeContext {
    pc: uintptr,
    fn: &byte,
    file: &byte,
    line: uintptr,
    off: uintptr,
    res: uintptr,
}

let qq = ([byte; 3]) { '?', '?', 0 }

let dash = ([byte; 2]) { '-', 0 }

const RACE_GET_PROC_CMD = 0

const RACE_SYMBOLIZE_CODE_CMD = 1

const RACE_SYMBOLIZE_DATA_CMD = 2

// Callback from C into Go, runs on g0.
function racecallback(cmd: uintptr, ctx: unsafe::Pointer) {
    when cmd is {
        RACE_GET_PROC_CMD => {
            throw("should have been handled by racecallbackthunk")
        }
        RACE_SYMBOLIZE_CODE_CMD => {
            race_symbolize_code(ctx as &SymbolizeCodeContext)
        }
        RACE_SYMBOLIZE_DATA_CMD => {
            race_symbolize_data(ctx as &SymbolizeDataContext)
        }
        _ => {
            throw("unknown command")
        }
    }
}

//x:linkname race_symbolize_code runtime.raceSymbolizeCode
// race_symbolize_code reads ctx.pc and populates the rest of *ctx with
// information about the code at that pc.
// The race detector has already subtracted 1 from pcs, so they point to the last
// byte of call instructions (including calls to runtime.racewrite and friends).
// If the incoming pc is part of an inlined function, *ctx is populated
// with information about the inlined function, and on return ctx.pc is set
// to a pc in the logically containing function. (The race detector should call this
// function again with that pc.)
// If the incoming pc is not part of an inlined function, the return pc is unchanged.
function race_symbolize_code(mutable ctx: &SymbolizeCodeContext) {
    let pc = ctx.pc
    let fi = findfunc(pc)
    if fi.valid() {
        let (u, mutable uf) = new_inline_unwinder(fi, pc)
        while uf.valid() {
            let sf = u.src_func(uf)
            if sf.func_id == abi::FUNC_ID_WRAPPER and u.is_inlined(uf) {
                uf = u.next(uf)
                continue
            }
            let name = sf.name()
            let (file, line) = u.file_line(uf)
            if line == 0 {
                uf = u.next(uf)
                continue
            }
            ctx.fn = &bytes(name)[0]
            ctx.line = line as uintptr
            ctx.file = &bytes(file)[0]
            ctx.off = pc - fi.entry()
            ctx.res = 1
            if u.is_inlined(uf) {
                uf = u.next(uf)
                ctx.pc = uf.pc
            }
            return
            uf = u.next(uf)
        }
    }
    ctx.fn = &qq[0]
    ctx.file = &dash[0]
    ctx.line = 0
    ctx.off = ctx.pc
    ctx.res = 1
}

struct SymbolizeDataContext {
    addr: uintptr,
    heap: uintptr,
    start: uintptr,
    size: uintptr,
    name: &byte,
    file: &byte,
    line: uintptr,
    res: uintptr,
}

//x:linkname race_symbolize_data runtime.raceSymbolizeData
function race_symbolize_data(mutable ctx: &SymbolizeDataContext) {
    {
        let (base, span, _) = find_object(ctx.addr, 0, 0)
        if base != 0 {
            ctx.heap = 1
            ctx.start = base
            ctx.size = span.elemsize
            ctx.res = 1
        }
    }
}

// Race runtime functions called via runtime·racecall.
//x:linkname tsan_init __tsan_init
let mutable tsan_init: byte

//x:linkname tsan_fini __tsan_fini
let mutable tsan_fini: byte

//x:linkname tsan_proc_create __tsan_proc_create
let mutable tsan_proc_create: byte

//x:linkname tsan_proc_destroy __tsan_proc_destroy
let mutable tsan_proc_destroy: byte

//x:linkname tsan_map_shadow __tsan_map_shadow
let mutable tsan_map_shadow: byte

//x:linkname tsan_finalizer_goroutine __tsan_finalizer_goroutine
let mutable tsan_finalizer_goroutine: byte

//x:linkname tsan_go_start __tsan_go_start
let mutable tsan_go_start: byte

//x:linkname tsan_go_end __tsan_go_end
let mutable tsan_go_end: byte

//x:linkname tsan_malloc __tsan_malloc
let mutable tsan_malloc: byte

//x:linkname tsan_free __tsan_free
let mutable tsan_free: byte

//x:linkname tsan_acquire __tsan_acquire
let mutable tsan_acquire: byte

//x:linkname tsan_release __tsan_release
let mutable tsan_release: byte

//x:linkname tsan_release_acquire __tsan_release_acquire
let mutable tsan_release_acquire: byte

//x:linkname tsan_release_merge __tsan_release_merge
let mutable tsan_release_merge: byte

//x:linkname tsan_go_ignore_sync_begin __tsan_go_ignore_sync_begin
let mutable tsan_go_ignore_sync_begin: byte

//x:linkname tsan_go_ignore_sync_end __tsan_go_ignore_sync_end
let mutable tsan_go_ignore_sync_end: byte

//x:linkname tsan_report_count __tsan_report_count
let mutable tsan_report_count: byte

// start/end of global data (data+bss).
let mutable racedatastart: uintptr

let mutable racedataend: uintptr

// start/end of heap for race_amd64.s
let mutable racearenastart: uintptr

let mutable racearenaend: uintptr

extern function racefuncenter(callpc: uintptr)

extern function racefuncenterfp(fp: uintptr)

extern function racefuncexit()

extern function raceread(addr: uintptr)

extern function racewrite(addr: uintptr)

extern function racereadrange(addr: uintptr, size: uintptr)

extern function racewriterange(addr: uintptr, size: uintptr)

extern function racereadrangepc1(addr: uintptr, size: uintptr, pc: uintptr)

extern function racewriterangepc1(addr: uintptr, size: uintptr, pc: uintptr)

extern function racecallbackthunk(_: uintptr)

// racecall allows calling an arbitrary function fn from C race runtime
// with up to 4 uintptr arguments.
extern function racecall(fn: &byte, arg0: uintptr, arg1: uintptr, arg2: uintptr, arg3: uintptr)

// checks if the address has shadow (i.e. heap or data/bss).
//x:nosplit
function isvalidaddr(addr: unsafe::Pointer) -> boolean {
    return (racearenastart <= addr as uintptr and addr as uintptr < racearenaend) or (racedatastart <= addr as uintptr and addr as uintptr < racedataend)
}

//x:nosplit
function raceinit() -> (uintptr, uintptr) {
    let mutable gctx: uintptr = 0
    let mutable pctx: uintptr = 0
    lock_init(&race_fini_lock, lock_rank_race_fini)
    if not iscgo and goos != "darwin" {
        throw("raceinit: race build must use cgo")
    }
    racecall(&tsan_init, (&gctx) as unsafe::Pointer as uintptr, (&pctx) as unsafe::Pointer as uintptr, abi::func_pcabi0(racecallbackthunk), 0)
    let mutable start = ~(0 as uintptr)
    let mutable end = 0 as uintptr
    if start > firstmoduledata.noptrdata {
        start = firstmoduledata.noptrdata
    }
    if start > firstmoduledata.data {
        start = firstmoduledata.data
    }
    if start > firstmoduledata.noptrbss {
        start = firstmoduledata.noptrbss
    }
    if start > firstmoduledata.bss {
        start = firstmoduledata.bss
    }
    if end < firstmoduledata.enoptrdata {
        end = firstmoduledata.enoptrdata
    }
    if end < firstmoduledata.edata {
        end = firstmoduledata.edata
    }
    if end < firstmoduledata.enoptrbss {
        end = firstmoduledata.enoptrbss
    }
    if end < firstmoduledata.ebss {
        end = firstmoduledata.ebss
    }
    racedatastart = start
    racedataend = end
    start = align_down(start, page_size)
    end = align_up(end, page_size)
    racecall(&tsan_map_shadow, start, end - start, 0, 0)
    return (gctx, pctx)
}

//x:nosplit
function racefini() {
    lock(&race_fini_lock)
    entersyscall()
    os_preempt_ext_enter(getg().m)
    racecall(&tsan_fini, 0, 0, 0, 0)
}

//x:nosplit
function raceproccreate() -> uintptr {
    let mutable ctx: uintptr = 0
    racecall(&tsan_proc_create, (&ctx) as unsafe::Pointer as uintptr, 0, 0, 0)
    return ctx
}

//x:nosplit
function raceprocdestroy(ctx: uintptr) {
    racecall(&tsan_proc_destroy, ctx, 0, 0, 0)
}

//x:nosplit
function racemapshadow(addr: unsafe::Pointer, size: uintptr) {
    if racearenastart == 0 {
        racearenastart = addr as uintptr
    }
    if racearenaend < (addr as uintptr) + size {
        racearenaend = (addr as uintptr) + size
    }
    racecall(&tsan_map_shadow, addr as uintptr, size, 0, 0)
}

//x:nosplit
function racemalloc(p: unsafe::Pointer, sz: uintptr) {
    racecall(&tsan_malloc, 0, 0, p as uintptr, sz)
}

//x:nosplit
function racefree(p: unsafe::Pointer, sz: uintptr) {
    racecall(&tsan_free, p as uintptr, sz, 0, 0)
}

//x:nosplit
function racegostart(pc: uintptr) -> uintptr {
    let gp = getg()
    let mutable spawng: &G = any::zero()
    if gp.m.curg != nil {
        spawng = gp.m.curg
    } else {
        spawng = gp
    }
    let mutable racectx: uintptr = 0
    racecall(&tsan_go_start, spawng.racectx, (&racectx) as unsafe::Pointer as uintptr, pc, 0)
    return racectx
}

//x:nosplit
function racegoend() {
    racecall(&tsan_go_end, getg().racectx, 0, 0, 0)
}

//x:nosplit
function racectxstart(pc: uintptr, spawnctx: uintptr) -> uintptr {
    let mutable racectx: uintptr = 0
    racecall(&tsan_go_start, spawnctx, (&racectx) as unsafe::Pointer as uintptr, pc, 0)
    return racectx
}

//x:nosplit
function racectxend(racectx: uintptr) {
    racecall(&tsan_go_end, racectx, 0, 0, 0)
}

//x:nosplit
function racewriterangepc(addr: unsafe::Pointer, sz: uintptr, callpc: uintptr, pc: uintptr) {
    let gp = getg()
    if gp != gp.m.curg {
        return
    }
    if callpc != 0 {
        racefuncenter(callpc)
    }
    racewriterangepc1(addr as uintptr, sz, pc)
    if callpc != 0 {
        racefuncexit()
    }
}

//x:nosplit
function racereadrangepc(addr: unsafe::Pointer, sz: uintptr, callpc: uintptr, pc: uintptr) {
    let gp = getg()
    if gp != gp.m.curg {
        return
    }
    if callpc != 0 {
        racefuncenter(callpc)
    }
    racereadrangepc1(addr as uintptr, sz, pc)
    if callpc != 0 {
        racefuncexit()
    }
}

//x:nosplit
function raceacquire(addr: unsafe::Pointer) {
    raceacquireg(getg(), addr)
}

//x:nosplit
function raceacquireg(gp: &G, addr: unsafe::Pointer) {
    if getg().raceignore != 0 or not isvalidaddr(addr) {
        return
    }
    racecall(&tsan_acquire, gp.racectx, addr as uintptr, 0, 0)
}

//x:nosplit
function raceacquirectx(racectx: uintptr, addr: unsafe::Pointer) {
    if not isvalidaddr(addr) {
        return
    }
    racecall(&tsan_acquire, racectx, addr as uintptr, 0, 0)
}

//x:nosplit
function racerelease(addr: unsafe::Pointer) {
    racereleaseg(getg(), addr)
}

//x:nosplit
function racereleaseg(gp: &G, addr: unsafe::Pointer) {
    if getg().raceignore != 0 or not isvalidaddr(addr) {
        return
    }
    racecall(&tsan_release, gp.racectx, addr as uintptr, 0, 0)
}

//x:nosplit
function racereleaseacquire(addr: unsafe::Pointer) {
    racereleaseacquireg(getg(), addr)
}

//x:nosplit
function racereleaseacquireg(gp: &G, addr: unsafe::Pointer) {
    if getg().raceignore != 0 or not isvalidaddr(addr) {
        return
    }
    racecall(&tsan_release_acquire, gp.racectx, addr as uintptr, 0, 0)
}

//x:nosplit
function racereleasemerge(addr: unsafe::Pointer) {
    racereleasemergeg(getg(), addr)
}

//x:nosplit
function racereleasemergeg(gp: &G, addr: unsafe::Pointer) {
    if getg().raceignore != 0 or not isvalidaddr(addr) {
        return
    }
    racecall(&tsan_release_merge, gp.racectx, addr as uintptr, 0, 0)
}

//x:nosplit
function racefingo() {
    racecall(&tsan_finalizer_goroutine, getg().racectx, 0, 0, 0)
}

//x:linkname abigen_sync_atomic_load_int32 sync/atomic.LoadInt32
extern function abigen_sync_atomic_load_int32(addr: &int32) -> int32

//x:linkname abigen_sync_atomic_load_int64 sync/atomic.LoadInt64
extern function abigen_sync_atomic_load_int64(addr: &int64) -> int64

//x:linkname abigen_sync_atomic_load_uint32 sync/atomic.LoadUint32
extern function abigen_sync_atomic_load_uint32(addr: &uint32) -> uint32

//x:linkname abigen_sync_atomic_load_uint64 sync/atomic.LoadUint64
extern function abigen_sync_atomic_load_uint64(addr: &uint64) -> uint64

//x:linkname abigen_sync_atomic_load_uintptr sync/atomic.LoadUintptr
extern function abigen_sync_atomic_load_uintptr(addr: &uintptr) -> uintptr

//x:linkname abigen_sync_atomic_load_pointer sync/atomic.LoadPointer
extern function abigen_sync_atomic_load_pointer(addr: &unsafe::Pointer) -> unsafe::Pointer

//x:linkname abigen_sync_atomic_store_int32 sync/atomic.StoreInt32
extern function abigen_sync_atomic_store_int32(addr: &int32, val: int32)

//x:linkname abigen_sync_atomic_store_int64 sync/atomic.StoreInt64
extern function abigen_sync_atomic_store_int64(addr: &int64, val: int64)

//x:linkname abigen_sync_atomic_store_uint32 sync/atomic.StoreUint32
extern function abigen_sync_atomic_store_uint32(addr: &uint32, val: uint32)

//x:linkname abigen_sync_atomic_store_uint64 sync/atomic.StoreUint64
extern function abigen_sync_atomic_store_uint64(addr: &uint64, val: uint64)

//x:linkname abigen_sync_atomic_swap_int32 sync/atomic.SwapInt32
extern function abigen_sync_atomic_swap_int32(addr: &int32, new: int32) -> int32

//x:linkname abigen_sync_atomic_swap_int64 sync/atomic.SwapInt64
extern function abigen_sync_atomic_swap_int64(addr: &int64, new: int64) -> int64

//x:linkname abigen_sync_atomic_swap_uint32 sync/atomic.SwapUint32
extern function abigen_sync_atomic_swap_uint32(addr: &uint32, new: uint32) -> uint32

//x:linkname abigen_sync_atomic_swap_uint64 sync/atomic.SwapUint64
extern function abigen_sync_atomic_swap_uint64(addr: &uint64, new: uint64) -> uint64

//x:linkname abigen_sync_atomic_add_int32 sync/atomic.AddInt32
extern function abigen_sync_atomic_add_int32(addr: &int32, delta: int32) -> int32

//x:linkname abigen_sync_atomic_add_uint32 sync/atomic.AddUint32
extern function abigen_sync_atomic_add_uint32(addr: &uint32, delta: uint32) -> uint32

//x:linkname abigen_sync_atomic_add_int64 sync/atomic.AddInt64
extern function abigen_sync_atomic_add_int64(addr: &int64, delta: int64) -> int64

//x:linkname abigen_sync_atomic_add_uint64 sync/atomic.AddUint64
extern function abigen_sync_atomic_add_uint64(addr: &uint64, delta: uint64) -> uint64

//x:linkname abigen_sync_atomic_add_uintptr sync/atomic.AddUintptr
extern function abigen_sync_atomic_add_uintptr(addr: &uintptr, delta: uintptr) -> uintptr

//x:linkname abigen_sync_atomic_and_int32 sync/atomic.AndInt32
extern function abigen_sync_atomic_and_int32(addr: &int32, mask: int32) -> int32

//x:linkname abigen_sync_atomic_and_uint32 sync/atomic.AndUint32
extern function abigen_sync_atomic_and_uint32(addr: &uint32, mask: uint32) -> uint32

//x:linkname abigen_sync_atomic_and_int64 sync/atomic.AndInt64
extern function abigen_sync_atomic_and_int64(addr: &int64, mask: int64) -> int64

//x:linkname abigen_sync_atomic_and_uint64 sync/atomic.AndUint64
extern function abigen_sync_atomic_and_uint64(addr: &uint64, mask: uint64) -> uint64

//x:linkname abigen_sync_atomic_and_uintptr sync/atomic.AndUintptr
extern function abigen_sync_atomic_and_uintptr(addr: &uintptr, mask: uintptr) -> uintptr

//x:linkname abigen_sync_atomic_or_int32 sync/atomic.OrInt32
extern function abigen_sync_atomic_or_int32(addr: &int32, mask: int32) -> int32

//x:linkname abigen_sync_atomic_or_uint32 sync/atomic.OrUint32
extern function abigen_sync_atomic_or_uint32(addr: &uint32, mask: uint32) -> uint32

//x:linkname abigen_sync_atomic_or_int64 sync/atomic.OrInt64
extern function abigen_sync_atomic_or_int64(addr: &int64, mask: int64) -> int64

//x:linkname abigen_sync_atomic_or_uint64 sync/atomic.OrUint64
extern function abigen_sync_atomic_or_uint64(addr: &uint64, mask: uint64) -> uint64

//x:linkname abigen_sync_atomic_or_uintptr sync/atomic.OrUintptr
extern function abigen_sync_atomic_or_uintptr(addr: &uintptr, mask: uintptr) -> uintptr

//x:linkname abigen_sync_atomic_compare_and_swap_int32 sync/atomic.CompareAndSwapInt32
extern function abigen_sync_atomic_compare_and_swap_int32(addr: &int32, old: int32, new: int32) -> boolean

//x:linkname abigen_sync_atomic_compare_and_swap_int64 sync/atomic.CompareAndSwapInt64
extern function abigen_sync_atomic_compare_and_swap_int64(addr: &int64, old: int64, new: int64) -> boolean

//x:linkname abigen_sync_atomic_compare_and_swap_uint32 sync/atomic.CompareAndSwapUint32
extern function abigen_sync_atomic_compare_and_swap_uint32(addr: &uint32, old: uint32, new: uint32) -> boolean

//x:linkname abigen_sync_atomic_compare_and_swap_uint64 sync/atomic.CompareAndSwapUint64
extern function abigen_sync_atomic_compare_and_swap_uint64(addr: &uint64, old: uint64, new: uint64) -> boolean

//x:cgo_import_static __tsan_init
//x:cgo_import_static __tsan_fini
//x:cgo_import_static __tsan_proc_create
//x:cgo_import_static __tsan_proc_destroy
//x:cgo_import_static __tsan_map_shadow
//x:cgo_import_static __tsan_finalizer_goroutine
//x:cgo_import_static __tsan_go_start
//x:cgo_import_static __tsan_go_end
//x:cgo_import_static __tsan_malloc
//x:cgo_import_static __tsan_free
//x:cgo_import_static __tsan_acquire
//x:cgo_import_static __tsan_release
//x:cgo_import_static __tsan_release_acquire
//x:cgo_import_static __tsan_release_merge
//x:cgo_import_static __tsan_go_ignore_sync_begin
//x:cgo_import_static __tsan_go_ignore_sync_end
//x:cgo_import_static __tsan_report_count
//x:cgo_import_static __tsan_read
//x:cgo_import_static __tsan_read_pc
//x:cgo_import_static __tsan_read_range
//x:cgo_import_static __tsan_write
//x:cgo_import_static __tsan_write_pc
//x:cgo_import_static __tsan_write_range
//x:cgo_import_static __tsan_func_enter
//x:cgo_import_static __tsan_func_exit
//x:cgo_import_static __tsan_go_atomic32_load
//x:cgo_import_static __tsan_go_atomic64_load
//x:cgo_import_static __tsan_go_atomic32_store
//x:cgo_import_static __tsan_go_atomic64_store
//x:cgo_import_static __tsan_go_atomic32_exchange
//x:cgo_import_static __tsan_go_atomic64_exchange
//x:cgo_import_static __tsan_go_atomic32_fetch_add
//x:cgo_import_static __tsan_go_atomic64_fetch_add
//x:cgo_import_static __tsan_go_atomic32_fetch_and
//x:cgo_import_static __tsan_go_atomic64_fetch_and
//x:cgo_import_static __tsan_go_atomic32_fetch_or
//x:cgo_import_static __tsan_go_atomic64_fetch_or
//x:cgo_import_static __tsan_go_atomic32_compare_exchange
//x:cgo_import_static __tsan_go_atomic64_compare_exchange
