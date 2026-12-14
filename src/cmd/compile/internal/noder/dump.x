// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/dump.go
module noder

import sync
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.syntax
import cmd.compile.internal.types2

// match_ast_dump returns true if the fn matches the value
// of the astdump debug flag.
export function match_ast_dump(fn: &syntax::FuncDecl) -> boolean {
    if base::debug.ast_dump.length() == 0 {
        return false
    }
    if fn.name == nil {
        return false
    }
    return match_for_dump(fn, base::ctxt.pkgpath)
}

// match_for_dump is marked noinline to ensure that the exported
// function MatchAstDump IS inlineable and is also small, because
// common case is AstDump is not set.
//go:noinline
function match_for_dump(fn: &syntax::FuncDecl, pkg_path: string) -> boolean {
    return ir::match_pkg_fn(pkg_path, fn.name.value, base::debug.ast_dump)
}

function escaped_file_name(fn: &syntax::FuncDecl, suffix: string) -> string {
    return ir::escaped_file_name(base::ctxt.pkgpath + "." + fn.name.value, suffix)
}

let mutable mu: sync::Mutex

let mutable html_writers = ({&syntax::FuncDecl: &HTMLWriter})::new()

let mutable ordered_funcs: [&syntax::FuncDecl] = []

// dump_node_html dumps the node n to the HTML writer for fn.
export function dump_node_html(pkg: &types2::Package, file: &syntax::File, info: &types2::Info, fn: &syntax::FuncDecl, why: string, n: syntax::Node) {
    mu.lock()
    defer mu.unlock()
    let (mutable w, ok) = html_writers[fn]
    if not ok {
        let name = escaped_file_name(fn, ".syntax.html")
        w = new_html_writer(pkg, file, info, name, fn, "")
        html_writers[fn] = w
        ordered_funcs = ordered_funcs.appending(fn)
    }
    w.html_writer_base.write_phase(why, why)
}

// close_html_writers closes the HTML writer for fn, if one exists.
export function close_html_writers() {
    mu.lock()
    defer mu.unlock()
    for fn in ordered_funcs {
        {
            let (mutable w, ok) = html_writers[fn]
            if ok {
                w.html_writer_base.close("Writing html syntax output for %s to %s\n", w.pkg_func_name(), w.html_writer_base.path())
                html_writers.remove(fn)
            }
        }
    }
    ordered_funcs = nil
}
