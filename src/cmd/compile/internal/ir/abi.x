// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/abi.go
module ir

import cmd.compile.internal.base
import cmd.internal.obj

// init_l_sym defines f's obj.LSym and initializes it based on the
// properties of f. This includes setting the symbol flags and ABI and
// creating and initializing related DWARF symbols.
// InitLSym must be called exactly once per function and must be
// called for both functions with bodies and functions without bodies.
// For body-less functions, we only create the LSym; for functions
// with bodies call a helper to setup up / populate the LSym.
export function init_l_sym(mutable f: &Func, has_body: boolean) {
    if f.l_sym != nil {
        base::fatalf_at(f.mini_node.pos(), "InitLSym called twice on %v", f)
    }
    {
        let mutable nam = f.nname
        if not is_blank(nam) {
            f.l_sym = nam.linksym_abi(f.abi)
            if f.pragma & SYSTEMSTACK != 0 {
                f.l_sym.attribute.set(obj::ATTR_C_FUNC, true)
            }
        }
    }
    if has_body {
        setup_text_l_sym(f, 0)
    }
}

// setup_text_l_sym initializes the LSym for a with-body text symbol.
function setup_text_l_sym(mutable f: &Func, mutable flag: integer) {
    if f.dupok() {
        flag |= obj::DUPOK
    }
    if f.wrapper() {
        flag |= obj::WRAPPER
    }
    if f.abi_wrapper() {
        flag |= obj::ABIWRAPPER
    }
    if f.needctxt() {
        flag |= obj::NEEDCTXT
    }
    if f.pragma & NOSPLIT != 0 {
        flag |= obj::NOSPLIT
    }
    if f.is_package_init() {
        flag |= obj::PKGINIT
    }
    let fnname = f.sym().name
    if base::ctxt.pkgpath == "runtime" and fnname == "reflectcall" {
        flag |= obj::WRAPPER
    } else if base::ctxt.pkgpath == "reflect" {
        when fnname is {
            "callReflect" | "callMethod" => {
                flag |= obj::WRAPPER
            }
        }
    }
    base::ctxt.init_text_sym(f.l_sym, flag, f.mini_node.pos())
}
