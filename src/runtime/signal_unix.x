// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/runtime/signal_unix.x
module runtime

import internal.abi
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// SigTabT is the type of an entry in the global sigtable array.
// sigtable is inherently system dependent, and appears in OS-specific files,
// but sigTabT is the same for all Unixy systems.
// The sigtable array is indexed by a system signal number to get the flags
// and printable name of each signal.
struct SigTabT {
    flags: int32,
    name: string,
}

//x:linkname os_sigpipe os.sigpipe
function os_sigpipe() {
    systemstack(sigpipe)
}

function signame(sig: uint32) -> string {
    if sig >= sigtable.length() as uint32 {
        return ""
    }
    return sigtable[sig].name
}

const SIG_DFL: uintptr = 0

const SIG_IGN: uintptr = 1

// SIG_PREEMPT is the signal used for non-cooperative preemption.
// There's no good way to choose this signal, but there are some
// heuristics:
// 1. It should be a signal that's passed-through by debuggers by
// default. On Linux, this is SIGALRM, SIGURG, SIGCHLD, SIGIO,
// SIGVTALRM, SIGPROF, and SIGWINCH, plus some glibc-internal signals.
// 2. It shouldn't be used internally by libc in mixed Go/C binaries
// because libc may assume it's the only thing that can handle these
// signals. For example SIGCANCEL or SIGSETXID.
// 3. It should be a signal that can happen spuriously without
// consequences. For example, SIGALRM is a bad choice because the
// signal handler can't tell if it was caused by the real process
// alarm or not (arguably this means the signal is broken, but I
// digress). SIGUSR1 and SIGUSR2 are also bad because those are often
// used in meaningful ways by applications.
// 4. We need to deal with platforms without real-time signals (like
// macOS), so those are out.
// We use SIGURG because it meets all of these criteria, is extremely
// unlikely to be used by an application for its "real" meaning (both
// because out-of-band data is basically unused and because SIGURG
// doesn't report which socket has the condition, making it pretty
// useless), and even if it is, the application has to be ready for
// spurious SIGURG. SIGIO wouldn't be a bad choice either, but is more
// likely to be used for real.
const SIG_PREEMPT = SIGURG

//x:linkname fwd_sig runtime.fwdSig
// Stores the signal handlers registered before Go installed its own.
// These signal handlers will be invoked in cases where Go doesn't want to
// handle a particular signal (e.g., signal occurred on a non-Go thread).
// See sigfwdgo for more information on when the signals are forwarded.
// This is read by the signal handler; accesses should use
// atomic.Loaduintptr and atomic.Storeuintptr.
let mutable fwd_sig: [uintptr; NSIG]

//x:linkname handling_sig runtime.handlingSig
// handling_sig is indexed by signal number and is non-zero if we are
// currently handling the signal. Or, to put it another way, whether
// the signal handler is currently set to the Go signal handler or not.
// This is uint32 rather than bool so that we can use atomic instructions.
let mutable handling_sig: [uint32; NSIG]

//x:linkname disable_sig_chan runtime.disableSigChan
let mutable disable_sig_chan: Channel<uint32>

//x:linkname enable_sig_chan runtime.enableSigChan
let mutable enable_sig_chan: Channel<uint32>

//x:linkname mask_updated_chan runtime.maskUpdatedChan
let mutable mask_updated_chan: Channel<struct {}>

function init() {
    if sigtable.length() != NSIG {
        print("runtime: len(sigtable)=", sigtable.length(), " _NSIG=", NSIG, "\n")
        throw("bad sigtable len")
    }
}

//x:linkname signals_ok runtime.signalsOK
let mutable signals_ok: boolean

// Initialize signals.
// Called by libpreinit so runtime may not be initialized.
//x:nosplit
//x:nowritebarrierrec
function initsig(preinit: boolean) {
    if not preinit {
        signals_ok = true
    }
    if (isarchive or islibrary) and not preinit {
        return
    }
    {
        let mutable i = 0 as uint32
        while i < NSIG {
            let t = &sigtable[i]
            if t.flags == 0 or t.flags & SIG_DEFAULT != 0 {
                i += 1
                continue
            }
            fwd_sig[i] = getsig(i)
            if not sig_install_go_handler(i) {
                if fwd_sig[i] != SIG_DFL and fwd_sig[i] != SIG_IGN {
                    setsigstack(i)
                } else if fwd_sig[i] == SIG_IGN {
                    sig_init_ignored(i)
                }
                i += 1
                continue
            }
            handling_sig[i] = 1
            setsig(i, abi::func_pcabi_internal(sighandler))
            i += 1
        }
    }
}

//x:linkname sig_install_go_handler runtime.sigInstallGoHandler
//x:nosplit
//x:nowritebarrierrec
function sig_install_go_handler(sig: uint32) -> boolean {
    when sig is {
        SIGHUP | SIGINT => {
            if atomic::loaduintptr(&fwd_sig[sig]) == SIG_IGN {
                return false
            }
        }
    }
    if (GOOS == "linux" or GOOS == "android") and not iscgo and sig == SIG_PER_THREAD_SYSCALL {
        return true
    }
    let t = &sigtable[sig]
    if t.flags & SIG_SET_STACK != 0 {
        return false
    }
    if (isarchive or islibrary) and t.flags & SIG_PANIC == 0 and sig != SIGPIPE and sig != SIG_PREEMPT {
        return false
    }
    return true
}

