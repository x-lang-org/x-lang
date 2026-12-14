// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/irgen.go
module noder

import fmt
import internal.buildcfg
import internal.types.errors
import regexp
import sort
import cmd.compile.internal.base
import cmd.compile.internal.midway
import cmd.compile.internal.rangefunc
import cmd.compile.internal.syntax
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.compile.internal.types2
import cmd.internal.src

let mutable version_error_rx = regexp::must_compile("requires go[0-9]+\\.[0-9]+ or later")

// check_files configures and runs the types2 checker on the given
// parsed source files and then returns the result.
// The map result value indicates which closures are generated from the bodies of range function loops.
function check_files(mutable m: PosMap, noders: [&Noder]) -> (&types2::Package, &types2::Info, {&syntax::FuncLit: boolean}) {
    if base::syntax_errors() != 0 {
        base::error_exit()
    }
    let mutable files = ([&syntax::File])::with_length(noders.length())
    let mutable file_base_map = ({&syntax::PosBase: &syntax::File})::new()
    for (i, p) in noders {
        files[i] = p.file
        file_base_map[p.file.pos().file_base()] = p.file
    }
    let mutable did_midway = false
    label 'recheck:
    let ctxt = types2::new_context()
    let mutable importer = Gcimports { ctxt: ctxt, packages: ({string: &types2::Package})::new() }
    let mutable conf = types2::Config {
        context: ctxt,
        go_version: base::flag.lang,
        ignore_branch_errors: true,
        importer: &importer,
        sizes: types2::sizes_for("gc", buildcfg::goarch),
    }
    if base::flag.error_url {
        conf.error_url = " [go.dev/e/%s]"
    }
    let info = &types2::Info {
        store_types_in_syntax: true,
        defs: ({&syntax::Name: types2::Object})::new(),
        uses: ({&syntax::Name: types2::Object})::new(),
        selections: ({&syntax::SelectorExpr: &types2::Selection})::new(),
        implicits: ({syntax::Node: types2::Object})::new(),
        scopes: ({syntax::Node: &types2::Scope})::new(),
        instances: ({&syntax::Name: types2::Instance})::new(),
        file_versions: ({&syntax::PosBase: string})::new(),
    }
    conf.error = function(err: Error) {
        let terr = assert_as<types2::ErrorValue>(err)
        let mutable msg = terr.msg
        if version_error_rx.match_string(msg) {
            let file_base = terr.pos.file_base()
            let file_version = info.file_versions[file_base]
            let file = file_base_map[file_base]
            if file == nil {
            } else if file.go_version == file_version {
                msg = fmt::sprintf("%s (file declares //go:build %s)", msg, file_version)
            } else {
                msg = fmt::sprintf("%s (-lang was set to %s; check go.mod)", msg, base::flag.lang)
            }
        }
        base::errorf_at(m.make_x_pos(terr.pos), terr.code, "%s", msg)
    }
    let (pkg, err) = conf.check(base::ctxt.pkgpath, files, info)
    base::exit_if_errors()
    if err != nil {
        base::fatalf_at(src::no_x_pos, "conf.Check error: %v", err)
    }
    let mutable f = CycleFinder {}
    for file in files {
        syntax::inspect(file, function(n: syntax::Node) -> boolean {
            {
                let (mutable n, ok) = try_as<&syntax::InterfaceType>(n)
                if ok {
                    if f.has_cycle(assert_as<&types2::Interface>(types2::unalias(n.get_type_info().type))) {
                        base::errorf_at(m.make_x_pos(n.pos()), errors::INVALID_TYPE_CYCLE, "invalid recursive type: anonymous interface refers to itself (see https://go.dev/issue/56103)")
                        for typ in f.cyclic.keys() {
                            f.cyclic[typ] = false
                        }
                    }
                    return false
                }
            }
            return true
        })
    }
    base::exit_if_errors()
    {
        struct NihTarg {
            pos: src::XPos,
            typ: types2::Type,
        }
        let mutable nih_targs: [NihTarg] = nil
        for (name, inst) in info.instances {
            {
                let mutable i = 0
                while i < inst.type_args.len() {
                    {
                        let targ = inst.type_args.at(i)
                        if is_not_in_heap(targ) {
                            nih_targs = nih_targs.appending(NihTarg { pos: m.make_x_pos(name.pos()), typ: targ })
                        }
                    }
                    i += 1
                }
            }
        }
        sort::slice(nih_targs, function(i: integer, j: integer) -> boolean {
            let ti = nih_targs[i]
            let tj = nih_targs[j]
            return ti.pos.before(tj.pos)
        })
        for targ in nih_targs {
            base::errorf_at(targ.pos, 0, "cannot use incomplete (or unallocatable) type as a type argument: %v", targ.typ)
        }
    }
    base::exit_if_errors()
    {
        for file in files {
            syntax::inspect(file, function(n: syntax::Node) -> boolean {
                {
                    let (n, ok) = try_as<&syntax::TypeDecl>(n)
                    if ok {
                        when n.type is {
                            &syntax::MapType as n => {
                                let mutable typ = assert_as<&types2::Map>(n.get_type_info().type.underlying())
                                if is_not_in_heap(typ.key()) {
                                    base::errorf_at(m.make_x_pos(n.pos()), 0, "incomplete (or unallocatable) map key not allowed")
                                }
                                if is_not_in_heap(typ.elem()) {
                                    base::errorf_at(m.make_x_pos(n.pos()), 0, "incomplete (or unallocatable) map value not allowed")
                                }
                            }
                            &syntax::ChanType as n => {
                                let mutable typ = assert_as<&types2::Chan>(n.get_type_info().type.underlying())
                                if is_not_in_heap(typ.elem()) {
                                    base::errorf_at(m.make_x_pos(n.pos()), 0, "chan of incomplete (or unallocatable) type not allowed")
                                }
                            }
                        }
                    }
                }
                return true
            })
        }
    }
    base::exit_if_errors()
    if base::debug.ast_dump.length() > 0 {
        dump_syntax(pkg, info, files, "checked")
    }
    if buildcfg::experiment.flags.simd and not did_midway {
        did_midway = true
        if midway::rewrite_wrapper(pkg, info, files) {
            if base::debug.ast_dump.length() > 0 {
                dump_syntax(pkg, info, files, "midway before recheck")
            }
            for p in types::pkg_map().values() {
                p.direct = false
            }
            typecheck::target.imports = nil
            jump 'recheck
        }
    }
    if base::debug.ast_dump.length() > 0 {
        dump_syntax(pkg, info, files, "midway after recheck")
    }
    let range_info = rangefunc::rewrite(pkg, info, files)
    if base::debug.ast_dump.length() > 0 {
        dump_syntax(pkg, info, files, "rangefunc")
    }
    return (pkg, info, range_info)
}

