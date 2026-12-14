// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the Check function, which drives type-checking.

// Translated from go1.27.5 src/go/types/check.go
module types

import fmt
import go.ast
import go.constant
import go.token
import internal.types.errors as .
import os

// nopos, noposn indicate an unknown position
let mutable nopos: token::Pos

let noposn = nopos as AtPos

// debugging/development support
const DEBUG = false

// position tracing for panics during type checking
const TRACE_POS = true

// ExprInfo stores information about an untyped expression.
struct ExprInfo {
    is_lhs: boolean,
    mode: OperandMode,
    typ: &Basic,
    val: constant::Value,
}

// An environment represents the environment within which an object is
// type-checked.
struct Environment {
    decl: &DeclInfo,
    scope: &Scope,
    version: GoVersion,
    iota: constant::Value,
    errpos: Positioner,
    in_t_param_list: boolean,
    sig: &Signature,
    is_panic: {&ast::CallExpr: boolean},
    has_label: boolean,
    has_call_or_recv: boolean,
    expr_pos: token::Pos,
}

// Environment.lookup_scope looks up name in the current environment and if an object
// is found it returns the scope containing the object and the object.
// Otherwise it returns (nil, nil).
// Note that obj.Parent() may be different from the returned scope if the
// object was inserted into the scope and already had a parent at that
// time (see Scope.Insert). This can only happen for dot-imported objects
// whose parent is the scope of the package that exported them.
function (env: &Environment).lookup_scope(name: string) -> (&Scope, Object) {
    {
        let mutable s = env.scope
        while s != nil {
            {
                let obj = s.lookup(name)
                if obj != nil and (not env.expr_pos.is_valid() or cmp_pos(obj.scope_pos(), env.expr_pos) <= 0) {
                    return (s, obj)
                }
            }
            s = s.parent_field
        }
    }
    return (nil, nil)
}

// Environment.lookup is like lookupScope but it only returns the object (or nil).
function (mutable env: &Environment).lookup(name: string) -> Object {
    let (_, obj) = env.lookup_scope(name)
    return obj
}

// An importKey identifies an imported package by import path and source directory
// (directory containing the file containing the import). In practice, the directory
// may always be the same, or may not matter. Given an (import path, directory), an
// importer must always return the same package (but given two different import paths,
// an importer may still return the same package by mapping them to the same package
// paths).
struct ImportKey {
    path: string,
    dir: string,
}

// A dotImportKey describes a dot-imported object in the given scope.
struct DotImportKey {
    scope: &Scope,
    name: string,
}

// An action describes a (delayed) action.
struct Action {
    version: GoVersion,
    f: () -> unit,
    desc: &ActionDesc,
}

// If debug is set, describef sets a printf-formatted description for action a.
// Otherwise, it is a no-op.
function (mutable a: &Action).describef(pos: Positioner, format: string, args: [any]...) {
    if DEBUG {
        a.desc = &ActionDesc { pos: pos, format: format, args: args }
    }
}

// An actionDesc provides information on an action.
// For debugging only.
struct ActionDesc {
    pos: Positioner,
    format: string,
    args: [any],
}

// A Checker maintains the state of the type checker.
// It must be created with `new_checker`.
export struct Checker {
    conf: &Config,
    ctxt: &Context,
    fset: &token::FileSet,
    pkg: &Package,
    export info: &Info,
    next_id: uint64,
    obj_map: {Object: &DeclInfo},
    obj_list: [Object],
    imp_map: {ImportKey: &Package},
    pkg_path_map: {string: {string: boolean}},
    seen_pkg_map: {&Package: boolean},
    files_field: [&ast::File],
    versions: {&ast::File: string},
    imports: [&PkgName],
    dot_import_map: {DotImportKey: &PkgName},
    broken_aliases: {&TypeName: boolean},
    union_type_sets: {&Union: &TypeSet},
    used_vars: {&Var: boolean},
    used_pkg_names: {&PkgName: boolean},
    mono: MonoGraph,
    first_err: Error,
    methods: {&TypeName: [&Func]},
    untyped: {ast::Expr: ExprInfo},
    delayed: [Action],
    obj_path: [Object],
    obj_path_idx: {Object: integer},
    cleaners: [Cleaner],
    environment: Environment,
    pos_stack: [Positioner],
    indent: integer,
}

