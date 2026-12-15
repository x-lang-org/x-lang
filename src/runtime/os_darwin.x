// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os_darwin.x
module runtime

import internal.abi
import internal.stringslite
import unsafe

struct MOS {
    initialized: boolean,
    mutex: Pthreadmutex,
    cond: Pthreadcond,
    count: integer,
}

function unimplemented(name: string) {
    println(name, "not implemented")
    *(1231 as uintptr as unsafe::Pointer as &integer) = 1231
}

//x:nosplit
function semacreate(mutable mp: &M_inner) {
    if mp.m_os.initialized {
        return
    }
    mp.m_os.initialized = true
    {
        let err = pthread_mutex_init(&mp.m_os.mutex, nil)
        if err != 0 {
            throw("pthread_mutex_init")
        }
    }
    {
        let err = pthread_cond_init(&mp.m_os.cond, nil)
        if err != 0 {
            throw("pthread_cond_init")
        }
    }
}

//x:nosplit
function semasleep(ns: int64) -> int32 {
    let mutable start: int64 = 0
    if ns >= 0 {
        start = nanotime_inner()
    }
    let g = getg_inner()
    let mutable mp = g.m
    if g == mp.gsignal {
        throw("semasleep on Darwin signal stack")
    }
    pthread_mutex_lock(&mp.m_os.mutex)
    loop {
        if mp.m_os.count > 0 {
            mp.m_os.count -= 1
            pthread_mutex_unlock(&mp.m_os.mutex)
            return 0
        }
        if ns >= 0 {
            let spent = nanotime_inner() - start
            if spent >= ns {
                pthread_mutex_unlock(&mp.m_os.mutex)
                return -1
            }
            let mutable t = Timespec {}
            t.set_nsec(ns - spent)
            let err = pthread_cond_timedwait_relative_np(&mp.m_os.cond, &mp.m_os.mutex, &t)
            if err == ETIMEDOUT {
                pthread_mutex_unlock(&mp.m_os.mutex)
                return -1
            }
        } else {
            pthread_cond_wait(&mp.m_os.cond, &mp.m_os.mutex)
        }
    }
}

//x:nosplit
function semawakeup(mutable mp: &M_inner) {
    {
        let g = getg_inner()
        if g == g.m.gsignal {
            throw("semawakeup on Darwin signal stack")
        }
    }
    pthread_mutex_lock(&mp.m_os.mutex)
    mp.m_os.count += 1
    if mp.m_os.count > 0 {
        pthread_cond_signal(&mp.m_os.cond)
    }
    pthread_mutex_unlock(&mp.m_os.mutex)
}

//x:linkname sig_note_read runtime.sigNoteRead
// The read and write file descriptors used by the sigNote functions.
let mutable sig_note_read: int32

//x:linkname sig_note_write runtime.sigNoteWrite
let mutable sig_note_write: int32

//x:linkname sig_note_setup runtime.sigNoteSetup
// sig_note_setup initializes a single, there-can-only-be-one, async-signal-safe note.
// The current implementation of notes on Darwin is not async-signal-safe,
// because the functions pthread_mutex_lock, pthread_cond_signal, and
// pthread_mutex_unlock, called by semawakeup, are not async-signal-safe.
// There is only one case where we need to wake up a note from a signal
// handler: the sigsend function. The signal handler code does not require
// all the features of notes: it does not need to do a timed wait.
// This is a separate implementation of notes, based on a pipe, that does
// not support timed waits but is async-signal-safe.
function sig_note_setup(_: &Note) {
    if sig_note_read != 0 or sig_note_write != 0 {
        throw("duplicate sigNoteSetup")
    }
    let mutable errno: int32 = 0
    (sig_note_read, sig_note_write, errno) = pipe_inner()
    if errno != 0 {
        throw("pipe failed")
    }
    closeonexec_inner(sig_note_read)
    closeonexec_inner(sig_note_write)
    set_nonblock_inner(sig_note_write)
}

//x:linkname sig_note_wakeup runtime.sigNoteWakeup
// sig_note_wakeup wakes up a thread sleeping on a note created by sigNoteSetup.
function sig_note_wakeup(_: &Note) {
    let mutable b: byte = 0
    write_inner(sig_note_write as uintptr, (&b) as unsafe::Pointer, 1)
}

//x:linkname sig_note_sleep runtime.sigNoteSleep
// sig_note_sleep waits for a note created by sigNoteSetup to be woken.
function sig_note_sleep(_: &Note) {
    loop {
        let mutable b: byte = 0
        entersyscallblock()
        let n = read_inner(sig_note_read, (&b) as unsafe::Pointer, 1)
        exitsyscall_inner()
        if n != -EINTR {
            return
        }
    }
}

// BSD interface for threading.
function osinit() {
    num_cpu_startup = get_cpu_count()
    phys_page_size_inner = get_page_size()
    osinit_hack()
    init_working_dir()
}

