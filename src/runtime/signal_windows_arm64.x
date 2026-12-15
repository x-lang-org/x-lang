// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/signal_windows_arm64.x
module runtime

import internal.runtime.syscall.windows
import unsafe as _

//x:linkname prepare_context_for_sig_resume runtime.prepareContextForSigResume
function prepare_context_for_sig_resume(mutable c: &windows::Context) {
    c.x[0] = c.x_sp
    c.x[1] = c.pc
}

function dumpregs(r: &windows::Context) {
    print("r0   ", r.x[0] as hex, "\n")
    print("r1   ", r.x[1] as hex, "\n")
    print("r2   ", r.x[2] as hex, "\n")
    print("r3   ", r.x[3] as hex, "\n")
    print("r4   ", r.x[4] as hex, "\n")
    print("r5   ", r.x[5] as hex, "\n")
    print("r6   ", r.x[6] as hex, "\n")
    print("r7   ", r.x[7] as hex, "\n")
    print("r8   ", r.x[8] as hex, "\n")
    print("r9   ", r.x[9] as hex, "\n")
    print("r10  ", r.x[10] as hex, "\n")
    print("r11  ", r.x[11] as hex, "\n")
    print("r12  ", r.x[12] as hex, "\n")
    print("r13  ", r.x[13] as hex, "\n")
    print("r14  ", r.x[14] as hex, "\n")
    print("r15  ", r.x[15] as hex, "\n")
    print("r16  ", r.x[16] as hex, "\n")
    print("r17  ", r.x[17] as hex, "\n")
    print("r18  ", r.x[18] as hex, "\n")
    print("r19  ", r.x[19] as hex, "\n")
    print("r20  ", r.x[20] as hex, "\n")
    print("r21  ", r.x[21] as hex, "\n")
    print("r22  ", r.x[22] as hex, "\n")
    print("r23  ", r.x[23] as hex, "\n")
    print("r24  ", r.x[24] as hex, "\n")
    print("r25  ", r.x[25] as hex, "\n")
    print("r26  ", r.x[26] as hex, "\n")
    print("r27  ", r.x[27] as hex, "\n")
    print("r28  ", r.x[28] as hex, "\n")
    print("r29  ", r.x[29] as hex, "\n")
    print("lr   ", r.x[30] as hex, "\n")
    print("sp   ", r.x_sp as hex, "\n")
    print("pc   ", r.pc as hex, "\n")
    print("cpsr ", r.cpsr as hex, "\n")
}
