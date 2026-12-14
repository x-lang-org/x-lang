// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/export_unix_test.go
module runtime

import unsafe

//go:linkname nonblocking_pipe runtime.NonblockingPipe
export let nonblocking_pipe = nonblocking_pipe_inner

//go:linkname fcntl runtime.Fcntl
export let fcntl = fcntl_inner

//go:linkname closeonexec runtime.Closeonexec
export let closeonexec = closeonexec_inner

function sigismember(mask: &Sigset, i: integer) -> boolean {
    let mutable clear = *mask
    sigdelset(&clear, i)
    return clear != *mask
}

//go:linkname sigisblocked runtime.Sigisblocked
export function sigisblocked(i: integer) -> boolean {
    let mutable sigmask: Sigset = Sigset::zero()
    sigprocmask(SIG_SETMASK, nil, &sigmask)
    return sigismember(&sigmask, i)
}

export alias M = M_inner

//go:linkname wait_for_sigusr1_inner runtime.waitForSigusr1
let mutable wait_for_sigusr1_inner: struct { rdpipe: int32, wrpipe: int32, m_id: int64 }

//go:linkname wait_for_sigusr1 runtime.WaitForSigusr1
// wait_for_sigusr1 blocks until a SIGUSR1 is received. It calls ready
// when it is set up to receive SIGUSR1. The ready function should
// cause a SIGUSR1 to be sent. The r and w arguments are a pipe that
// the signal handler can use to report when the signal is received.
// Once SIGUSR1 is received, it returns the ID of the current M and
// the ID of the M the SIGUSR1 was received on. If the caller writes
// a non-zero byte to w, WaitForSigusr1 returns immediately with -1, -1.
export function wait_for_sigusr1(r: int32, w: int32, ready: (&M) -> unit) -> (int64, int64) {
    lock_os_thread_inner()
    unblocksig(SIGUSR1)
    wait_for_sigusr1_inner.rdpipe = r
    wait_for_sigusr1_inner.wrpipe = w
    let mp = getg_inner().m
    test_sigusr1 = wait_for_sigusr1_callback
    ready(mp)
    entersyscallblock()
    let mutable b: byte = 0
    read_inner(wait_for_sigusr1_inner.rdpipe, noescape((&b) as unsafe::Pointer), 1)
    exitsyscall_inner()
    let got_m = wait_for_sigusr1_inner.m_id
    test_sigusr1 = nil
    unlock_os_thread_inner()
    if b != 0 {
        return (-1, -1)
    }
    return (mp.id, got_m)
}

//go:linkname wait_for_sigusr1_callback runtime.waitForSigusr1Callback
// wait_for_sigusr1_callback is called from the signal handler during
// WaitForSigusr1. It must not have write barriers because there may
// not be a P.
//go:nowritebarrierrec
function wait_for_sigusr1_callback(gp: &G_inner) -> boolean {
    if gp == nil or gp.m == nil {
        wait_for_sigusr1_inner.m_id = -1
    } else {
        wait_for_sigusr1_inner.m_id = gp.m.id
    }
    let mutable b = 0 as byte
    write_inner(wait_for_sigusr1_inner.wrpipe as uintptr, noescape((&b) as unsafe::Pointer), 1)
    return true
}

//go:linkname send_sigusr1 runtime.SendSigusr1
// send_sigusr1 sends SIGUSR1 to mp.
export function send_sigusr1(mp: &M) {
    signal_m(mp, SIGUSR1)
}

export const O_WRONLY = O_WRONLY_inner

export const O_CREAT = O_CREAT_inner

export const O_TRUNC = O_TRUNC_inner