// sigenable enables the Go signal handler to catch the signal sig.
// It is only called while holding the os/signal.handlers lock,
// via os/signal.enableSignal and signal_enable.
function sigenable(sig: uint32) {
    if sig >= sigtable.length() as uint32 {
        return
    }
    if sig == SIGPROF {
        return
    }
    let t = &sigtable[sig]
    if t.flags & SIG_NOTIFY != 0 {
        ensure_sig_m()
        enable_sig_chan.send(sig)
        mask_updated_chan.receive()
        if atomic::cas(&handling_sig[sig], 0, 1) {
            atomic::storeuintptr(&fwd_sig[sig], getsig(sig))
            setsig(sig, abi::func_pcabi_internal(sighandler))
        }
    }
}

// sigdisable disables the Go signal handler for the signal sig.
// It is only called while holding the os/signal.handlers lock,
// via os/signal.disableSignal and signal_disable.
function sigdisable(sig: uint32) {
    if sig >= sigtable.length() as uint32 {
        return
    }
    if sig == SIGPROF {
        return
    }
    let t = &sigtable[sig]
    if t.flags & SIG_NOTIFY != 0 {
        ensure_sig_m()
        disable_sig_chan.send(sig)
        mask_updated_chan.receive()
        if not sig_install_go_handler(sig) {
            atomic::store(&handling_sig[sig], 0)
            setsig(sig, atomic::loaduintptr(&fwd_sig[sig]))
        }
    }
}

// sigignore ignores the signal sig.
// It is only called while holding the os/signal.handlers lock,
// via os/signal.ignoreSignal and signal_ignore.
function sigignore(sig: uint32) {
    if sig >= sigtable.length() as uint32 {
        return
    }
    if sig == SIGPROF {
        return
    }
    let t = &sigtable[sig]
    if t.flags & SIG_NOTIFY != 0 {
        atomic::store(&handling_sig[sig], 0)
        setsig(sig, SIG_IGN)
    }
}

//x:linkname clear_signal_handlers runtime.clearSignalHandlers
// clear_signal_handlers clears all signal handlers that are not ignored
// back to the default. This is called by the child after a fork, so that
// we can enable the signal mask for the exec without worrying about
// running a signal handler in the child.
//x:nosplit
//x:nowritebarrierrec
function clear_signal_handlers() {
    {
        let mutable i = 0 as uint32
        while i < NSIG {
            if atomic::load(&handling_sig[i]) != 0 {
                setsig(i, SIG_DFL)
            }
            i += 1
        }
    }
}

//x:linkname set_process_cpu_profiler_timer runtime.setProcessCPUProfilerTimer
// set_process_cpu_profiler_timer is called when the profiling timer changes.
// It is called with prof.signalLock held. hz is the new timer, and is 0 if
// profiling is being disabled. Enable or disable the signal as
// required for -buildmode=c-archive.
function set_process_cpu_profiler_timer(hz: int32) {
    if hz != 0 {
        if atomic::cas(&handling_sig[SIGPROF], 0, 1) {
            let mutable h = getsig(SIGPROF)
            if h == SIG_DFL {
                h = SIG_IGN
            }
            atomic::storeuintptr(&fwd_sig[SIGPROF], h)
            setsig(SIGPROF, abi::func_pcabi_internal(sighandler))
        }
        let mutable it = Itimerval {}
        it.it_interval.tv_sec = 0
        it.it_interval.set_usec(1000000 / hz)
        it.it_value = it.it_interval
        setitimer(ITIMER_PROF, &it, nil)
    } else {
        setitimer(ITIMER_PROF, &Itimerval {}, nil)
        if not sig_install_go_handler(SIGPROF) {
            if atomic::cas(&handling_sig[SIGPROF], 1, 0) {
                let h = atomic::loaduintptr(&fwd_sig[SIGPROF])
                setsig(SIGPROF, h)
            }
        }
    }
}

//x:linkname set_thread_cpu_profiler_hz runtime.setThreadCPUProfilerHz
// set_thread_cpu_profiler_hz makes any thread-specific changes required to
// implement profiling at a rate of hz.
// No changes required on Unix systems when using setitimer.
function set_thread_cpu_profiler_hz(hz: int32) {
    getg_inner().m.profilehz = hz
}

function sigpipe() {
    if signal_ignored(SIGPIPE) or sigsend(SIGPIPE) {
        return
    }
    die_from_signal(SIGPIPE)
}

//x:linkname do_sig_preempt runtime.doSigPreempt
// do_sig_preempt handles a preemption signal on gp.
function do_sig_preempt(mutable gp: &G_inner, mutable ctxt: &Sigctxt) {
    if want_async_preempt(gp) {
        {
            let (ok, newpc) = is_async_safe_point(gp, ctxt.sigpc(), ctxt.sigsp(), ctxt.siglr())
            if ok {
                ctxt.push_call(abi::func_pcabi0(async_preempt), newpc)
            }
        }
    }
    gp.m.preempt_gen.add(1)
    gp.m.signal_pending.store(0)
    if GOOS == "darwin" or GOOS == "ios" {
        pending_preempt_signals.add(-1)
    }
}

const PREEMPT_M_SUPPORTED_inner = true

