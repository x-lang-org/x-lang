// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Implementation of runtime/debug.WriteHeapDump. Writes all
// objects in the heap plus additional info (roots, threads,
// finalizers, etc.) to a file.
// The format of the dumped file is described at
// https://golang.org/s/go15heapdump.

// Translated from go1.27.5 src/runtime/heapdump.go
module runtime

import internal.abi
import internal.goarch
import internal.runtime.gc
import unsafe

//go:linkname runtime_debug_WriteHeapDump runtime/debug.WriteHeapDump
function runtime_debug_write_heap_dump(fd: uintptr) {
    let stw = stop_the_world(STW_WRITE_HEAP_DUMP)
    let mutable m = MemStats {}
    systemstack(function() {
        readmemstats_m(&m)
        writeheapdump_m(fd, &m)
    })
    start_the_world(stw)
}

const FIELD_KIND_EOL = 0

const FIELD_KIND_PTR = 1

const FIELD_KIND_IFACE = 2

const FIELD_KIND_EFACE = 3

const TAG_EOF = 0

const TAG_OBJECT = 1

const TAG_OTHER_ROOT = 2

const TAG_TYPE = 3

const TAG_GOROUTINE = 4

const TAG_STACK_FRAME = 5

const TAG_PARAMS = 6

const TAG_FINALIZER = 7

const TAG_ITAB = 8

const TAG_OS_THREAD = 9

const TAG_MEM_STATS = 10

const TAG_QUEUED_FINALIZER = 11

const TAG_DATA = 12

const TAG_BSS = 13

const TAG_DEFER = 14

const TAG_PANIC = 15

const TAG_MEM_PROF = 16

const TAG_ALLOC_SAMPLE = 17

let mutable dumpfd: uintptr = 0

let mutable tmpbuf: [byte] = nil

// buffer of pending write data
const BUF_SIZE = 4096

let mutable buf: [byte; 4096] = ([byte; 4096])::zero()

let mutable nbuf: uintptr = 0

function dwrite(data: unsafe::Pointer, len: uintptr) {
    if len == 0 {
        return
    }
    if nbuf + len <= BUF_SIZE {
        buf[nbuf..].copy_from((data as &[byte; 4096])[..<len])
        nbuf += len
        return
    }
    write(dumpfd, (&buf) as unsafe::Pointer, nbuf as int32)
    if len >= BUF_SIZE {
        write(dumpfd, data, len as int32)
        nbuf = 0
    } else {
        buf[..].copy_from((data as &[byte; 4096])[..<len])
        nbuf = len
    }
}

function dwritebyte(mutable b: byte) {
    dwrite((&b) as unsafe::Pointer, 1)
}

function flush() {
    write(dumpfd, (&buf) as unsafe::Pointer, nbuf as int32)
    nbuf = 0
}

const TYPE_CACHE_BUCKETS = 256

const TYPE_CACHE_ASSOC = 4

struct TypeCacheBucket {
    t: [&Type; 4],
}

let mutable typecache: [TypeCacheBucket; 256] = ([TypeCacheBucket; 256])::zero()

// dump a uint64 in a varint format parseable by encoding/binary.
function dumpint(mutable v: uint64) {
    let mutable buf: [byte; 10] = ([byte; 10])::zero()
    let mutable n: integer = 0
    while v >= 0x80 {
        buf[n] = (v | 0x80) as byte
        n += 1
        v >>= 7
    }
    buf[n] = v as byte
    n += 1
    dwrite((&buf) as unsafe::Pointer, n as uintptr)
}

function dumpbool(b: boolean) {
    if b {
        dumpint(1)
    } else {
        dumpint(0)
    }
}

// dump varint uint64 length followed by memory contents.
function dumpmemrange(data: unsafe::Pointer, len: uintptr) {
    dumpint(len as uint64)
    dwrite(data, len)
}

function dumpslice(mutable b: [byte]) {
    dumpint(b.length() as uint64)
    if b.length() > 0 {
        dwrite((&b[0]) as unsafe::Pointer, b.length() as uintptr)
    }
}

