// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssagen/nowb.go
module ssagen

import fmt
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src

export function enable_no_write_barrier_rec_check() {
    nowritebarrierrec_check = new_nowritebarrierrec_checker()
}

export function no_write_barrier_rec_check() {
    nowritebarrierrec_check.check()
    nowritebarrierrec_check = nil
}

let mutable nowritebarrierrec_check: &NowritebarrierrecChecker = nil

struct NowritebarrierrecChecker {
    extra_calls: {&ir::Func: [NowritebarrierrecCall]},
    curfn: &ir::Func,
}

struct NowritebarrierrecCall {
    target: &ir::Func,
    lineno: src::XPos,
}

// new_nowritebarrierrec_checker creates a nowritebarrierrecChecker. It
// must be called before walk.
function new_nowritebarrierrec_checker() -> &NowritebarrierrecChecker {
    let mutable c = &NowritebarrierrecChecker { extra_calls: ({&ir::Func: [NowritebarrierrecCall]})::new() }
    for n in typecheck::target.funcs {
        c.curfn = n
        if c.curfn.abi_wrapper() {
            continue
        }
        ir::visit(n, c.find_extra_calls)
    }
    c.curfn = nil
    return c
}

function (mutable c: &NowritebarrierrecChecker).find_extra_calls(nn: ir::Node) {
    if nn.op() != ir::OCALLFUNC {
        return
    }
    let mutable n = assert_as<&ir::CallExpr>(nn)
    if n.fun == nil or n.fun.op() != ir::ONAME {
        return
    }
    let mutable fn = assert_as<&ir::Name>(n.fun)
    if fn.class != ir::PFUNC or fn.defn == nil {
        return
    }
    if types::runtime_sym_name(fn.sym()) != "systemstack" {
        return
    }
    let mutable callee: &ir::Func = nil
    let arg = n.args[0]
    when arg.op() is {
        ir::ONAME => {
            let arg = assert_as<&ir::Name>(arg)
            callee = assert_as<&ir::Func>(arg.defn)
        }
        ir::OCLOSURE => {
            let arg = assert_as<&ir::ClosureExpr>(arg)
            callee = arg.func
        }
        _ => {
            base::fatalf("expected ONAME or OCLOSURE node, got %+v", arg)
        }
    }
    c.extra_calls[c.curfn] = c.extra_calls[c.curfn].appending(NowritebarrierrecCall { target: callee, lineno: n.mini_expr.mini_node.pos() })
}

// NowritebarrierrecChecker.record_call records a call from ODCLFUNC node "from", to function
// symbol "to" at position pos.
// This should be done as late as possible during compilation to
// capture precise call graphs. The target of the call is an LSym
// because that's all we know after we start SSA.
// This can be called concurrently for different from Nodes.
function (c: &NowritebarrierrecChecker).record_call(mutable fn: &ir::Func, to: &obj::LSym, pos: src::XPos) {
    if fn.nwbr_calls == nil {
        fn.nwbr_calls = &([ir::SymAndPos])::zero()
    }
    *fn.nwbr_calls = (*fn.nwbr_calls).appending(ir::SymAndPos { sym: to, pos: pos })
}

function (c: &NowritebarrierrecChecker).check() {
    let mutable sym_to_func = ({&obj::LSym: &ir::Func})::new()
    let mutable funcs = ({&ir::Func: NowritebarrierrecCall})::new()
    let mutable q = ir::NameQueue {}
    for fn in typecheck::target.funcs {
        sym_to_func[fn.l_sym] = fn
        if fn.pragma & ir::NOWRITEBARRIERREC != 0 {
            funcs[fn] = NowritebarrierrecCall {}
            q.push_right(fn.nname)
        }
        if fn.pragma & ir::NOWRITEBARRIER != 0 and fn.wb_pos.is_known() {
            base::errorf_at(fn.wb_pos, 0, "write barrier prohibited")
        }
    }
    let enqueue = function(src: &ir::Func, target: &ir::Func, pos: src::XPos) {
        if target.pragma & ir::YESWRITEBARRIERREC != 0 {
            return
        }
        {
            let (_, ok) = funcs[target]
            if ok {
                return
            }
        }
        funcs[target] = NowritebarrierrecCall { target: src, lineno: pos }
        q.push_right(target.nname)
    }
    while not q.empty() {
        let fn = q.pop_left().func
        if fn.wb_pos.is_known() {
            let mutable err = strings::Builder {}
            let mutable call = funcs[fn]
            while call.target != nil {
                fmt::fprintf(&err, "\n\t%v: called by %v", base::fmt_pos(call.lineno), call.target.nname)
                call = funcs[call.target]
            }
            base::errorf_at(fn.wb_pos, 0, "write barrier prohibited by caller; %v%s", fn.nname, err.string())
            continue
        }
        for callee in c.extra_calls[fn] {
            enqueue(fn, callee.target, callee.lineno)
        }
        if fn.nwbr_calls == nil {
            continue
        }
        for callee in *fn.nwbr_calls {
            let target = sym_to_func[callee.sym]
            if target != nil {
                enqueue(fn, target, callee.pos)
            }
        }
    }
}
