// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/universe.go
module typecheck

import go.constant
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src

let mutable okfor: [[boolean]; 150] = ([[boolean]; 150])::zero()

let mutable okforeq: [boolean; 37] = ([boolean; 37])::zero()

let mutable okforadd: [boolean; 37] = ([boolean; 37])::zero()

let mutable okforand: [boolean; 37] = ([boolean; 37])::zero()

let mutable okfornone: [boolean; 37] = ([boolean; 37])::zero()

let mutable okforbool: [boolean; 37] = ([boolean; 37])::zero()

let mutable okforcap: [boolean; 37] = ([boolean; 37])::zero()

let mutable okforlen: [boolean; 37] = ([boolean; 37])::zero()

let mutable okforarith: [boolean; 37] = ([boolean; 37])::zero()

let mutable builtin_funcs: [struct { name: string, op: ir::Op }; 18] = [
    struct { name: string, op: ir::Op } { name: "append", op: ir::OAPPEND },
    struct { name: string, op: ir::Op } { name: "cap", op: ir::OCAP },
    struct { name: string, op: ir::Op } { name: "clear", op: ir::OCLEAR },
    struct { name: string, op: ir::Op } { name: "close", op: ir::OCLOSE },
    struct { name: string, op: ir::Op } { name: "complex", op: ir::OCOMPLEX },
    struct { name: string, op: ir::Op } { name: "copy", op: ir::OCOPY },
    struct { name: string, op: ir::Op } { name: "delete", op: ir::ODELETE },
    struct { name: string, op: ir::Op } { name: "imag", op: ir::OIMAG },
    struct { name: string, op: ir::Op } { name: "len", op: ir::OLEN },
    struct { name: string, op: ir::Op } { name: "make", op: ir::OMAKE },
    struct { name: string, op: ir::Op } { name: "max", op: ir::OMAX },
    struct { name: string, op: ir::Op } { name: "min", op: ir::OMIN },
    struct { name: string, op: ir::Op } { name: "new", op: ir::ONEW },
    struct { name: string, op: ir::Op } { name: "panic", op: ir::OPANIC },
    struct { name: string, op: ir::Op } { name: "print", op: ir::OPRINT },
    struct { name: string, op: ir::Op } { name: "println", op: ir::OPRINTLN },
    struct { name: string, op: ir::Op } { name: "real", op: ir::OREAL },
    struct { name: string, op: ir::Op } { name: "recover", op: ir::ORECOVER }
]

let mutable unsafe_funcs: [struct { name: string, op: ir::Op }; 5] = [
    struct { name: string, op: ir::Op } { name: "Add", op: ir::OUNSAFEADD },
    struct { name: string, op: ir::Op } { name: "Slice", op: ir::OUNSAFESLICE },
    struct { name: string, op: ir::Op } { name: "SliceData", op: ir::OUNSAFESLICEDATA },
    struct { name: string, op: ir::Op } { name: "String", op: ir::OUNSAFESTRING },
    struct { name: string, op: ir::Op } { name: "StringData", op: ir::OUNSAFESTRINGDATA }
]

