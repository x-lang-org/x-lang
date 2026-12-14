// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/expr.go
module escape

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types

// Escape.expr models evaluating an expression n and flowing the result into
// hole k.
function (mutable e: &Escape).expr(k: Hole, n: ir::Node) {
    if n == nil {
        return
    }
    e.stmts(n.init())
    e.expr_skip_init(k, n)
}

function (mutable e: &Escape).expr_skip_init(mutable k: Hole, n: ir::Node) {
    if n == nil {
        return
    }
    let lno = ir::set_pos(n)
    defer function() {
        base::pos = lno
    }()
    if k.derefs >= 0 and not n.type().is_untyped() and not n.type().has_pointers() {
        k.dst = &e.batch.blank_loc
    }
    when n.op() is {
        ir::OLITERAL | ir::ONIL | ir::OGETG | ir::OGETCALLERSP | ir::OTYPE | ir::OMETHEXPR | ir::OLINKSYMOFFSET => {
        }
        ir::ONAME => {
            let n = assert_as<&ir::Name>(n)
            if n.class == ir::PFUNC or n.class == ir::PEXTERN {
                return
            }
            e.batch.flow(k, e.batch.old_loc(n))
        }
        ir::OPLUS | ir::ONEG | ir::OBITNOT | ir::ONOT => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.discard(n.x)
        }
        ir::OADD | ir::OSUB | ir::OOR | ir::OXOR | ir::OMUL | ir::ODIV | ir::OMOD | ir::OLSH | ir::ORSH | ir::OAND | ir::OANDNOT | ir::OEQ | ir::ONE | ir::OLT | ir::OLE | ir::OGT | ir::OGE => {
            let n = assert_as<&ir::BinaryExpr>(n)
            e.discard(n.x)
            e.discard(n.y)
        }
        ir::OANDAND | ir::OOROR => {
            let n = assert_as<&ir::LogicalExpr>(n)
            e.discard(n.x)
            e.discard(n.y)
        }
        ir::OADDR => {
            let n = assert_as<&ir::AddrExpr>(n)
            e.expr(k.addr(n, "address-of"), n.x)
        }
        ir::ODEREF => {
            let n = assert_as<&ir::StarExpr>(n)
            e.expr(k.deref(n, "indirection"), n.x)
        }
        ir::ODOT | ir::ODOTMETH | ir::ODOTINTER => {
            let n = assert_as<&ir::SelectorExpr>(n)
            e.expr(k.note(n, "dot"), n.x)
        }
        ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            e.expr(k.deref(n, "dot of pointer"), n.x)
        }
        ir::ODOTTYPE | ir::ODOTTYPE2 => {
            let mutable n = assert_as<&ir::TypeAssertExpr>(n)
            e.expr(k.dot_type(n.mini_expr.type(), n, "dot"), n.x)
        }
        ir::ODYNAMICDOTTYPE | ir::ODYNAMICDOTTYPE2 => {
            let mutable n = assert_as<&ir::DynamicTypeAssertExpr>(n)
            e.expr(k.dot_type(n.mini_expr.type(), n, "dot"), n.x)
        }
        ir::OINDEX => {
            let n = assert_as<&ir::IndexExpr>(n)
            if n.x.type().is_array() {
                e.expr(k.note(n, "fixed-array-index-of"), n.x)
            } else {
                e.expr(k.deref(n, "dot of pointer"), n.x)
            }
            e.discard(n.index)
        }
        ir::OINDEXMAP => {
            let n = assert_as<&ir::IndexExpr>(n)
            e.discard(n.x)
            e.discard(n.index)
        }
        ir::OSLICE | ir::OSLICEARR | ir::OSLICE3 | ir::OSLICE3_ARR | ir::OSLICESTR => {
            let n = assert_as<&ir::SliceExpr>(n)
            e.expr(k.note(n, "slice"), n.x)
            e.discard(n.low)
            e.discard(n.high)
            e.discard(n.max)
        }
        ir::OCONV | ir::OCONVNOP => {
            let mutable n = assert_as<&ir::ConvExpr>(n)
            if (ir::should_check_ptr(e.curfn, 2) or ir::should_asan_check_ptr(e.curfn)) and n.mini_expr.type().is_unsafe_ptr() and n.x.type().is_ptr() {
                e.assign_heap(n.x, "conversion to unsafe.Pointer", n)
            } else if n.mini_expr.type().is_unsafe_ptr() and n.x.type().is_uintptr() {
                e.unsafe_value(k, n.x)
            } else {
                e.expr(k, n.x)
            }
        }
        ir::OCONVIFACE => {
            let n = assert_as<&ir::ConvExpr>(n)
            if not n.x.type().is_interface() and not types::is_direct_iface(n.x.type()) {
                k = e.spill(k, n)
            }
            e.expr(k.note(n, "interface-converted"), n.x)
        }
        ir::OMAKEFACE => {
            let n = assert_as<&ir::BinaryExpr>(n)
            e.expr(k, n.y)
        }
        ir::OITAB | ir::OIDATA | ir::OSPTR => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.expr(k, n.x)
        }
        ir::OSLICE2_ARR => {
            let n = assert_as<&ir::ConvExpr>(n)
            e.expr(k.deref(n, "slice-to-array"), n.x)
        }
        ir::OSLICE2_ARRPTR => {
            let n = assert_as<&ir::ConvExpr>(n)
            e.expr(k, n.x)
        }
        ir::ORECV => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.discard(n.x)
        }
        ir::OCALLMETH | ir::OCALLFUNC | ir::OCALLINTER | ir::OINLCALL | ir::OLEN | ir::OCAP | ir::OMIN | ir::OMAX | ir::OCOMPLEX | ir::OREAL | ir::OIMAG | ir::OAPPEND | ir::OCOPY | ir::ORECOVER | ir::OUNSAFEADD | ir::OUNSAFESLICE | ir::OUNSAFESTRING | ir::OUNSAFESTRINGDATA | ir::OUNSAFESLICEDATA => {
            e.call([k], n)
        }
        ir::ONEW => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.spill(k, n)
        }
        ir::OMAKESLICE => {
            let n = assert_as<&ir::MakeExpr>(n)
            e.spill(k, n)
            e.discard(n.len)
            e.discard(n.cap)
        }
        ir::OMAKECHAN => {
            let n = assert_as<&ir::MakeExpr>(n)
            e.discard(n.len)
        }
        ir::OMAKEMAP => {
            let n = assert_as<&ir::MakeExpr>(n)
            e.spill(k, n)
            e.discard(n.len)
        }
        ir::OMETHVALUE => {
            let n = assert_as<&ir::SelectorExpr>(n)
            let closure_k = e.spill(k, n)
            let mutable m = n.selection
            let mutable ks: [Hole] = nil
            {
                let mutable i = m.type.num_results()
                while i > 0 {
                    ks = ks.appending(e.batch.heap_hole())
                    i -= 1
                }
            }
            let (name, _) = try_as<&ir::Name>(m.nname)
            let param_k = e.tag_hole(ks, name, m.type.recv())
            e.expr(e.tee_hole(param_k, closure_k), n.x)
        }
        ir::OPTRLIT => {
            let n = assert_as<&ir::AddrExpr>(n)
            e.expr(e.spill(k, n), n.x)
        }
        ir::OARRAYLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            for elt in n.list {
                if elt.op() == ir::OKEY {
                    elt = (assert_as<&ir::KeyExpr>(elt)).value
                }
                e.expr(k.note(n, "array literal element"), elt)
            }
        }
        ir::OSLICELIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            k = e.spill(k, n)
            for elt in n.list {
                if elt.op() == ir::OKEY {
                    elt = (assert_as<&ir::KeyExpr>(elt)).value
                }
                e.expr(k.note(n, "slice-literal-element"), elt)
            }
        }
        ir::OSTRUCTLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            for elt in n.list {
                e.expr(k.note(n, "struct literal element"), (assert_as<&ir::StructKeyExpr>(elt)).value)
            }
        }
        ir::OMAPLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            e.spill(k, n)
            for elt in n.list {
                let elt = assert_as<&ir::KeyExpr>(elt)
                e.assign_heap(elt.key, "map literal key", n)
                e.assign_heap(elt.value, "map literal value", n)
            }
        }
        ir::OCLOSURE => {
            let n = assert_as<&ir::ClosureExpr>(n)
            k = e.spill(k, n)
            e.batch.closures = e.batch.closures.appending(Closure { k: k, clo: n })
            {
                let mutable fn = n.func
                if fn.is_closure() {
                    for cv in fn.closure_vars {
                        {
                            let mutable loc = e.batch.old_loc(cv)
                            if not loc.captured {
                                loc.captured = true
                                if loc.loop_depth == e.loop_depth {
                                    loc.reassigned = false
                                }
                            }
                        }
                    }
                    for n in fn.dcl {
                        if n.mini_expr.mini_node.op() == ir::ONAME and n.opt == nil {
                            e.batch.with(fn).new_loc(n, true)
                        }
                    }
                    e.batch.walk_func(fn)
                }
            }
        }
        ir::ORUNES2_STR | ir::OBYTES2_STR | ir::OSTR2_RUNES | ir::OSTR2_BYTES | ir::ORUNESTR => {
            let n = assert_as<&ir::ConvExpr>(n)
            e.spill(k, n)
            e.discard(n.x)
        }
        ir::OADDSTR => {
            let n = assert_as<&ir::AddStringExpr>(n)
            e.spill(k, n)
            e.discards(n.list)
        }
        ir::ODYNAMICTYPE => {
        }
        _ => {
            base::fatalf("unexpected expr: %s %v", n.op().string(), n)
        }
    }
}

