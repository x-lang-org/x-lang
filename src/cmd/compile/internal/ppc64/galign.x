// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ppc64/galign.go
module ppc64

import cmd.compile.internal.ssagen
import cmd.internal.obj.ppc64
import internal.buildcfg

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &ppc64::linkppc64
    if buildcfg::goarch == "ppc64le" {
        arch.link_arch = &ppc64::linkppc64le
    }
    arch.regsp = ppc64::REGSP
    arch.maxwidth = 1 << 50
    arch.zero_range = zerorange
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = ssa_mark_moves
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
    arch.load_reg_result = load_reg_result
    arch.spill_arg_reg = spill_arg_reg
}