// init_universe initializes the universe block.
export function init_universe() {
    types::init_types(function(mutable sym: &types::Sym, typ: &types::Type) -> types::Object {
        let mutable n = ir::new_decl_name_at(src::no_x_pos, ir::OTYPE, sym)
        n.mini_expr.set_type(typ)
        n.mini_expr.mini_node.set_typecheck(1)
        sym.def = n
        return n
    })
    for s in &builtin_funcs {
        ir::new_builtin(types::builtin_pkg.lookup(s.name), s.op)
    }
    for s in &unsafe_funcs {
        ir::new_builtin(types::unsafe_pkg.lookup(s.name), s.op)
    }
    let mutable s = types::builtin_pkg.lookup("true")
    s.def = ir::new_const_at(src::no_x_pos, s, types::untyped_bool, constant::make_bool(true))
    s = types::builtin_pkg.lookup("false")
    s.def = ir::new_const_at(src::no_x_pos, s, types::untyped_bool, constant::make_bool(false))
    s = lookup("_")
    types::blank_sym = s
    ir::blank_node = ir::new_name_at(src::no_x_pos, s, types::types[types::TBLANK])
    s.def = ir::blank_node
    s = types::builtin_pkg.lookup("_")
    s.def = ir::new_name_at(src::no_x_pos, s, types::types[types::TBLANK])
    s = types::builtin_pkg.lookup("nil")
    s.def = nod_nil()
    {
        let mutable et = 0 as types::Kind
        while et < types::NTYPE {
            if types::is_int[et] or et == types::TIDEAL {
                okforeq[et] = true
                types::is_ordered[et] = true
                okforarith[et] = true
                okforadd[et] = true
                okforand[et] = true
                ir::ok_for_const[et] = true
                types::is_simple[et] = true
            }
            if types::is_float[et] {
                okforeq[et] = true
                types::is_ordered[et] = true
                okforadd[et] = true
                okforarith[et] = true
                ir::ok_for_const[et] = true
                types::is_simple[et] = true
            }
            if types::is_complex[et] {
                okforeq[et] = true
                okforadd[et] = true
                okforarith[et] = true
                ir::ok_for_const[et] = true
                types::is_simple[et] = true
            }
            et += 1
        }
    }
    types::is_simple[types::TBOOL] = true
    okforadd[types::TSTRING] = true
    okforbool[types::TBOOL] = true
    okforcap[types::TARRAY] = true
    okforcap[types::TCHAN] = true
    okforcap[types::TSLICE] = true
    ir::ok_for_const[types::TBOOL] = true
    ir::ok_for_const[types::TSTRING] = true
    okforlen[types::TARRAY] = true
    okforlen[types::TCHAN] = true
    okforlen[types::TMAP] = true
    okforlen[types::TSLICE] = true
    okforlen[types::TSTRING] = true
    okforeq[types::TPTR] = true
    okforeq[types::TUNSAFEPTR] = true
    okforeq[types::TINTER] = true
    okforeq[types::TCHAN] = true
    okforeq[types::TSTRING] = true
    okforeq[types::TBOOL] = true
    okforeq[types::TMAP] = true
    okforeq[types::TFUNC] = true
    okforeq[types::TSLICE] = true
    okforeq[types::TARRAY] = true
    okforeq[types::TSTRUCT] = true
    types::is_ordered[types::TSTRING] = true
    for i in 0..<okfor.length() {
        okfor[i] = okfornone[..]
    }
    okfor[ir::OADD] = okforadd[..]
    okfor[ir::OAND] = okforand[..]
    okfor[ir::OANDAND] = okforbool[..]
    okfor[ir::OANDNOT] = okforand[..]
    okfor[ir::ODIV] = okforarith[..]
    okfor[ir::OEQ] = okforeq[..]
    okfor[ir::OGE] = types::is_ordered[..]
    okfor[ir::OGT] = types::is_ordered[..]
    okfor[ir::OLE] = types::is_ordered[..]
    okfor[ir::OLT] = types::is_ordered[..]
    okfor[ir::OMOD] = okforand[..]
    okfor[ir::OMUL] = okforarith[..]
    okfor[ir::ONE] = okforeq[..]
    okfor[ir::OOR] = okforand[..]
    okfor[ir::OOROR] = okforbool[..]
    okfor[ir::OSUB] = okforarith[..]
    okfor[ir::OXOR] = okforand[..]
    okfor[ir::OLSH] = okforand[..]
    okfor[ir::ORSH] = okforand[..]
    okfor[ir::OBITNOT] = okforand[..]
    okfor[ir::ONEG] = okforarith[..]
    okfor[ir::ONOT] = okforbool[..]
    okfor[ir::OPLUS] = okforarith[..]
    okfor[ir::OCAP] = okforcap[..]
    okfor[ir::OLEN] = okforlen[..]
}