function dumpstr(s: string) {
    dumpmemrange(unsafe::string_data(s) as unsafe::Pointer, s.length() as uintptr)
}

// dump information for a type.
function dumptype(mutable t: &Type) {
    if t == nil {
        return
    }
    let mutable b = &typecache[t.hash & (TYPE_CACHE_BUCKETS - 1)]
    if t == b.t[0] {
        return
    }
    {
        let mutable i = 1
        while i < TYPE_CACHE_ASSOC {
            if t == b.t[i] {
                {
                    let mutable j = i
                    while j > 0 {
                        b.t[j] = b.t[j - 1]
                        j -= 1
                    }
                }
                b.t[0] = t
                return
            }
            i += 1
        }
    }
    {
        let mutable j = TYPE_CACHE_ASSOC - 1
        while j > 0 {
            b.t[j] = b.t[j - 1]
            j -= 1
        }
    }
    b.t[0] = t
    dumpint(TAG_TYPE)
    dumpint(t as unsafe::Pointer as uintptr as uint64)
    dumpint(t.size_ as uint64)
    let rt = to_r_type(t)
    {
        let x = t.uncommon()
        if x == nil or rt.name_off(x.pkg_path).name() == "" {
            dumpstr(rt.string())
        } else {
            let pkgpath = rt.name_off(x.pkg_path).name()
            let name = rt.name()
            dumpint(((pkgpath.length() as uintptr) + 1 + (name.length() as uintptr)) as uint64)
            dwrite(unsafe::string_data(pkgpath) as unsafe::Pointer, pkgpath.length() as uintptr)
            dwritebyte('.')
            dwrite(unsafe::string_data(name) as unsafe::Pointer, name.length() as uintptr)
        }
    }
    dumpbool(not t.is_direct_iface() or t.pointers())
}

// dump an object.
function dumpobj(obj: unsafe::Pointer, size: uintptr, bv: Bitvector) {
    dumpint(TAG_OBJECT)
    dumpint(obj as uintptr as uint64)
    dumpmemrange(obj, size)
    dumpfields(bv)
}

function dumpotherroot(description: string, to: unsafe::Pointer) {
    dumpint(TAG_OTHER_ROOT)
    dumpstr(description)
    dumpint(to as uintptr as uint64)
}

function dumpfinalizer(obj: unsafe::Pointer, fn: &Funcval, fint: &Type, ot: &Ptrtype) {
    dumpint(TAG_FINALIZER)
    dumpint(obj as uintptr as uint64)
    dumpint(fn as unsafe::Pointer as uintptr as uint64)
    dumpint(fn.fn as unsafe::Pointer as uintptr as uint64)
    dumpint(fint as unsafe::Pointer as uintptr as uint64)
    dumpint(ot as unsafe::Pointer as uintptr as uint64)
}

struct ChildInfo {
    argoff: uintptr,
    arglen: uintptr,
    args: Bitvector,
    sp: &uint8,
    depth: uintptr,
}

// dump kinds & offsets of interesting fields in bv.
function dumpbv(mutable cbv: &Bitvector, offset: uintptr) {
    {
        let mutable i = 0 as uintptr
        while i < cbv.n as uintptr {
            if cbv.ptrbit(i) == 1 {
                dumpint(FIELD_KIND_PTR)
                dumpint((offset + i * goarch::PTR_SIZE) as uint64)
            }
            i += 1
        }
    }
}