export function (self_recv: Checker).object_of(id: &ast::Ident) -> Object {
    return self_recv.info.object_of(id)
}

export function (self_recv: Checker).pkg_name_of(imp: &ast::ImportSpec) -> &PkgName {
    return self_recv.info.pkg_name_of(imp)
}

export function (self_recv: Checker).type_of(e: ast::Expr) -> Type {
    return self_recv.info.type_of(e)
}

function (self_recv: &Checker).lookup(name: string) -> Object {
    return self_recv.environment.lookup(name)
}

function (self_recv: &Checker).lookup_scope(name: string) -> (&Scope, Object) {
    return self_recv.environment.lookup_scope(name)
}

function (self_recv: Checker).record_types() -> boolean {
    return self_recv.info.record_types()
}

// Checker.add_decl_dep adds the dependency edge (check.decl -> to) if check.decl exists
function (check: &Checker).add_decl_dep(to: Object) {
    let mutable from = check.environment.decl
    if from == nil {
        return
    }
    {
        let (_, found) = check.obj_map[to]
        if not found {
            return
        }
    }
    from.add_dep(to)
}

function (mutable check: &Checker).remember_untyped(e: ast::Expr, lhs: boolean, mode: OperandMode, typ: &Basic, val: constant::Value) {
    let mutable m = check.untyped
    if m == nil {
        m = ({ast::Expr: ExprInfo})::new()
        check.untyped = m
    }
    m[e] = ExprInfo { is_lhs: lhs, mode: mode, typ: typ, val: val }
}

// Checker.later pushes f on to the stack of actions that will be processed later;
// either at the end of the current statement, or in case of a local constant
// or variable declaration, before the constant or variable is in scope
// (so that f still sees the scope before any new declarations).
// later returns the pushed action so one can provide a description
// via action.describef for debugging, if desired.
function (mutable check: &Checker).later(f: () -> unit) -> &Action {
    let i = check.delayed.length()
    check.delayed = check.delayed.appending(Action { version: check.environment.version, f: f })
    return &check.delayed[i]
}

// Checker.push pushes obj onto the object path and records its index in the path index map.
function (mutable check: &Checker).push(obj: Object) {
    if check.obj_path_idx == nil {
        check.obj_path_idx = ({Object: integer})::new()
    }
    check.obj_path_idx[obj] = check.obj_path.length()
    check.obj_path = check.obj_path.appending(obj)
}

// Checker.pop pops an object from the object path and removes it from the path index map.
function (mutable check: &Checker).pop() {
    let i = check.obj_path.length() - 1
    let obj = check.obj_path[i]
    check.obj_path[i] = nil
    check.obj_path = check.obj_path[..<i]
    check.obj_path_idx.remove(obj)
}

interface Cleaner {
    private function cleanup()
}

// Checker.needs_cleanup records objects/types that implement the cleanup method
// which will be called at the end of type-checking.
function (mutable check: &Checker).needs_cleanup(c: Cleaner) {
    check.cleaners = check.cleaners.appending(c)
}

// new_checker returns a new `Checker` instance for a given package.
// `Package` files may be added incrementally via checker.Files.
export function new_checker(mutable conf: &Config, fset: &token::FileSet, pkg: &Package, mutable info: &Info) -> &Checker {
    if conf == nil {
        conf = &Config {}
    }
    if info == nil {
        info = &Info {}
    }
    return &Checker {
        conf: conf,
        ctxt: conf.context,
        fset: fset,
        pkg: pkg,
        info: info,
        obj_map: ({Object: &DeclInfo})::new(),
        imp_map: ({ImportKey: &Package})::new(),
        used_vars: ({&Var: boolean})::new(),
        used_pkg_names: ({&PkgName: boolean})::new(),
    }
}

