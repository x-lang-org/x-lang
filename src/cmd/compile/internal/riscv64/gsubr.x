// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/riscv64/gsubr.go
module riscv64

import cmd.compile.internal.objw
import cmd.internal.obj
import cmd.internal.obj.riscv

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let mutable p = pp.prog(riscv::AADD)
    p.from.type = obj::TYPE_CONST
    p.reg = riscv::REG_ZERO
    p.to = obj::Addr { type: obj::TYPE_REG, reg: riscv::REG_ZERO }
    return p
}