function dumpframe(mutable s: &Stkframe, mutable child: &ChildInfo) {
    let f = s.fn
    let mutable pc = s.pc
    let mutable pcdata = (-1) as int32
    if pc != f.entry() {
        pc -= 1
        pcdata = pcdatavalue(f, abi::PCDATA_STACK_MAP_INDEX, pc)
    }
    if pcdata == -1 {
        pcdata = 0
    }
    let mutable stkmap = funcdata(f, abi::FUNCDATA_LOCALS_POINTER_MAPS) as &Stackmap
    let mutable bv = Bitvector {}
    if stkmap != nil and stkmap.n > 0 {
        bv = stackmapdata(stkmap, pcdata)
    } else {
        bv.n = -1
    }
    dumpint(TAG_STACK_FRAME)
    dumpint(s.sp as uint64)
    dumpint(child.depth as uint64)
    dumpint(child.sp as unsafe::Pointer as uintptr as uint64)
    dumpmemrange(s.sp as unsafe::Pointer, s.fp - s.sp)
    dumpint(f.entry() as uint64)
    dumpint(s.pc as uint64)
    dumpint(s.continpc as uint64)
    let mutable name = funcname(f)
    if name == "" {
        name = "unknown function"
    }
    dumpstr(name)
    if child.args.n >= 0 {
        dumpbv(&child.args, child.argoff)
    } else {
        {
            let mutable off = child.argoff
            while off < child.argoff + child.arglen {
                dumpint(FIELD_KIND_PTR)
                dumpint(off as uint64)
                off += goarch::PTR_SIZE
            }
        }
    }
    if stkmap == nil {
        {
            let mutable off = child.arglen
            while off < s.varp - s.sp {
                dumpint(FIELD_KIND_PTR)
                dumpint(off as uint64)
                off += goarch::PTR_SIZE
            }
        }
    } else if stkmap.n < 0 {
        let size = (-stkmap.n) as uintptr
        {
            let mutable off = s.varp - size - s.sp
            while off < s.varp - s.sp {
                dumpint(FIELD_KIND_PTR)
                dumpint(off as uint64)
                off += goarch::PTR_SIZE
            }
        }
    } else if stkmap.n > 0 {
        dumpbv(&bv, s.varp - (bv.n as uintptr) * goarch::PTR_SIZE - s.sp)
    }
    dumpint(FIELD_KIND_EOL)
    child.argoff = s.argp - s.fp
    child.arglen = s.arg_bytes()
    child.sp = s.sp as unsafe::Pointer as &uint8
    child.depth += 1
    stkmap = funcdata(f, abi::FUNCDATA_ARGS_POINTER_MAPS) as &Stackmap
    if stkmap != nil {
        child.args = stackmapdata(stkmap, pcdata)
    } else {
        child.args.n = -1
    }
    return
}

function dumpgoroutine(gp: &G) {
    let mutable sp: uintptr = 0
    let mutable pc: uintptr = 0
    let mutable lr: uintptr = 0
    if gp.syscallsp != 0 {
        sp = gp.syscallsp
        pc = gp.syscallpc
        lr = 0
    } else {
        sp = gp.sched.sp
        pc = gp.sched.pc
        lr = gp.sched.lr
    }
    dumpint(TAG_GOROUTINE)
    dumpint(gp as unsafe::Pointer as uintptr as uint64)
    dumpint(sp as uint64)
    dumpint(gp.goid)
    dumpint(gp.gopc as uint64)
    dumpint(readgstatus(gp) as uint64)
    dumpbool(is_system_goroutine(gp, false))
    dumpbool(false)
    dumpint(gp.waitsince as uint64)
    dumpstr(gp.waitreason.string())
    dumpint(gp.sched.ctxt as uintptr as uint64)
    dumpint(gp.m as unsafe::Pointer as uintptr as uint64)
    dumpint(gp.defer as unsafe::Pointer as uintptr as uint64)
    dumpint(gp.panic as unsafe::Pointer as uintptr as uint64)
    let mutable child = ChildInfo {}
    child.args.n = -1
    child.arglen = 0
    child.sp = nil
    child.depth = 0
    let mutable u = Unwinder {}
    {
        u.init_at(pc, sp, lr, gp, 0)
        while u.valid() {
            dumpframe(&u.frame, &child)
            u.next()
        }
    }
    {
        let mutable d = gp.defer
        while d != nil {
            dumpint(TAG_DEFER)
            dumpint(d as unsafe::Pointer as uintptr as uint64)
            dumpint(gp as unsafe::Pointer as uintptr as uint64)
            dumpint(d.sp as uint64)
            dumpint(d.pc as uint64)
            let fn = *((&d.fn) as unsafe::Pointer as &&Funcval)
            dumpint(fn as unsafe::Pointer as uintptr as uint64)
            if d.fn == nil {
                dumpint(0 as uint64)
            } else {
                dumpint(fn.fn as unsafe::Pointer as uintptr as uint64)
            }
            dumpint(d.link as unsafe::Pointer as uintptr as uint64)
            d = d.link
        }
    }
    {
        let mutable p = gp.panic
        while p != nil {
            dumpint(TAG_PANIC)
            dumpint(p as unsafe::Pointer as uintptr as uint64)
            dumpint(gp as unsafe::Pointer as uintptr as uint64)
            let eface = eface_of(&p.arg)
            dumpint(eface.type as unsafe::Pointer as uintptr as uint64)
            dumpint(eface.data as uintptr as uint64)
            dumpint(0)
            dumpint(p.link as unsafe::Pointer as uintptr as uint64)
            p = p.link
        }
    }
}