//x:linkname preempt_m runtime.preemptM
// preempt_m sends a preemption request to mp. This request may be
// handled asynchronously and may be coalesced with other requests to
// the M. When the request is received, if the running G or P are
// marked for preemption and the task is at an asynchronous
// safe-point, it will preempt the task. It always atomically
// increments mp.preemptGen after handling a preemption request.
function preempt_m(mutable mp: &M_inner) {
    if GOOS == "darwin" or GOOS == "ios" {
        exec_lock.rlock()
    }
    if mp.signal_pending.compare_and_swap(0, 1) {
        if GOOS == "darwin" or GOOS == "ios" {
            pending_preempt_signals.add(1)
        }
        signal_m(mp, SIG_PREEMPT)
    }
    if GOOS == "darwin" or GOOS == "ios" {
        exec_lock.runlock()
    }
}

//x:linkname sig_fetch_g runtime.sigFetchG
// sig_fetch_g fetches the value of G safely when running in a signal handler.
// On some architectures, the g value may be clobbered when running in a VDSO.
// See issue #32912.
//x:nosplit
function sig_fetch_g(mutable c: &Sigctxt) -> &G_inner {
    when GOARCH is {
        "arm" | "arm64" | "loong64" | "ppc64" | "ppc64le" | "riscv64" | "s390x" => {
            if not iscgo and in_vdso_page(c.sigpc()) {
                let sp = sys::get_caller_sp()
                let mutable s = span_of(sp)
                if s != nil and s.state.get() == M_SPAN_MANUAL and s.base() < sp and sp < s.limit {
                    let gp = *(s.base() as unsafe::Pointer as &&G_inner)
                    return gp
                }
                return nil
            }
        }
    }
    return getg_inner()
}

// sigtrampgo is called from the signal handler function, sigtramp,
// written in assembly code.
// This is called by the signal handler, and the world may be stopped.
// It must be nosplit because getg() is still the G that was running
// (if any) when the signal was delivered, but it's (usually) called
// on the gsignal stack. Until this switches the G to gsignal, the
// stack bounds check won't work.
//x:nosplit
//x:nowritebarrierrec
function sigtrampgo(sig: uint32, info: &Siginfo_inner, ctx: unsafe::Pointer) {
    if sigfwdgo(sig, info, ctx) {
        return
    }
    let mutable c = &Sigctxt { info: info, ctxt: ctx }
    let mutable gp = sig_fetch_g(c)
    setg(gp)
    if gp == nil or (gp.m != nil and gp.m.is_extra_in_c) {
        if sig == SIGPROF {
            if valid_sigprof(nil, c) {
                sigprof_non_go_pc(c.sigpc())
            }
            return
        }
        if sig == SIG_PREEMPT and PREEMPT_M_SUPPORTED_inner and debug.asyncpreemptoff == 0 {
            if GOOS == "darwin" or GOOS == "ios" {
                pending_preempt_signals.add(-1)
            }
            return
        }
        c.fixsigcode(sig)
        if gp != nil {
            setg(nil)
        }
        badsignal(sig as uintptr, c)
        if gp != nil {
            setg(gp)
        }
        return
    }
    setg(gp.m.gsignal)
    let mutable gsignal_stack = GsignalStack {}
    let set_stack = adjust_signal_stack(sig, gp.m, &gsignal_stack)
    if set_stack {
        gp.m.gsignal.stktopsp = sys::get_caller_sp()
    }
    if gp.stackguard0 == STACK_FORK {
        signal_during_fork(sig)
    }
    c.fixsigcode(sig)
    sighandler(sig, info, ctx, gp)
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        gp.m.signal_secret = true
    }
    setg(gp)
    if set_stack {
        restore_gsignal_stack(&gsignal_stack)
    }
}

//x:linkname sigprof_callers runtime.sigprofCallers
// If the signal handler receives a SIGPROF signal on a non-Go thread,
// it tries to collect a traceback into sigprofCallers.
// sigprofCallersUse is set to non-zero while sigprofCallers holds a traceback.
let mutable sigprof_callers: CgoCallers

//x:linkname sigprof_callers_use runtime.sigprofCallersUse
let mutable sigprof_callers_use: uint32

//x:linkname sigprof_non_go runtime.sigprofNonGo
// sigprof_non_go is called if we receive a SIGPROF signal on a non-Go thread,
// and the signal handler collected a stack trace in sigprofCallers.
// When this is called, sigprofCallersUse will be non-zero.
// g is nil, and what we can do is very limited.
// It is called from the signal handling functions written in assembly code that
// are active for cgo programs, cgoSigtramp and sigprofNonGoWrapper, which have
// not verified that the SIGPROF delivery corresponds to the best available
// profiling source for this thread.
//x:nosplit
//x:nowritebarrierrec
function sigprof_non_go(sig: uint32, info: &Siginfo_inner, ctx: unsafe::Pointer) {
    if prof.hz.load() != 0 {
        let c = &Sigctxt { info: info, ctxt: ctx }
        if valid_sigprof(nil, c) {
            let mutable n = 0
            while n < sigprof_callers.length() and sigprof_callers[n] != 0 {
                n += 1
            }
            cpuprof.add_non_go(sigprof_callers[..<n])
        }
    }
    atomic::store(&sigprof_callers_use, 0)
}

//x:linkname sigprof_non_go_pc runtime.sigprofNonGoPC
// sigprof_non_go_pc is called when a profiling signal arrived on a
// non-Go thread and we have a single PC value, not a stack trace.
// g is nil, and what we can do is very limited.
//x:nosplit
//x:nowritebarrierrec
function sigprof_non_go_pc(pc: uintptr) {
    if prof.hz.load() != 0 {
        let stk: [uintptr] = [pc, abi::func_pcabi_internal(external_code) + sys::PC_QUANTUM]
        cpuprof.add_non_go(stk)
    }
}

