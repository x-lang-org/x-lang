// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_plan9.go
module runtime

import internal.abi
import internal.byteorder
import internal.runtime.atomic
import internal.stringslite
import unsafe

struct MOS {
    waitsemacount: uint32,
    notesig: &int8,
    errstr: &byte,
    ignore_hangup: boolean,
}

extern function dupfd(old: int32, new: int32) -> int32

extern function closefd(fd: int32) -> int32

//go:noescape
extern function open(name: &byte, mode: int32, perm: int32) -> int32

//go:noescape
extern function pread(fd: int32, buf: unsafe::Pointer, nbytes: int32, offset: int64) -> int32

//go:noescape
extern function pwrite(fd: int32, buf: unsafe::Pointer, nbytes: int32, offset: int64) -> int32

extern function seek(fd: int32, offset: int64, whence: int32) -> int64

//go:noescape
extern function exits(msg: &byte)

//go:noescape
extern function brk_(addr: unsafe::Pointer) -> int32

extern function sleep(ms: int32) -> int32

extern function rfork(flags: int32) -> int32

//go:noescape
extern function plan9_semacquire(addr: &uint32, block: int32) -> int32

//go:noescape
extern function plan9_tsemacquire(addr: &uint32, ms: int32) -> int32

//go:noescape
extern function plan9_semrelease(addr: &uint32, count: int32) -> int32

//go:noescape
extern function notify(fn: unsafe::Pointer) -> int32

extern function noted(mode: int32) -> int32

//go:noescape
extern function nsec(_: &int64) -> int64

//go:noescape
extern function sigtramp(ureg: unsafe::Pointer, note: unsafe::Pointer)

extern function setfpmasks()

//go:noescape
extern function tstart_plan9(newm: &M)

extern function errstr() -> string

type Plink = uintptr

function sigpanic() {
    let mutable gp = getg()
    if not canpanic() {
        throw("unexpected signal during runtime execution")
    }
    let note = gostringnocopy(gp.m.m_os.notesig as unsafe::Pointer as &byte)
    when gp.sig is {
        SIGRFAULT | SIGWFAULT => {
            let mutable i = index_no_float(note, "addr=")
            if i >= 0 {
                i += 5
            } else {
                {
                    i = index_no_float(note, "va=")
                    if i >= 0 {
                        i += 3
                    } else {
                        panicmem()
                    }
                }
            }
            let addr = note[i..]
            gp.sigcode1 = atolwhex(addr) as uintptr
            if gp.sigcode1 < 0x1000 {
                panicmem()
            }
            if gp.paniconfault {
                panicmem_addr(gp.sigcode1)
            }
            if in_user_arena_chunk(gp.sigcode1) {
                print("accessed data from freed user arena ", gp.sigcode1 as Hex, "\n")
            } else {
                print("unexpected fault address ", gp.sigcode1 as Hex, "\n")
            }
            throw("fault")
        }
        SIGTRAP => {
            if gp.paniconfault {
                panicmem()
            }
            throw(note)
        }
        SIGINTDIV => {
            panicdivide()
        }
        SIGFLOAT => {
            panicfloat()
        }
        _ => {
            panic(note as ErrorString)
        }
    }
}

//go:linkname index_no_float runtime.indexNoFloat
// index_no_float is bytealg.IndexString but safe to use in a note
// handler.
function index_no_float(s: string, t: string) -> integer {
    if t.length() == 0 {
        return 0
    }
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == t[0] and stringslite::has_prefix(s[i..], t) {
                return i
            }
            i += 1
        }
    }
    return -1
}