// Escape.unsafe_value evaluates a uintptr-typed arithmetic expression looking
// for conversions from an unsafe.Pointer.
function (mutable e: &Escape).unsafe_value(k: Hole, n: ir::Node) {
    if n.type().kind() != types::TUINTPTR {
        base::fatalf("unexpected type %v for %v", n.type(), n)
    }
    if k.addrtaken {
        base::fatalf("unexpected addrtaken")
    }
    e.stmts(n.init())
    when n.op() is {
        ir::OCONV | ir::OCONVNOP => {
            let n = assert_as<&ir::ConvExpr>(n)
            if n.x.type().is_unsafe_ptr() {
                e.expr(k, n.x)
            } else {
                e.discard(n.x)
            }
        }
        ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            if ir::is_reflect_header_data_field(n) {
                e.expr(k.deref(n, "reflect.Header.Data"), n.x)
            } else {
                e.discard(n.x)
            }
        }
        ir::OPLUS | ir::ONEG | ir::OBITNOT => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.unsafe_value(k, n.x)
        }
        ir::OADD | ir::OSUB | ir::OOR | ir::OXOR | ir::OMUL | ir::ODIV | ir::OMOD | ir::OAND | ir::OANDNOT => {
            let n = assert_as<&ir::BinaryExpr>(n)
            e.unsafe_value(k, n.x)
            e.unsafe_value(k, n.y)
        }
        ir::OLSH | ir::ORSH => {
            let n = assert_as<&ir::BinaryExpr>(n)
            e.unsafe_value(k, n.x)
            e.discard(n.y)
        }
        _ => {
            e.expr_skip_init(e.batch.discard_hole(), n)
        }
    }
}

// Escape.discard evaluates an expression n for side-effects, but discards
// its value.
function (mutable e: &Escape).discard(n: ir::Node) {
    e.expr(e.batch.discard_hole(), n)
}

function (mutable e: &Escape).discards(l: ir::Nodes) {
    for n in l {
        e.discard(n)
    }
}

// Escape.spill allocates a new location associated with expression n, flows
// its address to k, and returns a hole that flows values to it. It's
// intended for use with most expressions that allocate storage.
function (mutable e: &Escape).spill(k: Hole, n: ir::Node) -> Hole {
    let mutable loc = e.new_loc(n, false)
    e.batch.flow(k.addr(n, "spill"), loc)
    return loc.as_hole()
}
