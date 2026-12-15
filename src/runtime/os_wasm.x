// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/os_wasm.x
module runtime

import internal.runtime.atomic
import unsafe

function osinit() {
    phys_page_size_inner = 64 * 1024
    init_bloc()
    bloc_max = (current_memory() as uintptr) * phys_page_size_inner
    num_cpu_startup = get_cpu_count()
    getg_inner().m.procid = 2
}

//x:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    return 1
}

const SIGSEGV = 0xb

function sigpanic() {
    let mutable gp = getg_inner()
    if not canpanic() {
        throw("unexpected signal during runtime execution")
    }
    gp.sig = SIGSEGV
    panicmem()
}

//x:linkname exit_thread runtime.exitThread
// func exitThread(wait *uint32)
// FIXME: wasm doesn't have atomic yet
extern function exit_thread(wait: &atomic::Uint32)

struct MOS {}

extern function osyield()

//x:nosplit
function osyield_no_g() {
    osyield()
}

struct Sigset {}

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M_inner) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
}

//x:nosplit
function usleep_no_g(usec: uint32) {
    usleep_inner(usec)
}

//x:nosplit
function sigsave(p: &Sigset) {
}

//x:nosplit
function msigrestore(sigmask: Sigset) {
}

//x:linkname clear_signal_handlers runtime.clearSignalHandlers
//x:nosplit
//x:nowritebarrierrec
function clear_signal_handlers() {
}

//x:nosplit
function sigblock(exiting: boolean) {
}

// Called to initialize a new m (including the bootstrap m).
// Called on the new thread, cannot allocate memory.
function minit() {
}

// Called from dropm to undo the effect of an minit.
function unminit() {
}

// Called from exitm, but not from drop, to undo the effect of thread-owned
// resources in minit, semacreate, or elsewhere. Do not take locks after calling this.
function mdestroy(mp: &M_inner) {
}

// wasm has no signals
const NSIG = 0

function signame(sig: uint32) -> string {
    return ""
}

function crash() {
    abort()
}

function initsig(preinit: boolean) {
}

// May run with m.p==nil, so write barriers are not allowed.
//x:nowritebarrier
function newosproc(mp: &M_inner) {
    throw("newosproc: not implemented")
}

// Do nothing on WASM platform, always return EPIPE to caller.
//x:linkname os_sigpipe os.sigpipe
function os_sigpipe() {
}

//x:linkname syscall_now syscall.now
function syscall_now() -> (int64, int32) {
    let mutable sec: int64 = 0
    let mutable nsec: int32 = 0
    (sec, nsec, _) = time_now()
    return (sec, nsec)
}

//x:nosplit
function cputicks_inner() -> int64 {
    return nanotime_inner()
}

// GsignalStack is unused on js.
struct GsignalStack {}

const PREEMPT_M_SUPPORTED_inner = false

//x:linkname preempt_m runtime.preemptM
function preempt_m(mp: &M_inner) {
}

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
//x:nosplit
function getfp() -> uintptr {
    return 0
}

//x:linkname set_process_cpu_profiler runtime.setProcessCPUProfiler
function set_process_cpu_profiler(hz: int32) {
}

//x:linkname set_thread_cpu_profiler runtime.setThreadCPUProfiler
function set_thread_cpu_profiler(hz: int32) {
}

function sigdisable(_: uint32) {
}

function sigenable(_: uint32) {
}

function sigignore(_: uint32) {
}

//x:linkname open_inner runtime.open
// Stubs so tests can link correctly. These should never be called.
function open_inner(name: &byte, mode: int32, perm: int32) -> int32 {
    panic("not implemented")
}

function closefd(fd: int32) -> int32 {
    panic("not implemented")
}

//x:linkname read_inner runtime.read
function read_inner(fd: int32, p: unsafe::Pointer, n: int32) -> int32 {
    panic("not implemented")
}
