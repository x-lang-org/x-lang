// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/signal_windows_386.x
module runtime

import internal.runtime.syscall.windows
import unsafe as _

//x:linkname prepare_context_for_sig_resume runtime.prepareContextForSigResume
function prepare_context_for_sig_resume(mutable c: &windows::Context) {
    c.edx = c.esp
    c.ecx = c.eip
}

function dumpregs(r: &windows::Context) {
    print("eax     ", r.eax as hex, "\n")
    print("ebx     ", r.ebx as hex, "\n")
    print("ecx     ", r.ecx as hex, "\n")
    print("edx     ", r.edx as hex, "\n")
    print("edi     ", r.edi as hex, "\n")
    print("esi     ", r.esi as hex, "\n")
    print("ebp     ", r.ebp as hex, "\n")
    print("esp     ", r.esp as hex, "\n")
    print("eip     ", r.eip as hex, "\n")
    print("eflags  ", r.e_flags as hex, "\n")
    print("cs      ", r.seg_cs as hex, "\n")
    print("fs      ", r.seg_fs as hex, "\n")
    print("gs      ", r.seg_gs as hex, "\n")
}
