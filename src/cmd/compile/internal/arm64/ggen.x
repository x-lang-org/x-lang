// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/arm64/ggen.go
module arm64

import cmd.compile.internal.objw
import cmd.internal.obj
import cmd.internal.obj.arm64

function padframe(mutable frame: int64) -> int64 {
    if frame % 16 != 0 {
        frame += 16 - frame % 16
    }
    return frame
}

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, mutable off: int64, mutable cnt: int64, _: &uint32) -> &obj::Prog {
    if cnt % 8 != 0 {
        panic("zeroed region not aligned")
    }
    off += 8
    while cnt >= 16 and off < 512 {
        p = pp.append(p, arm64::ASTP, obj::TYPE_REGREG, arm64::REGZERO, arm64::REGZERO, obj::TYPE_MEM, arm64::REGSP, off)
        off += 16
        cnt -= 16
    }
    while cnt != 0 {
        p = pp.append(p, arm64::AMOVD, obj::TYPE_REG, arm64::REGZERO, 0, obj::TYPE_MEM, arm64::REGSP, off)
        off += 8
        cnt -= 8
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let mutable p = pp.prog(arm64::AHINT)
    p.from.type = obj::TYPE_CONST
    return p
}
