// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/reassign_consistency_check.go
module ir

import cmd.compile.internal.base
import cmd.internal.src
import fmt
import path.filepath
import strings

// check_static_value_result compares the result from ReassignOracle.StaticValue
// with the corresponding result from ir.StaticValue to make sure they agree.
// This method is called only when turned on via build tag.
function check_static_value_result(n: Node, newres: Node) {
    let oldres = static_value(n)
    if oldres != newres {
        base::fatalf("%s: new/old static value disagreement on %v:\nnew=%v\nold=%v", fmt_full_pos(n.pos()), n, newres, oldres)
    }
}

// check_reassigned_result compares the result from ReassignOracle.Reassigned
// with the corresponding result from ir.Reassigned to make sure they agree.
// This method is called only when turned on via build tag.
function check_reassigned_result(mutable n: &Name, newres: boolean) {
    let origres = reassigned(n)
    if newres != origres {
        base::fatalf("%s: new/old reassigned disagreement on %v (class %s) newres=%v oldres=%v", fmt_full_pos(n.mini_expr.mini_node.pos()), n, n.class.string(), newres, origres)
    }
}

// fmt_full_pos returns a verbose dump for pos p, including inlines.
function fmt_full_pos(p: src::XPos) -> string {
    let mutable sb = strings::Builder {}
    let mutable sep = ""
    base::ctxt.all_pos(p, function(pos: src::Pos) {
        sb.write_string(sep)
        sep = "|"
        let file = filepath::base(pos.filename())
        fmt::fprintf(&sb, "%s:%d:%d", file, pos.lico.line(), pos.lico.col())
    })
    return sb.string()
}
