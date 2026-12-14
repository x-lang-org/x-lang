// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/riscv64/ggen.go
module riscv64

import cmd.compile.internal.base
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.riscv

function zero_range(mutable pp: &objw::Progs, mutable p: &obj::Prog, mutable off: int64, mutable cnt: int64, _: &uint32) -> &obj::Prog {
    if cnt % (types::ptr_size as int64) != 0 {
        panic("zeroed region not aligned")
    }
    off += base::ctxt.arch.arch.fixed_frame_size
    while cnt != 0 {
        p = pp.append(p, riscv::AMOV, obj::TYPE_REG, riscv::REG_ZERO, 0, obj::TYPE_MEM, riscv::REG_SP, off)
        cnt -= types::ptr_size as int64
        off += types::ptr_size as int64
    }
    return p
}