function atolwhex(mutable p: string) -> int64 {
    while stringslite::has_prefix(p, " ") or stringslite::has_prefix(p, "\t") {
        p = p[1..]
    }
    let mutable neg = false
    if stringslite::has_prefix(p, "-") or stringslite::has_prefix(p, "+") {
        neg = p[0] == '-'
        p = p[1..]
        while stringslite::has_prefix(p, " ") or stringslite::has_prefix(p, "\t") {
            p = p[1..]
        }
    }
    let mutable n: int64 = 0
    when {
        stringslite::has_prefix(p, "0x") | stringslite::has_prefix(p, "0X") => {
            p = p[2..]
            while p.length() > 0 {
                if '0' <= p[0] and p[0] <= '9' {
                    n = n * 16 + ((p[0] - '0') as int64)
                } else if 'a' <= p[0] and p[0] <= 'f' {
                    n = n * 16 + ((p[0] - 'a' + 10) as int64)
                } else if 'A' <= p[0] and p[0] <= 'F' {
                    n = n * 16 + ((p[0] - 'A' + 10) as int64)
                } else {
                    break
                }
                p = p[1..]
            }
        }
        stringslite::has_prefix(p, "0") => {
            while p.length() > 0 and '0' <= p[0] and p[0] <= '7' {
                n = n * 8 + ((p[0] - '0') as int64)
                p = p[1..]
            }
        }
        _ => {
            while p.length() > 0 and '0' <= p[0] and p[0] <= '9' {
                n = n * 10 + ((p[0] - '0') as int64)
                p = p[1..]
            }
        }
    }
    if neg {
        n = -n
    }
    return n
}

struct Sigset {}

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
    mp.m_os.notesig = mallocgc(ERRMAX, nil, true) as &int8
    mp.m_os.errstr = mallocgc(ERRMAX, nil, true) as &byte
}

function sigsave(p: &Sigset) {
}

function msigrestore(sigmask: Sigset) {
}

//go:linkname clear_signal_handlers runtime.clearSignalHandlers
//go:nosplit
//go:nowritebarrierrec
function clear_signal_handlers() {
}

function sigblock(exiting: boolean) {
}

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, cannot allocate memory.
function minit() {
    if atomic::load(&exiting) != 0 {
        exits(&emptystatus[0])
    }
    setfpmasks()
}

// Called from dropm to undo the effect of an minit.
function unminit() {
}

// Called from mexit, but not from dropm, to undo the effect of thread-owned
// resources in minit, semacreate, or elsewhere. Do not take locks after calling this.
// This always runs without a P, so //go:nowritebarrierrec is required.
//go:nowritebarrierrec
function mdestroy(mp: &M) {
}

let mutable sysstat = "/dev/sysstat\x00" as [byte]

//go:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    let mutable buf: [byte; 2048] = ([byte; 2048])::zero()
    let fd = open(&sysstat[0], OREAD | OCEXEC, 0)
    if fd < 0 {
        return 1
    }
    let mutable ncpu = 0 as int32
    loop {
        let n = read(fd, (&buf) as unsafe::Pointer, buf.length() as int32)
        if n <= 0 {
            break
        }
        {
            let mutable i = 0 as int32
            while i < n {
                if buf[i] == '\n' {
                    ncpu += 1
                }
                i += 1
            }
        }
    }
    closefd(fd)
    if ncpu == 0 {
        ncpu = 1
    }
    return ncpu
}

let mutable devswap = "/dev/swap\x00" as [byte]

let pagesize = " pagesize\n" as [byte]

//go:linkname get_page_size runtime.getPageSize
function get_page_size() -> uintptr {
    let mutable buf: [byte; 2048] = ([byte; 2048])::zero()
    let mutable pos: integer = 0
    let fd = open(&devswap[0], OREAD | OCEXEC, 0)
    if fd < 0 {
        return MIN_PHYS_PAGE_SIZE
    }
    while pos < buf.length() {
        let n = read(fd, (&buf[pos]) as unsafe::Pointer, (buf.length() - pos) as int32)
        if n <= 0 {
            break
        }
        pos += n as integer
    }
    closefd(fd)
    let text = buf[..<pos]
    let mutable bol = 0
    for (i, c) in text {
        if c == '\n' {
            bol = i + 1
        }
        if bytes_has_prefix(text[i..], pagesize) {
            return atoi(text[bol..]) as uintptr
        }
    }
    return MIN_PHYS_PAGE_SIZE
}

//go:linkname bytes_has_prefix runtime.bytesHasPrefix
function bytes_has_prefix(s: [byte], prefix: [byte]) -> boolean {
    if s.length() < prefix.length() {
        return false
    }
    for (i, p) in prefix {
        if s[i] != p {
            return false
        }
    }
    return true
}

let mutable pid = "#c/pid\x00" as [byte]