//x:linkname adjust_signal_stack runtime.adjustSignalStack
// adjust_signal_stack adjusts the current stack guard based on the
// stack pointer that is actually in use while handling a signal.
// We do this in case some non-Go code called sigaltstack.
// This reports whether the stack was adjusted, and if so stores the old
// signal stack in *gsigstack.
//x:nosplit
function adjust_signal_stack(mutable sig: uint32, mp: &M_inner, gsig_stack: &GsignalStack) -> boolean {
    let sp = (&sig) as unsafe::Pointer as uintptr
    if sp >= mp.gsignal.stack.lo and sp < mp.gsignal.stack.hi {
        return false
    }
    let mutable st = Stackt {}
    sigaltstack(nil, &st)
    let stsp = st.ss_sp as unsafe::Pointer as uintptr
    if st.ss_flags & SS_DISABLE == 0 and sp >= stsp and sp < stsp + st.ss_size {
        set_gsignal_stack(&st, gsig_stack)
        return true
    }
    if sp >= mp.g0.stack.lo and sp < mp.g0.stack.hi {
        let mutable st = Stackt { ss_size: mp.g0.stack.hi - mp.g0.stack.lo }
        set_signalstack_sp(&st, mp.g0.stack.lo)
        set_gsignal_stack(&st, gsig_stack)
        return true
    }
    adjust_signal_stack2_indirect(sig, sp, mp, st.ss_flags & SS_DISABLE != 0)
    return false
}

//x:linkname adjust_signal_stack2_indirect runtime.adjustSignalStack2Indirect
let adjust_signal_stack2_indirect = adjust_signal_stack2

//x:linkname adjust_signal_stack2 runtime.adjustSignalStack2
//x:nosplit
function adjust_signal_stack2(sig: uint32, sp: uintptr, mp: &M_inner, ss_disable: boolean) {
    setg(nil)
    needm(true)
    if ss_disable {
        no_signal_stack(sig)
    } else {
        sig_not_on_stack(sig, sp, mp)
    }
    dropm()
}

// crashing is the number of m's we have waited for when implementing
// GOTRACEBACK=crash when a signal is received.
let mutable crashing: atomic::Int32

//x:linkname test_sigtrap runtime.testSigtrap
// test_sigtrap and testSigusr1 are used by the runtime tests. If
// non-nil, it is called on SIGTRAP/SIGUSR1. If it returns true, the
// normal behavior on this signal is suppressed.
let mutable test_sigtrap: (&Siginfo_inner, &Sigctxt, &G_inner) -> boolean

//x:linkname test_sigusr1 runtime.testSigusr1
let mutable test_sigusr1: (&G_inner) -> boolean

//x:linkname sigsys_ignored runtime.sigsysIgnored
// sigsys_ignored is non-zero if we are currently ignoring SIGSYS. See issue #69065.
let mutable sigsys_ignored: uint32

//x:linkname ignore_sigsys os.ignoreSIGSYS
function ignore_sigsys() {
    atomic::store(&sigsys_ignored, 1)
}

//x:linkname restore_sigsys os.restoreSIGSYS
function restore_sigsys() {
    atomic::store(&sigsys_ignored, 0)
}

