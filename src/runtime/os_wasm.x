// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_wasm.go
module runtime

import internal.runtime.atomic
import unsafe

function osinit() {
    phys_page_size = 64 * 1024
    init_bloc()
    bloc_max = (current_memory() as uintptr) * phys_page_size
    num_cpu_startup = get_cpu_count()
    getg().m.procid = 2
}

//go:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    return 1
}

const SIGSEGV = 0xb

function sigpanic() {
    let mutable gp = getg()
    if not canpanic() {
        throw("unexpected signal during runtime execution")
    }
    gp.sig = SIGSEGV
    panicmem()
}

//go:linkname exit_thread runtime.exitThread
// func exitThread(wait *uint32)
// FIXME: wasm doesn't have atomic yet
extern function exit_thread(wait: &atomic::Uint32)

struct MOS {}

extern function osyield()

//go:nosplit
function osyield_no_g() {
    osyield()
}

struct Sigset {}

// Called to initialize a new m (including the bootstrap m).
// Called on the parent thread (main thread in case of bootstrap), can allocate memory.
function mpreinit(mutable mp: &M) {
    mp.gsignal = malg(32 * 1024)
    mp.gsignal.m = mp
}

//go:nosplit
function usleep_no_g(usec: uint32) {
    usleep(usec)
}

//go:nosplit
function sigsave(p: &Sigset) {
}

//go:nosplit
function msigrestore(sigmask: Sigset) {
}

//go:linkname clear_signal_handlers runtime.clearSignalHandlers
//go:nosplit
//go:nowritebarrierrec
function clear_signal_handlers() {
}

//go:nosplit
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
function mdestroy(mp: &M) {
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
//go:nowritebarrier
function newosproc(mp: &M) {
    throw("newosproc: not implemented")
}

// Do nothing on WASM platform, always return EPIPE to caller.
//go:linkname os_sigpipe os.sigpipe
function os_sigpipe() {
}

//go:linkname syscall_now syscall.now
function syscall_now() -> (int64, int32) {
    let mutable sec: int64 = 0
    let mutable nsec: int32 = 0
    (sec, nsec, _) = time_now()
    return (sec, nsec)
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}

// GsignalStack is unused on js.
struct GsignalStack {}

const PREEMPT_M_SUPPORTED = false

//go:linkname preempt_m runtime.preemptM
function preempt_m(mp: &M) {
}

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
//go:nosplit
function getfp() -> uintptr {
    return 0
}

//go:linkname set_process_cpu_profiler runtime.setProcessCPUProfiler
function set_process_cpu_profiler(hz: int32) {
}

//go:linkname set_thread_cpu_profiler runtime.setThreadCPUProfiler
function set_thread_cpu_profiler(hz: int32) {
}

function sigdisable(_: uint32) {
}

function sigenable(_: uint32) {
}

function sigignore(_: uint32) {
}

// Stubs so tests can link correctly. These should never be called.
function open(name: &byte, mode: int32, perm: int32) -> int32 {
    panic("not implemented")
}

function closefd(fd: int32) -> int32 {
    panic("not implemented")
}

function read(fd: int32, p: unsafe::Pointer, n: int32) -> int32 {
    panic("not implemented")
}