// Checker.init_files initializes the files-specific portion of checker.
// The provided files must all belong to the same package.
function (mutable check: &Checker).init_files(files: [&ast::File]) {
    check.files_field = nil
    check.imports = nil
    check.dot_import_map = nil
    check.first_err = nil
    check.methods = nil
    check.untyped = nil
    check.delayed = nil
    check.obj_path = nil
    check.obj_path_idx = nil
    check.cleaners = nil
    check.used_vars = ({&Var: boolean})::new()
    check.used_pkg_names = ({&PkgName: boolean})::new()
    let mutable pkg = check.pkg
    for file in files {
        {
            let name = file.name.name
            when pkg.name_field is {
                "" => {
                    if name != "_" {
                        pkg.name_field = name
                    } else {
                        check.error(file.name, BLANK_PKG_NAME, "invalid package name _")
                    }
                    {
                        check.files_field = check.files_field.appending(file)
                    }
                }
                name => {
                    check.files_field = check.files_field.appending(file)
                }
                _ => {
                    check.errorf(file.package as AtPos, MISMATCHED_PKG_NAME, "package %s; expected package %s", name, pkg.name_field)
                }
            }
        }
    }
    let mutable versions = check.info.file_versions
    if versions == nil {
        versions = ({&ast::File: string})::new()
    }
    check.versions = versions
    let pkg_version = as_go_version(check.conf.go_version)
    if pkg_version.is_valid() and files.length() > 0 and pkg_version.cmp(go_current) > 0 {
        check.errorf(files[0], TOO_NEW, "package requires newer Go version %v (application built with %v)", pkg_version, go_current)
    }
    for file in check.files_field {
        let mutable v = check.conf.go_version
        {
            let file_version = as_go_version(file.go_version)
            if file_version.is_valid() {
                v = version_max(file_version, go1_21) as string
                if file_version.cmp(go_current) > 0 {
                    check.errorf(file.name, TOO_NEW, "file requires newer Go version %v (application built with %v)", file_version, go_current)
                }
            }
        }
        versions[file] = v
    }
}

function version_max(a: GoVersion, b: GoVersion) -> GoVersion {
    if a.cmp(b) < 0 {
        return b
    }
    return a
}

// Checker.push_pos pushes pos onto the pos stack.
function (mutable check: &Checker).push_pos(pos: Positioner) {
    check.pos_stack = check.pos_stack.appending(pos)
}

// Checker.pop_pos pops from the pos stack.
function (mutable check: &Checker).pop_pos() {
    check.pos_stack = check.pos_stack[..<check.pos_stack.length() - 1]
}

// A bailout panic is used for early termination.
struct Bailout {}

function (mutable check: &Checker).handle_bailout(mutable err: &Error) {
    {
        let p = recover()
        when p is {
            nil | Bailout => {
                *err = check.first_err
            }
            _ => {
                if check.pos_stack.length() > 0 {
                    let do_print = function(ps: [Positioner]) {
                        {
                            let mutable i = ps.length() - 1
                            while i >= 0 {
                                fmt::fprintf(os::stderr, "\t%v\n", check.fset.position(ps[i].pos()))
                                i -= 1
                            }
                        }
                    }
                    fmt::fprintln(os::stderr, "The following panic happened checking types near:")
                    if check.pos_stack.length() <= 10 {
                        do_print(check.pos_stack)
                    } else {
                        do_print(check.pos_stack[check.pos_stack.length() - 5..])
                        fmt::fprintln(os::stderr, "\t...")
                        do_print(check.pos_stack[..<5])
                    }
                }
                panic(p)
            }
        }
    }
}