//x:linkname sysctlbyname_int32 runtime.sysctlbynameInt32
function sysctlbyname_int32(mutable name: [byte]) -> (int32, int32) {
    let mutable out = 0 as int32
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctlbyname(&name[0], (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    return (ret, out)
}

//x:linkname sysctlbyname_bytes runtime.sysctlbynameBytes
function sysctlbyname_bytes(mutable name: [byte], mutable out: [byte]) -> int32 {
    let mutable nout = out.length() as uintptr
    let ret = sysctlbyname(&name[0], &out[0], &nout, nil, 0)
    return ret
}

//x:linkname internal_cpu_sysctlbyname_int32 internal/cpu.sysctlbynameInt32
function internal_cpu_sysctlbyname_int32(name: [byte]) -> (int32, int32) {
    return sysctlbyname_int32(name)
}

//x:linkname internal_cpu_sysctlbyname_bytes internal/cpu.sysctlbynameBytes
function internal_cpu_sysctlbyname_bytes(name: [byte], out: [byte]) -> int32 {
    return sysctlbyname_bytes(name, out)
}

const CTL_HW = 6

const HW_NCPU = 3

const HW_PAGESIZE = 7

//x:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    let mutable mib = ([uint32; 2]) { CTL_HW, HW_NCPU }
    let mutable out = 0 as uint32
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctl(&mib[0], 2, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    if ret >= 0 and out as int32 > 0 {
        return out as int32
    }
    return 1
}

//x:linkname get_page_size runtime.getPageSize
function get_page_size() -> uintptr {
    let mutable mib = ([uint32; 2]) { CTL_HW, HW_PAGESIZE }
    let mutable out = 0 as uint32
    let mutable nout = unsafe::sizeof(out)
    let ret = sysctl(&mib[0], 2, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
    if ret >= 0 and out as int32 > 0 {
        return out as uintptr
    }
    return 0
}

//x:linkname read_random runtime.readRandom
//x:nosplit
function read_random(mutable r: [byte]) -> integer {
    arc4random_buf((&r[0]) as unsafe::Pointer, r.length() as int32)
    return r.length()
}

function goenvs() {
    goenvs_unix()
}

// May run with m.p==nil, so write barriers are not allowed.
//x:nowritebarrierrec
function newosproc(mutable mp: &M_inner) {
    let stk = mp.g0.stack.hi as unsafe::Pointer
    if false {
        print("newosproc stk=", stk, " m=", mp, " g=", mp.g0, " id=", mp.id, " ostk=", &mp, "\n")
    }
    let mutable attr = Pthreadattr {}
    let mutable err: int32 = 0
    err = pthread_attr_init(&attr)
    if err != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    let mutable stacksize: uintptr = 0
    if pthread_attr_getstacksize(&attr, &stacksize) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    mp.g0.stack.hi = stacksize
    if pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    let mutable oset: Sigset = 0
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    err = retry_on_eagain(function() -> int32 {
        return pthread_create(&attr, abi::func_pcabi0(mstart_stub), mp as unsafe::Pointer)
    })
    sigprocmask(SIG_SETMASK, &oset, nil)
    if err != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
}

// glue code to call mstart from pthread_create.
extern function mstart_stub()

// newosproc0 is a version of newosproc that can be called before the runtime
// is initialized.
// This function is not safe to use after initialization as it does not pass an M as fnarg.
//x:nosplit
function newosproc0(mutable stacksize: uintptr, fn: unsafe::Pointer) {
    let mutable attr = Pthreadattr {}
    let mutable err: int32 = 0
    err = pthread_attr_init(&attr)
    if err != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    if pthread_attr_getstacksize(&attr, &stacksize) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    g0.stack.hi = stacksize
    memstats.stacks_sys.add(stacksize as int64)
    if pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
    let mutable oset: Sigset = 0
    sigprocmask(SIG_SETMASK, &sigset_all, &oset)
    err = pthread_create(&attr, fn as uintptr, nil)
    sigprocmask(SIG_SETMASK, &oset, nil)
    if err != 0 {
        write_err_str(FAILTHREADCREATE)
        exit(1)
    }
}

// Called to do synchronous initialization of Go code built with
// -buildmode=c-archive or -buildmode=c-shared.
// None of the Go runtime is initialized.
//x:nosplit
//x:nowritebarrierrec
function libpreinit() {
    initsig(true)
}

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M_inner) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
    if GOOS == "darwin" and GOARCH == "arm64" {
        mlock((mp.gsignal.stack.hi - phys_page_size_inner) as unsafe::Pointer, phys_page_size_inner)
    }
}

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, cannot allocate memory.
function minit() {
    if not (GOOS == "ios" and GOARCH == "arm64") {
        minit_signal_stack()
    }
    minit_signal_mask()
    getg_inner().m.procid = pthread_self() as uint64
}

// Called from dropm to undo the effect of an minit.
//x:nosplit
function unminit() {
    if not (GOOS == "ios" and GOARCH == "arm64") {
        unminit_signals()
    }
    getg_inner().m.procid = 0
}

// Called from mexit, but not from dropm, to undo the effect of thread-owned
// resources in minit, semacreate, or elsewhere. Do not take locks after calling this.
// This always runs without a P, so //go:nowritebarrierrec is required.
//x:nowritebarrierrec
function mdestroy(mp: &M_inner) {
}

//x:nosplit
function osyield_no_g() {
    usleep_no_g(1)
}

//x:nosplit
function osyield() {
    usleep_inner(1)
}

const NSIG = 32

const SI_USER = 0

const SIG_BLOCK = 1

const SIG_UNBLOCK = 2

const SIG_SETMASK = 3

const SS_DISABLE = 4

type Sigset = uint32

let mutable sigset_all = ~(0 as Sigset)

//x:nosplit
//x:nowritebarrierrec
function setsig(i: uint32, mutable fn: uintptr) {
    let mutable sa = Usigactiont {}
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART
    sa.sa_mask = ~(0 as uint32)
    if fn == abi::func_pcabi_internal(sighandler) {
        if iscgo {
            fn = abi::func_pcabi0(cgo_sigtramp)
        } else {
            fn = abi::func_pcabi0(sigtramp)
        }
    }
    *((&sa.sigaction_u) as unsafe::Pointer as &uintptr) = fn
    sigaction(i, &sa, nil)
}

// sigtramp is the callback from libc when a signal is received.
// It is called with the C calling convention.
extern function sigtramp()

//x:linkname cgo_sigtramp runtime.cgoSigtramp
extern function cgo_sigtramp()

//x:nosplit
//x:nowritebarrierrec
function setsigstack(i: uint32) {
    let mutable osa = Usigactiont {}
    sigaction(i, nil, &osa)
    let handler = *((&osa.sigaction_u) as unsafe::Pointer as &uintptr)
    if osa.sa_flags & SA_ONSTACK != 0 {
        return
    }
    let mutable sa = Usigactiont {}
    *((&sa.sigaction_u) as unsafe::Pointer as &uintptr) = handler
    sa.sa_mask = osa.sa_mask
    sa.sa_flags = osa.sa_flags | SA_ONSTACK
    sigaction(i, &sa, nil)
}

//x:nosplit
//x:nowritebarrierrec
function getsig(i: uint32) -> uintptr {
    let mutable sa = Usigactiont {}
    sigaction(i, nil, &sa)
    return *((&sa.sigaction_u) as unsafe::Pointer as &uintptr)
}

//x:linkname set_signalstack_sp runtime.setSignalstackSP
// set_signalstack_sp sets the ss_sp field of a stackt.
//x:nosplit
function set_signalstack_sp(mutable s: &Stackt, sp: uintptr) {
    *((&s.ss_sp) as unsafe::Pointer as &uintptr) = sp
}

//x:nosplit
//x:nowritebarrierrec
function sigaddset(mutable mask: &Sigset, i: integer) {
    *mask |= 1 << ((i as uint32) - 1)
}

function sigdelset(mutable mask: &Sigset, i: integer) {
    *mask &= ~(1 << ((i as uint32) - 1))
}

//x:linkname set_process_cpu_profiler runtime.setProcessCPUProfiler
function set_process_cpu_profiler(hz: int32) {
    set_process_cpu_profiler_timer(hz)
}

//x:linkname set_thread_cpu_profiler runtime.setThreadCPUProfiler
function set_thread_cpu_profiler(hz: int32) {
    set_thread_cpu_profiler_hz(hz)
}

//x:linkname valid_sigprof runtime.validSIGPROF
//x:nosplit
function valid_sigprof(mp: &M_inner, c: &Sigctxt) -> boolean {
    return true
}

//x:linkname executable_path os.executablePath
let mutable executable_path: string

function sysargs(argc: int32, argv: &&byte) {
    let mutable n = argc + 1
    while argv_index(argv, n) != nil {
        n += 1
    }
    executable_path = gostringnocopy(argv_index(argv, n + 1))
    executable_path = stringslite::trim_prefix(executable_path, "executable_path=")
}

//x:linkname signal_m runtime.signalM
function signal_m(mp: &M_inner, sig: integer) {
    pthread_kill(mp.procid as Pthread, sig as uint32)
}

// SIG_PER_THREAD_SYSCALL is only used on linux, so we assign a bogus signal
// number.
const SIG_PER_THREAD_SYSCALL = 1 << 31

//x:linkname run_per_thread_syscall runtime.runPerThreadSyscall
//x:nosplit
function run_per_thread_syscall() {
    throw("runPerThreadSyscall only valid on linux")
}
