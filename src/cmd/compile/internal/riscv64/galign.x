// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/riscv64/galign.x
module riscv64

import cmd.compile.internal.ssagen
import cmd.internal.obj.riscv

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &riscv::link_riscv64
    arch.regsp = riscv::REG_SP
    arch.maxwidth = 1 << 50
    arch.ginsnop = ginsnop
    arch.zero_range = zero_range
    arch.ssa_mark_moves = ssa_mark_moves
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
    arch.load_reg_result = load_reg_result
    arch.spill_arg_reg = spill_arg_reg
}
