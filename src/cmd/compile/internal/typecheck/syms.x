// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/syms.go
module typecheck

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj

// lookup_runtime returns a function or variable declared in
// _builtin/runtime.go. If types_ is non-empty, successive occurrences
// of the "any" placeholder type will be substituted.
export function lookup_runtime(name: string, types_: [&types::Type]...) -> &ir::Name {
    let s = ir::pkgs.runtime.lookup(name)
    if s == nil or s.def == nil {
        base::fatalf("LookupRuntime: can't find runtime.%s", name)
    }
    let mutable n = assert_as<&ir::Name>(s.def)
    if types_.length() != 0 {
        n = subst_arg_types(n, types_...)
    }
    return n
}

// SubstArgTypes substitutes the given list of types for
// successive occurrences of the "any" placeholder in the
// type syntax expression n.Type.
function subst_arg_types(mutable old: &ir::Name, mutable types_: [&types::Type]...) -> &ir::Name {
    for t in types_ {
        types::calc_size(t)
    }
    let mutable n = ir::new_name_at(old.mini_expr.mini_node.pos(), old.sym(), types::subst_any(old.mini_expr.type(), &types_))
    n.class = old.class
    n.func = old.func
    if types_.length() > 0 {
        base::fatalf("SubstArgTypes: too many argument types")
    }
    return n
}

// auto_label generates a new Name node for use with
// an automatically generated label.
// prefix is a short mnemonic (e.g. ".s" for switch)
// to help with debugging.
// It should begin with "." to avoid conflicts with
// user labels.
export function auto_label(prefix: string) -> &types::Sym {
    if prefix[0] != '.' {
        base::fatalf("autolabel prefix must start with '.', have %q", prefix)
    }
    let mutable fn = ir::cur_func
    if ir::cur_func == nil {
        base::fatalf("autolabel outside function")
    }
    let n = fn.label
    fn.label += 1
    return lookup_num(prefix, n as integer)
}

export function lookup(name: string) -> &types::Sym {
    return types::local_pkg.lookup(name)
}

// init_runtime loads the definitions for the low-level runtime functions,
// so that the compiler can generate calls to them,
// but does not make them visible to user code.
export function init_runtime() {
    base::timer.start("fe", "loadsys")
    let typs = runtime_types()
    for d in &runtime_decls {
        let sym = ir::pkgs.runtime.lookup(d.name)
        let typ = typs[d.typ]
        when d.tag is {
            FUNC_TAG => {
                importfunc(sym, typ)
            }
            VAR_TAG => {
                importvar(sym, typ)
            }
            _ => {
                base::fatalf("unhandled declaration tag %v", d.tag)
            }
        }
    }
}

// lookup_runtime_func looks up Go function name in package runtime. This function
// must follow the internal calling convention.
export function lookup_runtime_func(name: string) -> &obj::LSym {
    return lookup_runtime_abi(name, obj::ABI_INTERNAL)
}

// lookup_runtime_var looks up a variable (or assembly function) name in package
// runtime. If this is a function, it may have a special calling
// convention.
export function lookup_runtime_var(name: string) -> &obj::LSym {
    return lookup_runtime_abi(name, obj::ABI0)
}

// lookup_runtime_abi looks up a name in package runtime using the given ABI.
export function lookup_runtime_abi(name: string, abi: obj::ABI) -> &obj::LSym {
    return base::pkg_linksym("runtime", name, abi)
}

// init_coverage loads the definitions for routines called
// by code coverage instrumentation (similar to InitRuntime above).
export function init_coverage() {
    let typs = coverage_types()
    for d in &coverage_decls {
        let sym = ir::pkgs.coverage.lookup(d.name)
        let typ = typs[d.typ]
        when d.tag is {
            FUNC_TAG => {
                importfunc(sym, typ)
            }
            VAR_TAG => {
                importvar(sym, typ)
            }
            _ => {
                base::fatalf("unhandled declaration tag %v", d.tag)
            }
        }
    }
}

// lookup_coverage looks up the Go function 'name' in package
// runtime/coverage. This function must follow the internal calling
// convention.
export function lookup_coverage(name: string) -> &ir::Name {
    let sym = ir::pkgs.coverage.lookup(name)
    if sym == nil {
        base::fatalf("LookupCoverage: can't find runtime/coverage.%s", name)
    }
    return assert_as<&ir::Name>(sym.def)
}
