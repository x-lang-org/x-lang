// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/arm/galign.x
module arm

import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.internal.obj.arm
import internal.buildcfg

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &arm::linkarm
    arch.regsp = arm::REGSP
    arch.maxwidth = (1 << 32) - 1
    arch.soft_float = buildcfg::goarm.soft_float
    arch.zero_range = zerorange
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = function(s: &ssagen::State, b: &ssa::Block) {
    }
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
}
