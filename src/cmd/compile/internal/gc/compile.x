// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/gc/compile.go
module gc

import cmp
import internal.race
import math.rand
import slices
import sync
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.liveness
import cmd.compile.internal.objw
import cmd.compile.internal.pgoir
import cmd.compile.internal.ssagen
import cmd.compile.internal.staticinit
import cmd.compile.internal.types
import cmd.compile.internal.walk
import cmd.internal.obj

let mutable compilequeue: [&ir::Func] = nil

function enqueue_func(mutable fn: &ir::Func, mutable sym_ab_is: &ssagen::SymABIs) {
    if ir::cur_func != nil {
        base::fatalf_at(fn.mini_node.pos(), "enqueueFunc %v inside %v", fn, ir::cur_func)
    }
    if ir::func_name(fn) == "_" {
        return
    }
    if fn.is_closure() {
        return
    }
    if ssagen::create_wasm_import_wrapper(fn) {
        return
    }
    if fn.body.length() == 0 {
        if ir::is_intrinsic_sym(fn.sym()) and fn.sym().linkname == "" and not sym_ab_is.has_def(fn.sym()) {
            ssagen::gen_intrinsic_body(fn)
        } else {
            ir::init_l_sym(fn, false)
            types::calc_size(fn.type())
            let mutable a = ssagen::abi_for_bodyless_func_stack_map(fn)
            let abi_info = a.abi_analyze_func_type(fn.type())
            if fn.abi == obj::ABI0 {
                liveness::write_func_map(fn, abi_info)
                let x = ssagen::emit_arg_info(fn, abi_info)
                objw::global(x, x.p.length() as int32, obj::RODATA | obj::LOCAL)
            }
            return
        }
    }
    let errors_before = base::errors()
    let mutable todo: [&ir::Func] = [fn]
    while todo.length() > 0 {
        let next = todo[todo.length() - 1]
        todo = todo[..<todo.length() - 1]
        prepare_func(next)
        todo = todo.extend(next.closures)
    }
    if base::errors() > errors_before {
        return
    }
    compilequeue = compilequeue.appending(fn)
}

// prepare_func handles any remaining frontend compilation tasks that
// aren't yet safe to perform concurrently.
function prepare_func(mutable fn: &ir::Func) {
    ir::init_l_sym(fn, true)
    if staticinit::map_init_to_var != nil {
        {
            let (_, ok) = staticinit::map_init_to_var[fn]
            if ok {
                ssagen::register_map_init_lsym(fn.linksym())
            }
        }
    }
    types::calc_size(fn.type())
    ssagen::gen_wasm_export_wrapper(fn)
    ir::cur_func = fn
    walk::walk(fn)
    if ir::match_ast_dump(fn, "walk") {
        ir::ast_dump(fn, "walk, " + ir::func_name(fn))
    }
    ir::cur_func = nil
    base::ctxt.dw_text_count += 1
}

// compile_functions compiles all functions in compilequeue.
// It fans out nBackendWorkers to do the work
// and waits for them to complete.
function compile_functions(profile: &pgoir::Profile) {
    if race::ENABLED {
        let mutable tmp = ([&ir::Func])::with_length(compilequeue.length())
        let perm = rand::perm(compilequeue.length())
        for (i, v) in perm {
            tmp[v] = compilequeue[i]
        }
        compilequeue.copy_from(tmp)
    } else {
        slices::sort_func(compilequeue, function(a: &ir::Func, b: &ir::Func) -> integer {
            return cmp::compare(a.body.length(), b.body.length())
        })
    }
    let mutable mu = sync::Mutex {}
    let mutable wg = sync::WaitGroup {}
    mu.lock()
    for worker_id in 0..<base::flag.lower_c {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            let mutable closures: [&ir::Func] = nil
            loop {
                mu.lock()
                compilequeue = compilequeue.extend(closures)
                let remaining = compilequeue.length()
                if remaining == 0 {
                    mu.unlock()
                    return
                }
                let fn = compilequeue[compilequeue.length() - 1]
                compilequeue = compilequeue[..<compilequeue.length() - 1]
                mu.unlock()
                ssagen::compile(fn, worker_id, profile)
                closures = fn.closures
            }
        }() }
    }
    types::calc_size_disabled = true
    base::ctxt.in_parallel = true
    mu.unlock()
    wg.wait()
    compilequeue = nil
    base::ctxt.in_parallel = false
    types::calc_size_disabled = false
}