function getpid() -> uint64 {
    let mutable b: [byte; 20] = ([byte; 20])::zero()
    let fd = open(&pid[0], 0, 0)
    if fd >= 0 {
        read(fd, (&b) as unsafe::Pointer, b.length() as int32)
        closefd(fd)
    }
    let mutable c = b[..]
    while c[0] == ' ' or c[0] == '\t' {
        c = c[1..]
    }
    return atoi(c) as uint64
}

//go:linkname bintime_fd runtime.bintimeFD
let mutable bintime_fd: int32 = -1

//go:linkname bintime_dev runtime.bintimeDev
let mutable bintime_dev = "/dev/bintime\x00" as [byte]

//go:linkname random_dev runtime.randomDev
let random_dev = "/dev/random\x00" as [byte]

function osinit() {
    phys_page_size = get_page_size()
    init_bloc()
    num_cpu_startup = get_cpu_count()
    getg().m.procid = getpid()
    let fd = open(&bintime_dev[0], OREAD | OCEXEC, 0)
    if fd < 0 {
        fatal("cannot open /dev/bintime")
    }
    bintime_fd = fd
    if bintime_fd < 18 {
        if dupfd(bintime_fd, 18) < 0 {
            fatal("cannot dup /dev/bintime onto 18")
        }
        closefd(bintime_fd)
        bintime_fd = 18
    }
}

//go:nosplit
function crash() {
    notify(nil)
    *(nil as &integer) = 0
}

//go:linkname read_random runtime.readRandom
// Don't read from /dev/random, since this device can only
// return a few hundred bits a second and would slow creation
// of Go processes down significantly.
//go:nosplit
function read_random(r: [byte]) -> integer {
    return 0
}

function initsig(preinit: boolean) {
    if not preinit {
        notify(abi::func_pcabi0(sigtramp) as unsafe::Pointer)
    }
}

//go:nosplit
function osyield() {
    sleep(0)
}

//go:nosplit
function osyield_no_g() {
    osyield()
}

//go:nosplit
function usleep(µs: uint32) {
    let mutable ms = (µs / 1000) as int32
    if ms == 0 {
        ms = 1
    }
    sleep(ms)
}

//go:nosplit
function usleep_no_g(usec: uint32) {
    usleep(usec)
}

let goexits = "go: exit " as [byte]

let mutable emptystatus = "\x00" as [byte]

let mutable exiting: uint32

function goexitsall(status: &byte) {
    let buf: [byte; ERRMAX] = ([byte; 128])::zero()
    if not atomic::cas(&exiting, 0, 1) {
        return
    }
    getg().m.locks += 1
    let mutable n = buf[..].copy_from(goexits)
    n = buf[n..].copy_from(gostringnocopy(status))
    let pid = getpid()
    {
        let mutable mp = atomic::loadp((&allm) as unsafe::Pointer) as &M
        while mp != nil {
            if mp.procid != 0 and mp.procid != pid {
                postnote(mp.procid, buf[..])
            }
            mp = mp.alllink
        }
    }
    getg().m.locks -= 1
}

let procdir = "/proc/" as [byte]

let notefile = "/note\x00" as [byte]

function postnote(pid: uint64, mutable msg: [byte]) -> integer {
    let mutable buf: [byte; 128] = ([byte; 128])::zero()
    let tmp: [byte; 32] = ([byte; 32])::zero()
    let mutable n = buf[..].copy_from(procdir)
    n += buf[n..].copy_from(itoa(tmp[..], pid))
    buf[n..].copy_from(notefile)
    let fd = open(&buf[0], OWRITE, 0)
    if fd < 0 {
        return -1
    }
    let len = findnull(&msg[0])
    if write1(fd as uintptr, (&msg[0]) as unsafe::Pointer, len as int32) != len as int32 {
        closefd(fd)
        return -1
    }
    closefd(fd)
    return 0
}

//go:nosplit
function exit(e: int32) {
    let mutable status: [byte] = nil
    if e == 0 {
        status = emptystatus
    } else {
        let tmp: [byte; 32] = ([byte; 32])::zero()
        let sl = itoa(tmp[..<tmp.length() - 1], e as uint64)
        status = sl[..<sl.length() + 1]
    }
    goexitsall(&status[0])
    exits(&status[0])
}

