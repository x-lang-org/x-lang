// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/s390x/galign.go
module s390x

import cmd.compile.internal.ssagen
import cmd.internal.obj.s390x

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &s390x::links390x
    arch.regsp = s390x::REGSP
    arch.maxwidth = 1 << 50
    arch.zero_range = zerorange
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = ssa_mark_moves
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
    arch.load_reg_result = load_reg_result
    arch.spill_arg_reg = spill_arg_reg
}