// sighandler is invoked when a signal occurs. The global g will be
// set to a gsignal task and we will be running on the alternate
// signal stack. The parameter gp will be the value of the global g
// when the signal occurred. The sig, info, and ctxt parameters are
// from the system signal handler: they are the parameters passed when
// the SA is passed to the sigaction system call.
// The garbage collector may have stopped the world, so write barriers
// are not allowed.
//x:nowritebarrierrec
function sighandler(sig: uint32, info: &Siginfo_inner, ctxt: unsafe::Pointer, mutable gp: &G_inner) {
    let gsignal = getg_inner()
    let mutable mp = gsignal.m
    let mutable c = &Sigctxt { info: info, ctxt: ctxt }
    let delayed_signal = *cgo_yield_inner != nil and mp != nil and gsignal.stack == mp.g0.stack
    if sig == SIGPROF {
        if not delayed_signal and valid_sigprof(mp, c) {
            sigprof(c.sigpc(), c.sigsp(), c.siglr(), gp, mp)
        }
        return
    }
    if sig == SIGTRAP and test_sigtrap != nil and test_sigtrap(info, noescape(c as unsafe::Pointer) as &Sigctxt, gp) {
        return
    }
    if sig == SIGUSR1 and test_sigusr1 != nil and test_sigusr1(gp) {
        return
    }
    if (GOOS == "linux" or GOOS == "android") and sig == SIG_PER_THREAD_SYSCALL {
        run_per_thread_syscall()
        return
    }
    if sig == SIG_PREEMPT and debug.asyncpreemptoff == 0 and not delayed_signal {
        do_sig_preempt(gp, c)
    }
    let mutable flags = SIG_THROW as int32
    if sig < sigtable.length() as uint32 {
        flags = sigtable[sig].flags
    }
    if not c.sig_from_user() and flags & SIG_PANIC != 0 and (gp.throwsplit or gp != mp.curg) {
        flags = SIG_THROW
    }
    if is_abort_pc(c.sigpc()) {
        flags = SIG_THROW
    }
    if not c.sig_from_user() and flags & SIG_PANIC != 0 {
        gp.sig = sig
        gp.sigcode0 = c.sigcode() as uintptr
        gp.sigcode1 = c.fault()
        gp.sigpc = c.sigpc()
        c.prepare_panic(sig, gp)
        return
    }
    if c.sig_from_user() or flags & SIG_NOTIFY != 0 {
        if sigsend(sig) {
            return
        }
    }
    if c.sig_from_user() and signal_ignored(sig) {
        return
    }
    if sig == SIGSYS and c.sig_from_seccomp() and atomic::load(&sigsys_ignored) != 0 {
        return
    }
    if flags & SIG_KILL != 0 {
        die_from_signal(sig)
    }
    if flags & (SIG_THROW | SIG_PANIC) == 0 {
        return
    }
    mp.throwing = THROW_TYPE_RUNTIME
    mp.caughtsig.set(gp)
    if crashing.load() == 0 {
        startpanic_m()
    }
    gp = fatalsignal(sig, c, gp, mp)
    let (level, _, docrash) = gotraceback()
    if level > 0 {
        goroutineheader(gp)
        tracebacktrap(c.sigpc(), c.sigsp(), c.siglr(), gp)
        if crashing.load() > 0 and gp != mp.curg and mp.curg != nil and readgstatus(mp.curg) & ~(GSCAN as uint32) == GRUNNING {
            goroutineheader(mp.curg)
            traceback(~(0 as uintptr), ~(0 as uintptr), 0, mp.curg)
        } else if crashing.load() == 0 {
            tracebackothers(gp)
            print("\n")
        }
        dumpregs(c)
    }
    if docrash {
        let crash_sleep_micros: uint32 = 5000
        let watchdog_timeout_micros: uint32 = 2000 * crash_sleep_micros
        let mutable is_crash_thread = false
        if crashing.compare_and_swap(0, 1) {
            is_crash_thread = true
        } else {
            crashing.add(1)
        }
        if crashing.load() < mcount() - (extra_m_length.load() as int32) {
            print("\n-----\n\n")
            raiseproc(SIGQUIT)
        }
        if is_crash_thread {
            let mutable timeout = watchdog_timeout_micros
            let mutable max_crashing = crashing.load()
            while timeout > 0 and crashing.load() < mcount() - (extra_m_length.load() as int32) {
                usleep_inner(crash_sleep_micros)
                timeout -= crash_sleep_micros
                {
                    let c = crashing.load()
                    if c > max_crashing {
                        max_crashing = c
                        timeout = watchdog_timeout_micros
                    }
                }
            }
        } else {
            let mutable max_crashing = 0 as int32
            let mutable c = crashing.load()
            while c > max_crashing {
                max_crashing = c
                usleep_inner(watchdog_timeout_micros)
                c = crashing.load()
            }
        }
        print_debug_log()
        crash()
    }
    print_debug_log()
    exit(2)
}

function fatalsignal(sig: uint32, mutable c: &Sigctxt, mutable gp: &G_inner, mp: &M_inner) -> &G_inner {
    if sig < sigtable.length() as uint32 {
        print(sigtable[sig].name, "\n")
    } else {
        print("Signal ", sig, "\n")
    }
    if is_secure_mode() {
        exit(2)
    }
    print("PC=", c.sigpc() as hex, " m=", mp.id, " sigcode=", c.sigcode())
    if sig == SIGSEGV or sig == SIGBUS {
        print(" addr=", c.fault() as hex)
    }
    print("\n")
    if mp.incgo and gp == mp.g0 and mp.curg != nil {
        print("signal arrived during cgo execution\n")
        gp = mp.curg
    }
    if sig == SIGILL or sig == SIGFPE {
        // It would be nice to know how long the instruction is.
        // Unfortunately, that's complicated to do in general (mostly for x86
        // and s930x, but other archs have non-standard instruction lengths also).
        // Opt to print 16 bytes, which covers most instructions.
        const MAX_N = 16
        let mutable n = MAX_N as uintptr
        let pc = c.sigpc()
        if n > phys_page_size_inner - pc % phys_page_size_inner {
            n = phys_page_size_inner - pc % phys_page_size_inner
        }
        print("instruction bytes:")
        let b = pc as unsafe::Pointer as &[byte; MAX_N]
        {
            let mutable i = 0 as uintptr
            while i < n {
                print(" ", b[i] as hex)
                i += 1
            }
        }
        println()
    }
    print("\n")
    return gp
}

// sigpanic turns a synchronous signal into a run-time panic.
// If the signal handler sees a synchronous panic, it arranges the
// stack to look like the function where the signal occurred called
// sigpanic, sets the signal's PC value to sigpanic, and returns from
// the signal handler. The effect is that the program will act as
// though the function that got the signal simply called sigpanic
// instead.
// This must NOT be nosplit because the linker doesn't know where
// sigpanic calls can be injected.
// The signal handler must not inject a call to sigpanic if
// getg().throwsplit, since sigpanic may need to grow the stack.
// This is exported via linkname to assembly in runtime/cgo.
//x:linkname sigpanic runtime.sigpanic
function sigpanic() {
    let gp = getg_inner()
    if not canpanic() {
        throw("unexpected signal during runtime execution")
    }
    when gp.sig is {
        SIGBUS => {
            if gp.sigcode0 == BUS_ADRERR and gp.sigcode1 < 0x1000 {
                panicmem()
            }
            if gp.paniconfault {
                panicmem_addr(gp.sigcode1)
            }
            print("unexpected fault address ", gp.sigcode1 as hex, "\n")
            throw("fault")
        }
        SIGSEGV => {
            if (gp.sigcode0 == 0 or gp.sigcode0 == SEGV_MAPERR or gp.sigcode0 == SEGV_ACCERR) and gp.sigcode1 < 0x1000 {
                panicmem()
            }
            if gp.paniconfault {
                panicmem_addr(gp.sigcode1)
            }
            if in_user_arena_chunk(gp.sigcode1) {
                print("accessed data from freed user arena ", gp.sigcode1 as hex, "\n")
            } else {
                print("unexpected fault address ", gp.sigcode1 as hex, "\n")
            }
            throw("fault")
        }
        SIGFPE => {
            when gp.sigcode0 is {
                FPE_INTDIV => {
                    panicdivide()
                }
                FPE_INTOVF => {
                    panicoverflow()
                }
            }
            panicfloat()
        }
    }
    if gp.sig >= sigtable.length() as uint32 {
        throw("unexpected signal value")
    }
    panic(sigtable[gp.sig].name as ErrorString)
}