function dump_syntax(pkg: &types2::Package, info: &types2::Info, files: [&syntax::File], phase: string) {
    for file in files {
        for decl in file.decl_list {
            {
                let (fn, ok) = try_as<&syntax::FuncDecl>(decl)
                if ok {
                    if match_ast_dump(fn) {
                        dump_node_html(pkg, file, info, fn, phase, fn)
                    }
                }
            }
        }
    }
}

// A cycleFinder detects anonymous interface cycles (go.dev/issue/56103).
struct CycleFinder {
    cyclic: {&types2::Interface: boolean},
}

// CycleFinder.has_cycle reports whether typ is part of an anonymous interface cycle.
function (mutable f: &CycleFinder).has_cycle(mutable typ: &types2::Interface) -> boolean {
    {
        let mutable i = 0
        while i < typ.num_methods() {
            if f.visit(typ.method(i).type()) {
                return true
            }
            i += 1
        }
    }
    return false
}

// CycleFinder.visit recursively walks typ0 to check any referenced interface types.
function (mutable f: &CycleFinder).visit(mutable typ0: types2::Type) -> boolean {
    loop {
        {
            let typ = types2::unalias(typ0)
            when typ is {
                _ => {
                    base::fatalf("unexpected type: %T", typ)
                }
                &types2::Basic | &types2::Named | &types2::TypeParam => {
                    return false
                }
                &types2::Pointer as typ => {
                    typ0 = typ.elem()
                }
                &types2::Array as typ => {
                    typ0 = typ.elem()
                }
                &types2::Chan as typ => {
                    typ0 = typ.elem()
                }
                &types2::Map as typ => {
                    if f.visit(typ.key()) {
                        return true
                    }
                    typ0 = typ.elem()
                }
                &types2::Slice as typ => {
                    typ0 = typ.elem()
                }
                &types2::Struct as typ => {
                    {
                        let mutable i = 0
                        while i < typ.num_fields() {
                            if f.visit(typ.field(i).type()) {
                                return true
                            }
                            i += 1
                        }
                    }
                    return false
                }
                &types2::Interface as typ => {
                    if typ.num_explicit_methods() == 0 and typ.num_embeddeds() == 0 {
                        return false
                    }
                    {
                        let (x, ok) = f.cyclic[typ]
                        if ok {
                            return x
                        }
                    }
                    if f.cyclic == nil {
                        f.cyclic = ({&types2::Interface: boolean})::new()
                    }
                    f.cyclic[typ] = true
                    if f.has_cycle(typ) {
                        return true
                    }
                    f.cyclic[typ] = false
                    return false
                }
                &types2::Signature as typ => {
                    return f.visit(typ.params()) or f.visit(typ.results())
                }
                &types2::Tuple as typ => {
                    {
                        let mutable i = 0
                        while i < typ.len() {
                            if f.visit(typ.at(i).type()) {
                                return true
                            }
                            i += 1
                        }
                    }
                    return false
                }
            }
        }
    }
}
