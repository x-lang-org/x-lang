// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/signal_windows_amd64.x
module runtime

import internal.runtime.syscall.windows
import unsafe as _

//x:linkname prepare_context_for_sig_resume runtime.prepareContextForSigResume
function prepare_context_for_sig_resume(mutable c: &windows::Context) {
    c.r8 = c.rsp
    c.r9 = c.rip
}

function dumpregs(r: &windows::Context) {
    print("rax     ", r.rax as hex, "\n")
    print("rbx     ", r.rbx as hex, "\n")
    print("rcx     ", r.rcx as hex, "\n")
    print("rdx     ", r.rdx as hex, "\n")
    print("rdi     ", r.rdi as hex, "\n")
    print("rsi     ", r.rsi as hex, "\n")
    print("rbp     ", r.rbp as hex, "\n")
    print("rsp     ", r.rsp as hex, "\n")
    print("r8      ", r.r8 as hex, "\n")
    print("r9      ", r.r9 as hex, "\n")
    print("r10     ", r.r10 as hex, "\n")
    print("r11     ", r.r11 as hex, "\n")
    print("r12     ", r.r12 as hex, "\n")
    print("r13     ", r.r13 as hex, "\n")
    print("r14     ", r.r14 as hex, "\n")
    print("r15     ", r.r15 as hex, "\n")
    print("rip     ", r.rip as hex, "\n")
    print("rflags  ", r.e_flags as hex, "\n")
    print("cs      ", r.seg_cs as hex, "\n")
    print("fs      ", r.seg_fs as hex, "\n")
    print("gs      ", r.seg_gs as hex, "\n")
}
