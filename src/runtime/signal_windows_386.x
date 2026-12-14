// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_windows_386.go
module runtime

import internal.runtime.syscall.windows
import unsafe as _

//go:linkname prepare_context_for_sig_resume runtime.prepareContextForSigResume
function prepare_context_for_sig_resume(mutable c: &windows::Context) {
    c.edx = c.esp
    c.ecx = c.eip
}

function dumpregs(r: &windows::Context) {
    print("eax     ", r.eax as Hex, "\n")
    print("ebx     ", r.ebx as Hex, "\n")
    print("ecx     ", r.ecx as Hex, "\n")
    print("edx     ", r.edx as Hex, "\n")
    print("edi     ", r.edi as Hex, "\n")
    print("esi     ", r.esi as Hex, "\n")
    print("ebp     ", r.ebp as Hex, "\n")
    print("esp     ", r.esp as Hex, "\n")
    print("eip     ", r.eip as Hex, "\n")
    print("eflags  ", r.e_flags as Hex, "\n")
    print("cs      ", r.seg_cs as Hex, "\n")
    print("fs      ", r.seg_fs as Hex, "\n")
    print("gs      ", r.seg_gs as Hex, "\n")
}