function dumpgs() {
    assert_world_stopped()
    for_each_g(function(gp: &G) {
        let status = readgstatus(gp)
        when status is {
            GRUNNING => {
                if gp.syscallsp != 0 {
                    dumpgoroutine(gp)
                }
                {
                    print("runtime: unexpected G.status ", status as Hex, "\n")
                    throw("dumpgs in STW - bad status")
                }
            }
            GDEAD | GDEADEXTRA => {
            }
            GRUNNABLE | GSYSCALL | GWAITING => {
                dumpgoroutine(gp)
            }
            _ => {
                print("runtime: unexpected G.status ", status as Hex, "\n")
                throw("dumpgs in STW - bad status")
            }
        }
    })
}

function finq_callback(fn: &Funcval, obj: unsafe::Pointer, nret: uintptr, fint: &Type, ot: &Ptrtype) {
    dumpint(TAG_QUEUED_FINALIZER)
    dumpint(obj as uintptr as uint64)
    dumpint(fn as unsafe::Pointer as uintptr as uint64)
    dumpint(fn.fn as unsafe::Pointer as uintptr as uint64)
    dumpint(fint as unsafe::Pointer as uintptr as uint64)
    dumpint(ot as unsafe::Pointer as uintptr as uint64)
}

function dumproots() {
    assert_world_stopped()
    dumpint(TAG_DATA)
    dumpint(firstmoduledata.data as uint64)
    dumpmemrange(firstmoduledata.data as unsafe::Pointer, firstmoduledata.edata - firstmoduledata.data)
    dumpfields(firstmoduledata.gcdatamask)
    dumpint(TAG_BSS)
    dumpint(firstmoduledata.bss as uint64)
    dumpmemrange(firstmoduledata.bss as unsafe::Pointer, firstmoduledata.ebss - firstmoduledata.bss)
    dumpfields(firstmoduledata.gcbssmask)
    for s in mheap_.allspans {
        if s.state.get() == M_SPAN_IN_USE {
            {
                let mutable sp = s.specials
                while sp != nil {
                    if sp.kind != KIND_SPECIAL_FINALIZER {
                        sp = sp.next
                        continue
                    }
                    let spf = sp as unsafe::Pointer as &Specialfinalizer
                    let p = (s.base() + spf.special.offset) as unsafe::Pointer
                    dumpfinalizer(p, spf.fn, spf.fint, spf.ot)
                    sp = sp.next
                }
            }
        }
    }
    iterate_finq(finq_callback)
}

// Bit vector of free marks.
// Needs to be as big as the largest number of objects per span.
let mutable freemark: [boolean; 1024] = ([boolean; 1024])::zero()

function dumpobjs() {
    assert_world_stopped()
    for s in mheap_.allspans {
        if s.state.get() != M_SPAN_IN_USE {
            continue
        }
        let mutable p = s.base()
        let size = s.elemsize
        let n = (s.npages << gc::PAGE_SHIFT) / size
        if n > freemark.length() as uintptr {
            throw("freemark array doesn't have enough entries")
        }
        {
            let mutable free_index = 0 as uint16
            while free_index < s.nelems {
                if s.is_free(free_index as uintptr) {
                    freemark[free_index] = true
                }
                free_index += 1
            }
        }
        {
            let mutable j = 0 as uintptr
            while j < n {
                if freemark[j] {
                    freemark[j] = false
                    (j, p) = (j + 1, p + size)
                    continue
                }
                dumpobj(p as unsafe::Pointer, size, makeheapobjbv(p, size))
                (j, p) = (j + 1, p + size)
            }
        }
    }
}