// Checker.files checks the provided files as part of the checker's package.
export function (mutable check: &Checker).files(files: [&ast::File]) -> Error {
    let mutable err: Error = nil
    if check.pkg == unsafe {
        return nil
    }
    defer check.handle_bailout(&err)
    check.check_files(files)
    return err
}

// Checker.check_files type-checks the specified files. Errors are reported as
// a side effect, not by returning early, to ensure that well-formed
// syntax is properly type annotated even in a package containing
// errors.
function (mutable check: &Checker).check_files(files: [&ast::File]) {
    let print = function(msg: string) {
        if check.conf.trace {
            fmt::println()
            fmt::println(msg)
        }
    }
    print("== initFiles ==")
    check.init_files(files)
    print("== collectObjects ==")
    check.collect_objects()
    print("== sortObjects ==")
    check.sort_objects()
    print("== directCycles ==")
    check.direct_cycles()
    print("== packageObjects ==")
    check.package_objects()
    print("== processDelayed ==")
    check.process_delayed(0)
    print("== cleanup ==")
    check.cleanup()
    print("== initOrder ==")
    check.init_order()
    if not check.conf.disable_unused_import_check {
        print("== unusedImports ==")
        check.unused_imports()
    }
    print("== recordUntyped ==")
    check.record_untyped()
    if check.first_err == nil {
        check.monomorph()
    }
    check.pkg.go_version_field = check.conf.go_version
    check.pkg.complete_field = true
    check.imports = nil
    check.dot_import_map = nil
    check.pkg_path_map = nil
    check.seen_pkg_map = nil
    check.broken_aliases = nil
    check.union_type_sets = nil
    check.used_vars = nil
    check.used_pkg_names = nil
    check.ctxt = nil
}

// Checker.process_delayed processes all delayed actions pushed after top.
function (mutable check: &Checker).process_delayed(top: integer) {
    let saved_version = check.environment.version
    {
        let mutable i = top
        while i < check.delayed.length() {
            let a = &check.delayed[i]
            if check.conf.trace {
                if a.desc != nil {
                    check.trace(a.desc.pos.pos(), "-- " + a.desc.format, a.desc.args...)
                } else {
                    check.trace(nopos, "-- delayed %p", a.f)
                }
            }
            check.environment.version = a.version
            a.f()
            if check.conf.trace {
                fmt::println()
            }
            i += 1
        }
    }
    assert(top <= check.delayed.length())
    check.delayed = check.delayed[..<top]
    check.environment.version = saved_version
}

// Checker.cleanup runs cleanup for all collected cleaners.
function (mutable check: &Checker).cleanup() {
    {
        let mutable i = 0
        while i < check.cleaners.length() {
            check.cleaners[i].cleanup()
            i += 1
        }
    }
    check.cleaners = nil
}

// go/types doesn't support recording of types directly in the AST.
// dummy function to match types2 code.
function (check: &Checker).record_type_and_value_in_syntax(x: ast::Expr, mode: OperandMode, typ: Type, val: constant::Value) {
}

// go/types doesn't support recording of types directly in the AST.
// dummy function to match types2 code.
function (check: &Checker).record_comma_ok_types_in_syntax(x: ast::Expr, t0: Type, t1: Type) {
}

// instantiated_ident determines the identifier of the type instantiated in expr.
// Helper function for recordInstance in recording.go.
function instantiated_ident(expr: ast::Expr) -> &ast::Ident {
    let mutable sel_or_ident: ast::Expr = nil
    when expr is {
        &ast::IndexExpr as e => {
            sel_or_ident = e.x
        }
        &ast::IndexListExpr as e => {
            sel_or_ident = e.x
        }
        &ast::SelectorExpr | &ast::Ident as e => {
            sel_or_ident = e
        }
    }
    when sel_or_ident is {
        &ast::Ident as x => {
            return x
        }
        &ast::SelectorExpr as x => {
            return x.sel
        }
    }
    panic(sprintf(nil, nil, true, "instantiated ident not found; please report: %s", expr))
}
