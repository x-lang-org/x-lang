// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/texpr_classify_test.go
module inlheur

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import cmd.internal.sys
import go.constant
import testing

let mutable pos = src::XPos {}

let mutable local: &types::Pkg = nil

let mutable f: &ir::Func = nil

function init() {
    types::ptr_size = 8
    types::reg_size = 8
    types::max_width = 1 << 50
    base::ctxt = &obj::Link { arch: &obj::LinkArch { arch: &sys::Arch { alignment: 1, can_merge_loads: true } } }
    typecheck::init_universe()
    local = types::new_pkg("", "")
    let fsym = &types::Sym { pkg: types::new_pkg("my/import/path", "path"), name: "function" }
    f = ir::new_func(src::no_x_pos, src::no_x_pos, fsym, nil)
}

struct State {
    ntab: {string: &ir::Name},
}

function mkstate() -> &State {
    return &State { ntab: ({string: &ir::Name})::new() }
}

function bin(x: ir::Node, op: ir::Op, y: ir::Node) -> ir::Node {
    return ir::new_binary_expr(pos, op, x, y)
}

function conv(x: ir::Node, t: &types::Type) -> ir::Node {
    return ir::new_conv_expr(pos, ir::OCONV, t, x)
}

function logical(x: ir::Node, op: ir::Op, y: ir::Node) -> ir::Node {
    return ir::new_logical_expr(pos, op, x, y)
}

function un(op: ir::Op, x: ir::Node) -> ir::Node {
    return ir::new_unary_expr(pos, op, x)
}

function liti(i: int64) -> ir::Node {
    return ir::new_basic_lit(pos, types::types[types::TINT64], constant::make_int64(i))
}

function lits(s: string) -> ir::Node {
    return ir::new_basic_lit(pos, types::types[types::TSTRING], constant::make_string(s))
}

function (mutable s: &State).nm(name: string, t: &types::Type) -> &ir::Name {
    {
        let (mutable n, ok) = s.ntab[name]
        if ok {
            if n.mini_expr.type() != t {
                panic("bad")
            }
            return n
        }
    }
    let sym = local.lookup(name)
    let nn = ir::new_name_at(pos, sym, t)
    s.ntab[name] = nn
    return nn
}

function (mutable s: &State).nmi64(name: string) -> &ir::Name {
    return s.nm(name, types::types[types::TINT64])
}

function (mutable s: &State).nms(name: string) -> &ir::Name {
    return s.nm(name, types::types[types::TSTRING])
}

export function test_classify_integer_compare(mutable t: &testing::T) {
    let mutable s = mkstate()
    let nn = s.nmi64("n")
    let nlt10 = bin(nn, ir::OLT, liti(10))
    let ngt100 = bin(nn, ir::OGT, liti(100))
    let nge12 = bin(nn, ir::OGE, liti(12))
    let nle99 = bin(nn, ir::OLE, liti(99))
    let nne101 = bin(nn, ir::ONE, liti(101))
    let noror1 = logical(nlt10, ir::OOROR, ngt100)
    let noror2 = logical(nge12, ir::OOROR, nle99)
    let noror3 = logical(noror2, ir::OOROR, nne101)
    let nandand = typecheck::expr(logical(noror1, ir::OANDAND, noror3))
    let wantv = true
    let v = should_fold_if_name_constant(nandand, [nn])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", nandand, wantv, v)
    }
}

export function test_classify_string_compare(mutable t: &testing::T) {
    let mutable s = mkstate()
    let nn = s.nms("s")
    let snefoo = bin(nn, ir::ONE, lits("foo"))
    let sltoob = bin(nn, ir::OLT, lits("ooblek"))
    let sgtpk = bin(nn, ir::OGT, lits("plarkish"))
    let nandand = logical(snefoo, ir::OANDAND, sltoob)
    let top = typecheck::expr(logical(nandand, ir::OANDAND, sgtpk))
    let wantv = true
    let v = should_fold_if_name_constant(top, [nn])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", top, wantv, v)
    }
}

export function test_classify_integer_arith(mutable t: &testing::T) {
    let mutable s = mkstate()
    let nn = s.nmi64("n")
    let np1 = bin(nn, ir::OADD, liti(1))
    let nm3 = bin(nn, ir::OSUB, liti(3))
    let nd2 = bin(nn, ir::ODIV, liti(2))
    let nls9 = bin(nn, ir::OLSH, liti(9))
    let nrs2 = bin(nn, ir::ORSH, liti(2))
    let nan7 = bin(nn, ir::OANDNOT, liti(7))
    let c1xor = bin(np1, ir::OXOR, nm3)
    let c2mul = bin(c1xor, ir::OMUL, nd2)
    let c3add = bin(c2mul, ir::OADD, nls9)
    let c4add = bin(c3add, ir::OADD, nrs2)
    let c5sub = bin(c4add, ir::OSUB, nan7)
    let top = typecheck::expr(c5sub)
    let wantv = true
    let v = should_fold_if_name_constant(top, [nn])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", top, wantv, v)
    }
}

export function test_classify_assorted_shifts(mutable t: &testing::T) {
    let mutable s = mkstate()
    let nn = s.nmi64("n")
    let badcases: [ir::Node] = [bin(liti(3), ir::OLSH, nn), bin(liti(7), ir::ORSH, nn)]
    for bc in badcases {
        let wantv = false
        let v = should_fold_if_name_constant(typecheck::expr(bc), [nn])
        if v != wantv {
            t.common.errorf("wanted shouldfold(%v) %v, got %v", bc, wantv, v)
        }
    }
}

export function test_classify_float(mutable t: &testing::T) {
    let mutable s = mkstate()
    let nn = s.nm("n", types::types[types::TUINT32])
    let f1 = conv(nn, types::types[types::TFLOAT32])
    let f2 = conv(liti(10), types::types[types::TFLOAT32])
    let add = bin(f1, ir::OADD, f2)
    let wantv = false
    let v = should_fold_if_name_constant(typecheck::expr(add), [nn])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", add, wantv, v)
    }
}

export function test_multiple_names_all_used(mutable t: &testing::T) {
    let mutable s = mkstate()
    let nn = s.nmi64("n")
    let nm = s.nmi64("m")
    let nne101 = bin(nn, ir::ONE, liti(101))
    let mlt2 = bin(nm, ir::OLT, liti(2))
    let nandand = typecheck::expr(logical(nne101, ir::OANDAND, mlt2))
    let mutable wantv = true
    let mutable v = should_fold_if_name_constant(nandand, [nn, nm])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", nandand, wantv, v)
    }
    wantv = false
    v = should_fold_if_name_constant(nne101, [nn, nm])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", nne101, wantv, v)
    }
    let np = s.nmi64("p")
    let pne0 = bin(np, ir::ONE, liti(101))
    let noror = logical(nandand, ir::OOROR, pne0)
    wantv = false
    v = should_fold_if_name_constant(noror, [nn, nm])
    if v != wantv {
        t.common.errorf("wanted shouldfold(%v) %v, got %v", noror, wantv, v)
    }
}