//x:linkname die_from_signal runtime.dieFromSignal
// die_from_signal kills the program with a signal.
// This provides the expected exit status for the shell.
// This is only called with fatal signals expected to kill the process.
//x:nosplit
//x:nowritebarrierrec
function die_from_signal(sig: uint32) {
    unblocksig(sig)
    atomic::store(&handling_sig[sig], 0)
    raise(sig)
    osyield()
    osyield()
    osyield()
    setsig(sig, SIG_DFL)
    raise(sig)
    osyield()
    osyield()
    osyield()
    exit(128 + (sig as int32))
}

// raisebadsignal is called when a signal is received on a non-Go
// thread, and the Go program does not want to handle it (that is, the
// program has not called os/signal.Notify for the signal).
function raisebadsignal(sig: uint32, mutable c: &Sigctxt) {
    if sig == SIGPROF {
        return
    }
    let mutable handler: uintptr = 0
    let mutable flags: int32 = 0
    if sig >= NSIG {
        handler = SIG_DFL
    } else {
        handler = atomic::loaduintptr(&fwd_sig[sig])
        flags = sigtable[sig].flags
    }
    if handler == SIG_IGN or (handler == SIG_DFL and flags & SIG_IGN_inner != 0) {
        return
    }
    unblocksig(sig)
    setsig(sig, handler)
    if GOOS != "freebsd" and (isarchive or islibrary) and handler == SIG_DFL and not c.sig_from_user() {
        return
    }
    raise(sig)
    usleep_inner(1000)
    setsig(sig, abi::func_pcabi_internal(sighandler))
}

//x:nosplit
function crash() {
    die_from_signal(SIGABRT)
}

//x:linkname ensure_sig_m runtime.ensureSigM
// ensure_sig_m starts one global, sleeping thread to make sure at least one thread
// is available to catch signals enabled for os/signal.
function ensure_sig_m() {
    if mask_updated_chan != nil {
        return
    }
    mask_updated_chan = Channel<struct {}>::new()
    disable_sig_chan = Channel<uint32>::new()
    enable_sig_chan = Channel<uint32>::new()
    concurrently { function() {
        lock_os_thread()
        defer unlock_os_thread()
        let mutable sig_blocked = sigset_all
        for i in 0..<sigtable.length() {
            if not blockable_sig(i as uint32) {
                sigdelset(&sig_blocked, i)
            }
        }
        sigprocmask(SIG_SETMASK, &sig_blocked, nil)
        loop {
            wait race {
                let sig = enable_sig_chan.receive() => {
                    if sig > 0 {
                        sigdelset(&sig_blocked, sig as integer)
                    }
                }
                let sig = disable_sig_chan.receive() => {
                    if sig > 0 and blockable_sig(sig) {
                        sigaddset(&sig_blocked, sig as integer)
                    }
                }
            }
            sigprocmask(SIG_SETMASK, &sig_blocked, nil)
            mask_updated_chan.send(struct {})
        }
    }() }
}

//x:linkname no_signal_stack runtime.noSignalStack
// This is called when we receive a signal when there is no signal stack.
// This can only happen if non-Go code calls sigaltstack to disable the
// signal stack.
function no_signal_stack(sig: uint32) {
    println("signal", sig, "received on thread with no signal stack")
    throw("non-Go code disabled sigaltstack")
}

//x:linkname sig_not_on_stack runtime.sigNotOnStack
// This is called if we receive a signal when there is a signal stack
// but we are not on it. This can only happen if non-Go code called
// sigaction without setting the SS_ONSTACK flag.
function sig_not_on_stack(sig: uint32, sp: uintptr, mp: &M_inner) {
    println("signal", sig, "received but handler not on signal stack")
    print("mp.gsignal stack [", mp.gsignal.stack.lo as hex, " ", mp.gsignal.stack.hi as hex, "], ")
    print("mp.g0 stack [", mp.g0.stack.lo as hex, " ", mp.g0.stack.hi as hex, "], sp=", sp as hex, "\n")
    throw("non-Go code set up signal handler without SA_ONSTACK flag")
}

//x:linkname signal_during_fork runtime.signalDuringFork
// signal_during_fork is called if we receive a signal while doing a fork.
// We do not want signals at that time, as a signal sent to the process
// group may be delivered to the child process, causing confusion.
// This should never be called, because we block signals across the fork;
// this function is just a safety check. See issue 18600 for background.
function signal_during_fork(sig: uint32) {
    println("signal", sig, "received during fork")
    throw("signal received during fork")
}