function dumpparams() {
    dumpint(TAG_PARAMS)
    let mutable x = 1 as uintptr
    if *((&x) as unsafe::Pointer as &byte) == 1 {
        dumpbool(false)
    } else {
        dumpbool(true)
    }
    dumpint(goarch::PTR_SIZE)
    let mutable arena_start: uintptr = 0
    let mutable arena_end: uintptr = 0
    for i1 in 0..<mheap_.arenas.length() {
        if mheap_.arenas[i1] == nil {
            continue
        }
        for (i, ha) in mheap_.arenas[i1] {
            if ha == nil {
                continue
            }
            let base = arena_base(((i1 as ArenaIdx) << ARENA_L1_SHIFT) | (i as ArenaIdx))
            if arena_start == 0 or base < arena_start {
                arena_start = base
            }
            if base + HEAP_ARENA_BYTES > arena_end {
                arena_end = base + HEAP_ARENA_BYTES
            }
        }
    }
    dumpint(arena_start as uint64)
    dumpint(arena_end as uint64)
    dumpstr(goarch::GOARCH)
    dumpstr(build_version)
    dumpint(num_cpu_startup as uint64)
}

function itab_callback(tab: &Itab) {
    let t = tab.type
    dumptype(t)
    dumpint(TAG_ITAB)
    dumpint(tab as unsafe::Pointer as uintptr as uint64)
    dumpint(t as unsafe::Pointer as uintptr as uint64)
}

function dumpitabs() {
    iterate_itabs(itab_callback)
}

function dumpms() {
    {
        let mutable mp = allm
        while mp != nil {
            dumpint(TAG_OS_THREAD)
            dumpint(mp as unsafe::Pointer as uintptr as uint64)
            dumpint(mp.id as uint64)
            dumpint(mp.procid)
            mp = mp.alllink
        }
    }
}

//go:systemstack
function dumpmemstats(m: &MemStats) {
    assert_world_stopped()
    dumpint(TAG_MEM_STATS)
    dumpint(m.alloc)
    dumpint(m.total_alloc)
    dumpint(m.sys)
    dumpint(m.lookups)
    dumpint(m.mallocs)
    dumpint(m.frees)
    dumpint(m.heap_alloc)
    dumpint(m.heap_sys)
    dumpint(m.heap_idle)
    dumpint(m.heap_inuse)
    dumpint(m.heap_released)
    dumpint(m.heap_objects)
    dumpint(m.stack_inuse)
    dumpint(m.stack_sys)
    dumpint(m.m_span_inuse)
    dumpint(m.m_span_sys)
    dumpint(m.m_cache_inuse)
    dumpint(m.m_cache_sys)
    dumpint(m.buck_hash_sys)
    dumpint(m.gc_sys)
    dumpint(m.other_sys)
    dumpint(m.next_gc)
    dumpint(m.last_gc)
    dumpint(m.pause_total_ns)
    {
        let mutable i = 0
        while i < 256 {
            dumpint(m.pause_ns[i])
            i += 1
        }
    }
    dumpint(m.num_gc as uint64)
}

function dumpmemprof_callback(b: &Bucket, nstk: uintptr, pstk: &uintptr, size: uintptr, allocs: uintptr, frees: uintptr) {
    let stk = pstk as unsafe::Pointer as &[uintptr; 100000]
    dumpint(TAG_MEM_PROF)
    dumpint(b as unsafe::Pointer as uintptr as uint64)
    dumpint(size as uint64)
    dumpint(nstk as uint64)
    {
        let mutable i = 0 as uintptr
        while i < nstk {
            let mutable pc = stk[i]
            let f = findfunc(pc)
            if not f.valid() {
                let mutable buf: [byte; 64] = ([byte; 64])::zero()
                let mutable n = buf.length()
                n -= 1
                buf[n] = ')'
                if pc == 0 {
                    n -= 1
                    buf[n] = '0'
                } else {
                    while pc > 0 {
                        n -= 1
                        buf[n] = "0123456789abcdef"[pc & 15]
                        pc >>= 4
                    }
                }
                n -= 1
                buf[n] = 'x'
                n -= 1
                buf[n] = '0'
                n -= 1
                buf[n] = '('
                dumpslice(buf[n..])
                dumpstr("?")
                dumpint(0)
            } else {
                dumpstr(funcname(f))
                if i > 0 and pc > f.entry() {
                    pc -= 1
                }
                let (file, line) = funcline(f, pc)
                dumpstr(file)
                dumpint(line as uint64)
            }
            i += 1
        }
    }
    dumpint(allocs as uint64)
    dumpint(frees as uint64)
}

