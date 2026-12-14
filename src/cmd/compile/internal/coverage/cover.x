// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/coverage/cover.go
module coverage

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.objabi
import internal.coverage
import strconv
import strings

// Names records state information collected in the first fixup
// phase so that it can be passed to the second fixup phase.
struct Names {
    export meta_var: &ir::Name,
    export pkg_id_var: &ir::Name,
    export init_fn: &ir::Func,
    export counter_mode: coverage::CounterMode,
    export counter_gran: coverage::CounterGranularity,
}

// fixup adds calls to the pkg init function as appropriate to
// register coverage-related variables with the runtime.
// It also reclassifies selected variables (for example, tagging
// coverage counter variables with flags so that they can be handled
// properly downstream).
export function fixup() {
    if base::flag.cfg.coverage_info == nil {
        return
    }
    let meta_var_name = base::flag.cfg.coverage_info.meta_var
    let pkg_id_var_name = base::flag.cfg.coverage_info.pkg_id_var
    let counter_mode = base::flag.cfg.coverage_info.counter_mode
    let counter_gran = base::flag.cfg.coverage_info.counter_granularity
    let counter_prefix = base::flag.cfg.coverage_info.counter_prefix
    let mutable metavar: &ir::Name = nil
    let mutable pkgidvar: &ir::Name = nil
    let ck_typ_sanity = function(mutable nm: &ir::Name, tag: string) {
        if nm.mini_expr.type() == nil or nm.mini_expr.type().has_pointers() {
            base::fatalf("unsuitable %s %q mentioned in coveragecfg, improper type '%v'", tag, nm.sym().name, nm.mini_expr.type())
        }
    }
    for nm in typecheck::target.externs {
        let s = nm.sym()
        when s.name is {
            meta_var_name => {
                metavar = nm
                ck_typ_sanity(nm, "metavar")
                nm.mark_readonly()
                continue
            }
            pkg_id_var_name => {
                pkgidvar = nm
                ck_typ_sanity(nm, "pkgidvar")
                nm.set_coverage_aux_var(true)
                let mutable s = nm.linksym()
                s.type = objabi::SCOVERAGE_AUXVAR
                continue
            }
        }
        if strings::has_prefix(s.name, counter_prefix) {
            ck_typ_sanity(nm, "countervar")
            nm.set_coverage_aux_var(true)
            let mutable s = nm.linksym()
            s.type = objabi::SCOVERAGE_COUNTER
        }
    }
    let cm = coverage::parse_counter_mode(counter_mode)
    if cm == coverage::CTR_MODE_INVALID {
        base::fatalf("bad setting %q for covermode in coveragecfg:", counter_mode)
    }
    let mutable cg: coverage::CounterGranularity = 0
    when counter_gran is {
        "perblock" => {
            cg = coverage::CTR_GRANULARITY_PER_BLOCK
        }
        "perfunc" => {
            cg = coverage::CTR_GRANULARITY_PER_FUNC
        }
        _ => {
            base::fatalf("bad setting %q for covergranularity in coveragecfg:", counter_gran)
        }
    }
    let mutable cnames = Names { meta_var: metavar, pkg_id_var: pkgidvar, counter_mode: cm, counter_gran: cg }
    for fn in typecheck::target.funcs {
        if ir::func_name(fn) == "init" {
            cnames.init_fn = fn
            break
        }
    }
    if cnames.init_fn == nil {
        panic("unexpected (no init func for -cover build)")
    }
    let (hashv, len) = meta_hash_and_len()
    if cnames.counter_mode != coverage::CTR_MODE_TEST_MAIN {
        register_meta(cnames, hashv, len)
    }
    if base::ctxt.pkgpath == "main" {
        add_init_hook_call(cnames.init_fn, cnames.counter_mode)
    }
}

function meta_hash_and_len() -> ([byte; 16], integer) {
    let mhash = base::flag.cfg.coverage_info.meta_hash
    if mhash.length() != 32 {
        base::fatalf("unexpected: got metahash length %d want 32", mhash.length())
    }
    let mutable hv: [byte; 16] = ([byte; 16])::zero()
    {
        let mutable i = 0
        while i < 16 {
            let nib = mhash[i * 2..<i * 2 + 2]
            let (x, err) = strconv::parse_int(nib, 16, 32)
            if err != nil {
                base::fatalf("metahash bad byte %q", nib)
            }
            hv[i] = x as byte
            i += 1
        }
    }
    return (hv, base::flag.cfg.coverage_info.meta_len)
}

function register_meta(mutable cnames: Names, hashv: [byte; 16], mdlen: integer) {
    let pos = cnames.init_fn.mini_node.pos()
    let mutable elist = ([ir::Node])::with_capacity(16)
    {
        let mutable i = 0
        while i < 16 {
            let elem = ir::new_int(base::pos, hashv[i] as int64)
            elist = elist.appending(elem)
            i += 1
        }
    }
    let ht = types::new_array(types::types[types::TUINT8], 16)
    let hashx = ir::new_comp_lit_expr(pos, ir::OCOMPLIT, ht, elist)
    let mdax = typecheck::nod_addr(cnames.meta_var)
    let mdauspx = typecheck::conv_nop(mdax, types::types[types::TUNSAFEPTR])
    let lenx = ir::new_int(base::pos, mdlen as int64)
    let fn = typecheck::lookup_runtime("addCovMeta")
    let pkid = coverage::hard_coded_pkg_id(base::ctxt.pkgpath)
    let pk_id_node = ir::new_int(base::pos, pkid as int64)
    let cmode_node = ir::new_int(base::pos, cnames.counter_mode as int64)
    let cgran_node = ir::new_int(base::pos, cnames.counter_gran as int64)
    let pk_path_node = ir::new_string(base::pos, base::ctxt.pkgpath)
    let callx = typecheck::call(pos, fn, [mdauspx, lenx, hashx, pk_path_node, pk_id_node, cmode_node, cgran_node], false)
    let mutable assign = callx
    if pkid == coverage::NOT_HARD_CODED {
        assign = typecheck::stmt(ir::new_assign_stmt(pos, cnames.pkg_id_var, callx))
    }
    cnames.init_fn.body.prepend(assign)
}

// add_init_hook_call generates a call to runtime/coverage.initHook() and
// inserts it into the package main init function, which will kick off
// the process for coverage data writing (emit meta data, and register
// an exit hook to emit counter data).
function add_init_hook_call(mutable initfn: &ir::Func, cmode: coverage::CounterMode) {
    typecheck::init_coverage()
    let pos = initfn.mini_node.pos()
    let istest = cmode == coverage::CTR_MODE_TEST_MAIN
    let initf = typecheck::lookup_coverage("initHook")
    let istest_node = ir::new_bool(base::pos, istest)
    let args: [ir::Node] = [istest_node]
    let callx = typecheck::call(pos, initf, args, false)
    initfn.body.append(callx)
}