// This runs on a foreign stack, without an m or a g. No stack split.
//x:nosplit
//x:norace
//x:nowritebarrierrec
function badsignal(sig: uintptr, c: &Sigctxt) {
    if not iscgo and not cgo_has_extra_m {
        write_err_str("fatal: bad g in signal handler\n")
        exit(2)
        *(123 as uintptr as unsafe::Pointer as &uintptr) = 2
    }
    needm(true)
    if not sigsend(sig as uint32) {
        raisebadsignal(sig as uint32, c)
    }
    dropm()
}

//x:noescape
extern function sigfwd(fn: uintptr, sig: uint32, info: &Siginfo_inner, ctx: unsafe::Pointer)

// Determines if the signal should be handled by Go and if not, forwards the
// signal to the handler that was installed before Go's. Returns whether the
// signal was forwarded.
// This is called by the signal handler, and the world may be stopped.
//x:nosplit
//x:nowritebarrierrec
function sigfwdgo(sig: uint32, info: &Siginfo_inner, ctx: unsafe::Pointer) -> boolean {
    if sig >= sigtable.length() as uint32 {
        return false
    }
    let fwd_fn = atomic::loaduintptr(&fwd_sig[sig])
    let flags = sigtable[sig].flags
    if atomic::load(&handling_sig[sig]) == 0 or not signals_ok {
        if fwd_fn == SIG_IGN or (fwd_fn == SIG_DFL and flags & SIG_IGN_inner != 0) {
            return true
        }
        if fwd_fn == SIG_DFL {
            setsig(sig, SIG_DFL)
            die_from_signal(sig)
            return false
        }
        sigfwd(fwd_fn, sig, info, ctx)
        return true
    }
    if (GOOS == "darwin" or GOOS == "ios") and sig == SIGPIPE {
        return true
    }
    if fwd_fn == SIG_DFL {
        return false
    }
    let mutable c = &Sigctxt { info: info, ctxt: ctx }
    if (c.sig_from_user() or flags & SIG_PANIC == 0) and sig != SIGPIPE {
        return false
    }
    let gp = sig_fetch_g(c)
    if gp != nil and gp.m != nil and gp.m.curg != nil and not gp.m.is_extra_in_c and not gp.m.incgo {
        return false
    }
    if fwd_fn != SIG_IGN {
        sigfwd(fwd_fn, sig, info, ctx)
    }
    return true
}

// sigsave saves the current thread's signal mask into *p.
// This is used to preserve the non-Go signal mask when a non-Go
// thread calls a Go function.
// This is nosplit and nowritebarrierrec because it is called by needm
// which may be called on a non-Go thread with no g available.
//x:nosplit
//x:nowritebarrierrec
function sigsave(p: &Sigset) {
    sigprocmask(SIG_SETMASK, nil, p)
}

// msigrestore sets the current thread's signal mask to sigmask.
// This is used to restore the non-Go signal mask when a non-Go thread
// calls a Go function.
// This is nosplit and nowritebarrierrec because it is called by dropm
// after g has been cleared.
//x:nosplit
//x:nowritebarrierrec
function msigrestore(mutable sigmask: Sigset) {
    sigprocmask(SIG_SETMASK, &sigmask, nil)
}

//x:linkname sigset_all_exiting runtime.sigsetAllExiting
// sigset_all_exiting is used by sigblock(true) when a thread is
// exiting.
let mutable sigset_all_exiting = function() -> Sigset {
    let mutable res = sigset_all
    if GOOS == "linux" and iscgo {
        sigdelset(&res, 32)
        sigdelset(&res, 33)
        sigdelset(&res, 34)
    }
    return res
}()

// sigblock blocks signals in the current thread's signal mask.
// This is used to block signals while setting up and tearing down g
// when a non-Go thread calls a Go function. When a thread is exiting
// we use the sigsetAllExiting value, otherwise the OS specific
// definition of sigset_all is used.
// This is nosplit and nowritebarrierrec because it is called by needm
// which may be called on a non-Go thread with no g available.
//x:nosplit
//x:nowritebarrierrec
function sigblock(exiting: boolean) {
    if exiting {
        sigprocmask(SIG_SETMASK, &sigset_all_exiting, nil)
        return
    }
    sigprocmask(SIG_SETMASK, &sigset_all, nil)
}

// unblocksig removes sig from the current thread's signal mask.
// This is nosplit and nowritebarrierrec because it is called from
// dieFromSignal, which can be called by sigfwdgo while running in the
// signal handler, on the signal stack, with no g available.
//x:nosplit
//x:nowritebarrierrec
function unblocksig(sig: uint32) {
    let mutable set: Sigset = Sigset::zero()
    sigaddset(&set, sig as integer)
    sigprocmask(SIG_UNBLOCK, &set, nil)
}

//x:linkname minit_signals runtime.minitSignals
// minit_signals is called when initializing a new m to set the
// thread's alternate signal stack and signal mask.
function minit_signals() {
    minit_signal_stack()
    minit_signal_mask()
}