function dumpmemprof() {
    assert_world_stopped()
    iterate_memprof(dumpmemprof_callback)
    for s in mheap_.allspans {
        if s.state.get() != M_SPAN_IN_USE {
            continue
        }
        {
            let mutable sp = s.specials
            while sp != nil {
                if sp.kind != KIND_SPECIAL_PROFILE {
                    sp = sp.next
                    continue
                }
                let spp = sp as unsafe::Pointer as &Specialprofile
                let p = s.base() + spp.special.offset
                dumpint(TAG_ALLOC_SAMPLE)
                dumpint(p as uint64)
                dumpint(spp.b as unsafe::Pointer as uintptr as uint64)
                sp = sp.next
            }
        }
    }
}

let mutable dumphdr = "go1.7 heap dump\n" as [byte]

function mdump(m: &MemStats) {
    assert_world_stopped()
    for s in mheap_.allspans {
        if s.state.get() == M_SPAN_IN_USE {
            s.ensure_swept()
        }
    }
    memclr_no_heap_pointers((&typecache) as unsafe::Pointer, unsafe::sizeof(typecache))
    dwrite((&dumphdr[0]) as unsafe::Pointer, dumphdr.length() as uintptr)
    dumpparams()
    dumpitabs()
    dumpobjs()
    dumpgs()
    dumpms()
    dumproots()
    dumpmemstats(m)
    dumpmemprof()
    dumpint(TAG_EOF)
    flush()
}

function writeheapdump_m(fd: uintptr, m: &MemStats) {
    assert_world_stopped()
    let gp = getg()
    cas_g_to_waiting(gp.m.curg, GRUNNING, WAIT_REASON_DUMPING_HEAP)
    dumpfd = fd
    mdump(m)
    dumpfd = 0
    if tmpbuf != nil {
        sys_free((&tmpbuf[0]) as unsafe::Pointer, tmpbuf.length() as uintptr, &memstats.other_sys)
        tmpbuf = nil
    }
    casgstatus(gp.m.curg, GWAITING, GRUNNING)
}

// dumpint() the kind & offset of each field in an object.
function dumpfields(mutable bv: Bitvector) {
    dumpbv(&bv, 0)
    dumpint(FIELD_KIND_EOL)
}

function makeheapobjbv(p: uintptr, size: uintptr) -> Bitvector {
    let nptr = size / goarch::PTR_SIZE
    if tmpbuf.length() as uintptr < nptr / 8 + 1 {
        if tmpbuf != nil {
            sys_free((&tmpbuf[0]) as unsafe::Pointer, tmpbuf.length() as uintptr, &memstats.other_sys)
        }
        let n = nptr / 8 + 1
        let p = sys_alloc(n, &memstats.other_sys, "heapdump")
        if p == nil {
            throw("heapdump: out of memory")
        }
        tmpbuf = (p as &[byte; 1073741824])[..<n]
    }
    tmpbuf[..<nptr / 8 + 1].clear()
    let mutable s = span_of(p)
    let mutable tp = s.type_pointers_of(p, size)
    loop {
        let mutable addr: uintptr = 0
        {
            (tp, addr) = tp.next(p + size)
            if addr == 0 {
                break
            }
        }
        let i = (addr - p) / goarch::PTR_SIZE
        tmpbuf[i / 8] |= 1 << (i % 8)
    }
    return Bitvector { n: nptr as int32, bytedata: &tmpbuf[0] }
}
