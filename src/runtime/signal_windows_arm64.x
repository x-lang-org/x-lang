// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_windows_arm64.go
module runtime

import internal.runtime.syscall.windows
import unsafe as _

//go:linkname prepare_context_for_sig_resume runtime.prepareContextForSigResume
function prepare_context_for_sig_resume(mutable c: &windows::Context) {
    c.x[0] = c.x_sp
    c.x[1] = c.pc
}

function dumpregs(r: &windows::Context) {
    print("r0   ", r.x[0] as Hex, "\n")
    print("r1   ", r.x[1] as Hex, "\n")
    print("r2   ", r.x[2] as Hex, "\n")
    print("r3   ", r.x[3] as Hex, "\n")
    print("r4   ", r.x[4] as Hex, "\n")
    print("r5   ", r.x[5] as Hex, "\n")
    print("r6   ", r.x[6] as Hex, "\n")
    print("r7   ", r.x[7] as Hex, "\n")
    print("r8   ", r.x[8] as Hex, "\n")
    print("r9   ", r.x[9] as Hex, "\n")
    print("r10  ", r.x[10] as Hex, "\n")
    print("r11  ", r.x[11] as Hex, "\n")
    print("r12  ", r.x[12] as Hex, "\n")
    print("r13  ", r.x[13] as Hex, "\n")
    print("r14  ", r.x[14] as Hex, "\n")
    print("r15  ", r.x[15] as Hex, "\n")
    print("r16  ", r.x[16] as Hex, "\n")
    print("r17  ", r.x[17] as Hex, "\n")
    print("r18  ", r.x[18] as Hex, "\n")
    print("r19  ", r.x[19] as Hex, "\n")
    print("r20  ", r.x[20] as Hex, "\n")
    print("r21  ", r.x[21] as Hex, "\n")
    print("r22  ", r.x[22] as Hex, "\n")
    print("r23  ", r.x[23] as Hex, "\n")
    print("r24  ", r.x[24] as Hex, "\n")
    print("r25  ", r.x[25] as Hex, "\n")
    print("r26  ", r.x[26] as Hex, "\n")
    print("r27  ", r.x[27] as Hex, "\n")
    print("r28  ", r.x[28] as Hex, "\n")
    print("r29  ", r.x[29] as Hex, "\n")
    print("lr   ", r.x[30] as Hex, "\n")
    print("sp   ", r.x_sp as Hex, "\n")
    print("pc   ", r.pc as Hex, "\n")
    print("cpsr ", r.cpsr as Hex, "\n")
}
