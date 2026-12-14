// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/temp.go
module walk

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types

// init_stack_temp appends statements to init to initialize the given
// temporary variable to val, and then returns the expression &tmp.
function init_stack_temp(init: &ir::Nodes, mutable tmp: &ir::Name, val: ir::Node) -> &ir::AddrExpr {
    if val != nil and not types::identical(tmp.mini_expr.type(), val.type()) {
        base::fatalf("bad initial value for %L: %L", tmp, val)
    }
    append_walk_stmt(init, ir::new_assign_stmt(base::pos, tmp, val))
    return assert_as<&ir::AddrExpr>(typecheck::expr(typecheck::nod_addr(tmp)))
}

// stack_temp_addr returns the expression &tmp, where tmp is a newly
// allocated temporary variable of the given type. Statements to
// zero-initialize tmp are appended to init.
function stack_temp_addr(init: &ir::Nodes, typ: &types::Type) -> &ir::AddrExpr {
    let mutable n = typecheck::temp_at(base::pos, ir::cur_func, typ)
    n.set_non_mergeable(true)
    return init_stack_temp(init, n, nil)
}

// stack_buf_addr returns the expression &tmp, where tmp is a newly
// allocated temporary variable of type [len]elem. This variable is
// initialized, and elem must not contain pointers.
function stack_buf_addr(len: int64, mutable elem: &types::Type) -> &ir::AddrExpr {
    if elem.has_pointers() {
        base::fatalf_at(base::pos, "%v has pointers", elem)
    }
    let tmp = typecheck::temp_at(base::pos, ir::cur_func, types::new_array(elem, len))
    return assert_as<&ir::AddrExpr>(typecheck::expr(typecheck::nod_addr(tmp)))
}
