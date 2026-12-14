// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/mips64/galign.go
module mips64

import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.internal.obj.mips
import internal.buildcfg

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &mips::linkmips64
    if buildcfg::goarch == "mips64le" {
        arch.link_arch = &mips::linkmips64le
    }
    arch.regsp = mips::REGSP
    arch.maxwidth = 1 << 50
    arch.soft_float = buildcfg::gomips64 == "softfloat"
    arch.zero_range = zerorange
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = function(s: &ssagen::State, b: &ssa::Block) {
    }
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
}
