// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/x86/galign.go
module x86

import cmd.compile.internal.base
import cmd.compile.internal.ssagen
import cmd.internal.obj.x86
import fmt
import internal.buildcfg
import os

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &x86::link386
    arch.regsp = x86::REGSP
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
    arch.maxwidth = (1 << 32) - 1
    {
        let v = buildcfg::go386
        when v is {
            "sse2" => {
            }
            "softfloat" => {
                arch.soft_float = true
            }
            "387" => {
                fmt::fprintf(os::stderr, "unsupported setting GO386=387. Consider using GO386=softfloat instead.\n")
                base::exit(1)
            }
            _ => {
                fmt::fprintf(os::stderr, "unsupported setting GO386=%s\n", v)
                base::exit(1)
            }
        }
    }
    arch.zero_range = zerorange
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = ssa_mark_moves
}