//x:linkname minit_signal_stack runtime.minitSignalStack
// minit_signal_stack is called when initializing a new m to set the
// alternate signal stack. If the alternate signal stack is not set
// for the thread (the normal case) then set the alternate signal
// stack to the gsignal stack. If the alternate signal stack is set
// for the thread (the case when a non-Go thread sets the alternate
// signal stack and then calls a Go function) then set the gsignal
// stack to the alternate signal stack. We also set the alternate
// signal stack to the gsignal stack if cgo is not used (regardless
// of whether it is already set). Record which choice was made in
// newSigstack, so that it can be undone in unminit.
function minit_signal_stack() {
    let mutable mp = getg_inner().m
    let mutable st = Stackt {}
    sigaltstack(nil, &st)
    if st.ss_flags & SS_DISABLE != 0 or not iscgo {
        signalstack(&mp.gsignal.stack)
        mp.new_sigstack = true
    } else {
        set_gsignal_stack(&st, &mp.go_sig_stack)
        mp.new_sigstack = false
    }
}

//x:linkname minit_signal_mask runtime.minitSignalMask
// minit_signal_mask is called when initializing a new m to set the
// thread's signal mask. When this is called all signals have been
// blocked for the thread.  This starts with m.sigmask, which was set
// either from initSigmask for a newly created thread or by calling
// sigsave if this is a non-Go thread calling a Go function. It
// removes all essential signals from the mask, thus causing those
// signals to not be blocked. Then it sets the thread's signal mask.
// After this is called the thread can receive signals.
function minit_signal_mask() {
    let mutable nmask = getg_inner().m.sigmask
    for i in 0..<sigtable.length() {
        if not blockable_sig(i as uint32) {
            sigdelset(&nmask, i)
        }
    }
    sigprocmask(SIG_SETMASK, &nmask, nil)
}

//x:linkname unminit_signals runtime.unminitSignals
// unminit_signals is called from dropm, via unminit, to undo the
// effect of calling minit on a non-Go thread.
//x:nosplit
function unminit_signals() {
    if getg_inner().m.new_sigstack {
        let mutable st = Stackt { ss_flags: SS_DISABLE }
        sigaltstack(&st, nil)
    } else {
        restore_gsignal_stack(&getg_inner().m.go_sig_stack)
    }
}

//x:linkname blockable_sig runtime.blockableSig
// blockable_sig reports whether sig may be blocked by the signal mask.
// We never want to block the signals marked _SigUnblock;
// these are the synchronous signals that turn into a Go panic.
// We never want to block the preemption signal if it is being used.
// In a Go program--not a c-archive/c-shared--we never want to block
// the signals marked _SigKill or _SigThrow, as otherwise it's possible
// for all running threads to block them and delay their delivery until
// we start a new thread. When linked into a C program we let the C code
// decide on the disposition of those signals.
function blockable_sig(sig: uint32) -> boolean {
    let flags = sigtable[sig].flags
    if flags & SIG_UNBLOCK_inner != 0 {
        return false
    }
    if sig == SIG_PREEMPT and PREEMPT_M_SUPPORTED_inner and debug.asyncpreemptoff == 0 {
        return false
    }
    if isarchive or islibrary {
        return true
    }
    return flags & (SIG_KILL | SIG_THROW) == 0
}

// GsignalStack saves the fields of the gsignal stack changed by
// setGsignalStack.
struct GsignalStack {
    stack: Stack,
    stackguard0: uintptr,
    stackguard1: uintptr,
    stktopsp: uintptr,
}

//x:linkname set_gsignal_stack runtime.setGsignalStack
// set_gsignal_stack sets the gsignal stack of the current m to an
// alternate signal stack returned from the sigaltstack system call.
// It saves the old values in *old for use by restoreGsignalStack.
// This is used when handling a signal if non-Go code has set the
// alternate signal stack.
//x:nosplit
//x:nowritebarrierrec
function set_gsignal_stack(st: &Stackt, mutable old: &GsignalStack) {
    let mutable gp = getg_inner()
    if old != nil {
        old.stack = gp.m.gsignal.stack
        old.stackguard0 = gp.m.gsignal.stackguard0
        old.stackguard1 = gp.m.gsignal.stackguard1
        old.stktopsp = gp.m.gsignal.stktopsp
    }
    let stsp = st.ss_sp as unsafe::Pointer as uintptr
    gp.m.gsignal.stack.lo = stsp
    gp.m.gsignal.stack.hi = stsp + st.ss_size
    gp.m.gsignal.stackguard0 = stsp + STACK_GUARD
    gp.m.gsignal.stackguard1 = stsp + STACK_GUARD
}

//x:linkname restore_gsignal_stack runtime.restoreGsignalStack
// restore_gsignal_stack restores the gsignal stack to the value it had
// before entering the signal handler.
//x:nosplit
//x:nowritebarrierrec
function restore_gsignal_stack(st: &GsignalStack) {
    let mutable gp = getg_inner().m.gsignal
    gp.stack = st.stack
    gp.stackguard0 = st.stackguard0
    gp.stackguard1 = st.stackguard1
    gp.stktopsp = st.stktopsp
}

// signalstack sets the current thread's alternate signal stack to s.
//x:nosplit
function signalstack(s: &Stack) {
    let mutable st = Stackt { ss_size: s.hi - s.lo }
    set_signalstack_sp(&st, s.lo)
    sigaltstack(&st, nil)
}

// setsigsegv is used on darwin/arm64 to fake a segmentation fault.
// This is exported via linkname to assembly in runtime/cgo.
//x:nosplit
//x:linkname setsigsegv runtime.setsigsegv
function setsigsegv(pc: uintptr) {
    let mutable gp = getg_inner()
    gp.sig = SIGSEGV
    gp.sigpc = pc
    gp.sigcode0 = SEGV_MAPERR
    gp.sigcode1 = 0
}