// May run with m.p==nil, so write barriers are not allowed.
//go:nowritebarrier
function newosproc(mutable mp: &M) {
    if false {
        print("newosproc mp=", mp, " ostk=", &mp, "\n")
    }
    let pid = rfork(RFPROC | RFMEM | RFNOWAIT)
    if pid < 0 {
        throw("newosproc: rfork failed")
    }
    if pid == 0 {
        tstart_plan9(mp)
    }
}

//go:linkname exit_thread runtime.exitThread
function exit_thread(wait: &atomic::Uint32) {
    throw("exitThread")
}

//go:nosplit
function semacreate(mp: &M) {
}

//go:nosplit
function semasleep(ns: int64) -> integer {
    let mutable gp = getg()
    if ns >= 0 {
        let mutable ms = (ns / 1000000) as int32
        if ms == 0 {
            ms = 1
        }
        let ret = plan9_tsemacquire(&gp.m.m_os.waitsemacount, ms)
        if ret == 1 {
            return 0
        }
        return -1
    }
    while plan9_semacquire(&gp.m.m_os.waitsemacount, 1) < 0 {
    }
    return 0
}

//go:nosplit
function semawakeup(mutable mp: &M) {
    plan9_semrelease(&mp.m_os.waitsemacount, 1)
}

//go:nosplit
function read(fd: int32, buf: unsafe::Pointer, n: int32) -> int32 {
    return pread(fd, buf, n, -1)
}

//go:nosplit
function write1(fd: uintptr, buf: unsafe::Pointer, n: int32) -> int32 {
    return pwrite(fd as int32, buf, n, -1)
}

//go:linkname badsignal runtime._badsignal
let mutable badsignal = "runtime: signal received on thread not created by Go.\n" as [byte]

// This runs on a foreign stack, without an m or a g. No stack split.
//go:nosplit
function badsignal2() {
    pwrite(2, (&badsignal[0]) as unsafe::Pointer, badsignal.length() as int32, -1)
    exits(&badsignal[0])
}

function raisebadsignal(sig: uint32) {
    badsignal2()
}

//go:linkname atoi runtime._atoi
function atoi(mutable b: [byte]) -> integer {
    let mutable n = 0
    while b.length() > 0 and '0' <= b[0] and b[0] <= '9' {
        n = n * 10 + (b[0] as integer) - '0'
        b = b[1..]
    }
    return n
}

function signame(sig: uint32) -> string {
    if sig >= sigtable.length() as uint32 {
        return ""
    }
    return sigtable[sig].name
}

const PREEMPT_M_SUPPORTED = false

//go:linkname preempt_m runtime.preemptM
function preempt_m(mp: &M) {
}

//go:nosplit
function readtime(t: &uint64, min: integer, n: integer) -> integer {
    if bintime_fd < 0 {
        fatal("/dev/bintime not opened")
    }
    const UINT64SIZE = 8
    let r = pread(bintime_fd, t as unsafe::Pointer, (n * UINT64SIZE) as int32, 0)
    if r as integer < min * UINT64SIZE {
        fatal("cannot read /dev/bintime")
    }
    return (r as integer) / UINT64SIZE
}

// timesplit returns u/1e9, u%1e9
extern function timesplit(u: uint64) -> (int64, int32)

function frombe(mutable u: uint64) -> uint64 {
    let b = (&u) as unsafe::Pointer as &[byte; 8]
    return byteorder::be_uint64(b[..])
}

//go:nosplit
function nanotime1() -> int64 {
    let mutable t: [uint64; 4] = ([uint64; 4])::zero()
    if readtime(&t[0], 1, 4) == 4 {
        return frombe(t[3]) as int64
    }
    return frombe(t[0]) as int64
}

//go:nosplit
function walltime() -> (int64, int32) {
    let mutable t: [uint64; 1] = ([uint64; 1])::zero()
    readtime(&t[0], 1, 1)
    return timesplit(frombe(t[0]))
}

//go:nowritebarrierrec
//go:nosplit
function libpreinit() {
}

//go:nowritebarrierrec
//go:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    throw("bad newosproc0")
}
