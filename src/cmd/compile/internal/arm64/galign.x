// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/arm64/galign.go
module arm64

import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.internal.obj.arm64

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &arm64::linkarm64
    arch.regsp = arm64::REGSP
    arch.maxwidth = 1 << 50
    arch.pad_frame = padframe
    arch.zero_range = zerorange
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = function(s: &ssagen::State, b: &ssa::Block) {
    }
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
    arch.load_reg_result = load_reg_result
    arch.spill_arg_reg = spill_arg_reg
}
