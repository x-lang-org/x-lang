// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_windows_amd64.go
module runtime

import internal.runtime.syscall.windows
import unsafe as _

//go:linkname prepare_context_for_sig_resume runtime.prepareContextForSigResume
function prepare_context_for_sig_resume(mutable c: &windows::Context) {
    c.r8 = c.rsp
    c.r9 = c.rip
}

function dumpregs(r: &windows::Context) {
    print("rax     ", r.rax as Hex, "\n")
    print("rbx     ", r.rbx as Hex, "\n")
    print("rcx     ", r.rcx as Hex, "\n")
    print("rdx     ", r.rdx as Hex, "\n")
    print("rdi     ", r.rdi as Hex, "\n")
    print("rsi     ", r.rsi as Hex, "\n")
    print("rbp     ", r.rbp as Hex, "\n")
    print("rsp     ", r.rsp as Hex, "\n")
    print("r8      ", r.r8 as Hex, "\n")
    print("r9      ", r.r9 as Hex, "\n")
    print("r10     ", r.r10 as Hex, "\n")
    print("r11     ", r.r11 as Hex, "\n")
    print("r12     ", r.r12 as Hex, "\n")
    print("r13     ", r.r13 as Hex, "\n")
    print("r14     ", r.r14 as Hex, "\n")
    print("r15     ", r.r15 as Hex, "\n")
    print("rip     ", r.rip as Hex, "\n")
    print("rflags  ", r.e_flags as Hex, "\n")
    print("cs      ", r.seg_cs as Hex, "\n")
    print("fs      ", r.seg_fs as Hex, "\n")
    print("gs      ", r.seg_gs as Hex, "\n")
}
