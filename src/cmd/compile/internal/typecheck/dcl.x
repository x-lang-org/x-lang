// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/dcl.go
module typecheck

import fmt
import sync
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src

let mutable func_stack: [&ir::Func] = nil

// decl_func declares the parameters for fn and adds it to
// Target.Funcs.
// Before returning, it sets CurFunc to fn. When the caller is done
// constructing fn, it must call FinishFuncBody to restore CurFunc.
export function decl_func(mutable fn: &ir::Func) {
    fn.declare_params(true)
    fn.nname.defn = fn
    target.funcs = target.funcs.appending(fn)
    func_stack = func_stack.appending(ir::cur_func)
    ir::cur_func = fn
}

// finish_func_body restores ir.CurFunc to its state before the last
// call to DeclFunc.
export function finish_func_body() {
    (func_stack, ir::cur_func) = (func_stack[..<func_stack.length() - 1], func_stack[func_stack.length() - 1])
}

export function check_func_stack() {
    if func_stack.length() != 0 {
        base::fatalf("funcStack is non-empty: %v", func_stack.length())
    }
}

// temp_at makes a new Node off the books.
// N.B., the new Node is a function-local variable defaulting to function scope.
// It helps in some cases if an ODCL is also created and placed in a narrower scope,
// such as if the variable can be used in a loop body and potentially escape.
// TODO: Consider some mechanism to more conveniently create a block scoped temporary.
export function temp_at(pos: src::XPos, mutable curfn: &ir::Func, mutable typ: &types::Type) -> &ir::Name {
    if curfn == nil {
        base::fatalf_at(pos, "no curfn for TempAt")
    }
    if typ == nil {
        base::fatalf_at(pos, "TempAt called with nil type")
    }
    if typ.kind() == types::TFUNC and typ.recv() != nil {
        base::fatalf_at(pos, "misuse of method type: %v", typ)
    }
    types::calc_size(typ)
    let sym = &types::Sym { name: autotmpname(curfn.dcl.length()), pkg: types::local_pkg }
    let mutable name = curfn.new_local(pos, sym, typ)
    name.mini_expr.mini_node.set_esc(ir::ESC_NEVER)
    name.set_used(true)
    name.set_auto_temp(true)
    return name
}

let mutable autotmpnamesmu = sync::Mutex {}

let mutable autotmpnames: [string] = nil

// autotmpname returns the name for an autotmp variable numbered n.
function autotmpname(n: integer) -> string {
    autotmpnamesmu.lock()
    defer autotmpnamesmu.unlock()
    if n >= autotmpnames.length() {
        autotmpnames = autotmpnames.extend(([string])::with_length(n + 1 - autotmpnames.length()))
        autotmpnames = autotmpnames[..<autotmpnames.capacity()]
    }
    let mutable s = autotmpnames[n]
    if s == "" {
        let prefix = ".autotmp_%d"
        s = fmt::sprintf(prefix, n)
        autotmpnames[n] = s
    }
    return s
}

// f is method type, with receiver.
// return function type, receiver as first argument (or not).
export function new_method_type(mutable sig: &types::Type, recv: &types::Type) -> &types::Type {
    let mutable nrecvs = 0
    if recv != nil {
        nrecvs += 1
    }
    let mutable params = ([&types::Field])::with_length(nrecvs + sig.num_params())
    if recv != nil {
        params[0] = types::new_field(base::pos, nil, recv)
    }
    for (i, param) in sig.params() {
        let mutable d = types::new_field(base::pos, nil, param.type)
        d.set_is_ddd(param.is_ddd())
        params[nrecvs + i] = d
    }
    let mutable results = ([&types::Field])::with_length(sig.num_results())
    for (i, t) in sig.results() {
        results[i] = types::new_field(base::pos, nil, t.type)
    }
    return types::new_signature(nil, params, results)
}
