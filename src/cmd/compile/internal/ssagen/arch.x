// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssagen/arch.go
module ssagen

import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.types
import cmd.internal.obj

export let mutable arch = ArchInfo {}

export struct ArchInfo {
    export link_arch: &obj::LinkArch,
    export regsp: integer,
    export maxwidth: int64,
    export soft_float: boolean,
    export pad_frame: (int64) -> int64,
    export zero_range: (&objw::Progs, &obj::Prog, int64, int64, &uint32) -> &obj::Prog,
    export ginsnop: (&objw::Progs) -> &obj::Prog,
    export ssa_mark_moves: (&State, &ssa::Block) -> unit,
    export ssa_gen_value: (&State, &ssa::Value) -> unit,
    export ssa_gen_block: (&State, &ssa::Block, &ssa::Block) -> unit,
    export load_reg_result: (&State, &ssa::Func, &types::Type, int16, &ir::Name, int64) -> &obj::Prog,
    export spill_arg_reg: (&objw::Progs, &obj::Prog, &ssa::Func, &types::Type, int16, &ir::Name, int64) -> &obj::Prog,
}
