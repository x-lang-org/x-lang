// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/wasm/obj.go
module wasm

import cmd.internal.sys
import cmd.link.internal.ld

export function init() -> (&sys::Arch, ld::Arch) {
    let the_arch = ld::Arch {
        funcalign: 16,
        maxalign: 32,
        minalign: 1,
        archinit: archinit,
        assign_address: assign_address,
        asmb: asmb,
        asmb2: asmb2,
        gentext: gentext,
    }
    return (sys::arch_wasm, the_arch)
}

function archinit(ctxt: &ld::Link) {
    if *ld::flag_round == -1 {
        *ld::flag_round = 4096
    }
    if *ld::flag_text_addr == -1 {
        *ld::flag_text_addr = 0
    }
}
