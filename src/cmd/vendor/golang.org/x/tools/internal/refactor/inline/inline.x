// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/inline/inline.go
module inline

import bytes
import fmt
import go.ast
import go.constant
import go.format
import go.parser
import go.token
import go.types
import maps
import path as pathpkg
import reflect
import slices
import strings
import "golang.org/x/tools/go/ast/astutil"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/astutil" as internalastutil
import "golang.org/x/tools/internal/astutil/free"
import "golang.org/x/tools/internal/packagepath"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

// A Caller describes the function call and its enclosing context.
// The client is responsible for populating this struct and passing it to Inline.
export struct Caller {
    export fset: &token::FileSet,
    export types: &types::Package,
    export info: &types::Info,
    export file: &ast::File,
    export call: &ast::CallExpr,
    export count_uses: (&types::PkgName) -> integer,
    path: [ast::Node],
    enclosing_func: &ast::FuncDecl,
}

alias Logger = (string, [any]) -> unit

// Options specifies parameters affecting the inliner algorithm.
// All fields are optional.
export struct Options {
    export logf: Logger,
    export ignore_effects: boolean,
}

// Result holds the result of code transformation.
export struct Result {
    export edits: [refactor::Edit],
    export literalized: boolean,
    export binding_decl: boolean,
}

// inline inlines the called function (callee) into the function call (caller)
// and returns the updated, formatted content of the caller source file.
// Inline does not mutate any public fields of Caller or Callee.
export function inline(caller: &Caller, callee: &Callee, mutable opts: &Options) -> (&Result, Error) {
    let mutable copy = *opts
    opts = &copy
    if opts.logf == nil {
        opts.logf = function(_: string, _: [any]...) {
        }
    }
    let mutable st = &State { caller: caller, callee: callee, opts: opts }
    return st.inline()
}

// State holds the working state of the inliner.
struct State {
    caller: &Caller,
    callee: &Callee,
    opts: &Options,
}

function (mutable st: &State).inline() -> (&Result, Error) {
    let logf = st.opts.logf
    let mutable caller = st.caller
    let callee = st.callee
    logf("inline %s @ %v", debug_format_node(caller.fset, caller.call), caller.fset.position_for(caller.call.lparen, false))
    if ast::is_generated(caller.file) {
        return (nil, fmt::errorf("cannot inline calls from generated files"))
    }
    let (mutable res, err) = st.inline_call()
    if err != nil {
        return (nil, err)
    }
    assert(res.old != nil, "old is nil")
    assert(res.new != nil, "new is nil")
    {
        let (new, ok) = try_as<ast::Expr>(res.new)
        if ok {
            let parent = caller.path[slices::index(caller.path, res.old) + 1]
            res.new = internalastutil::maybe_parenthesize(parent, assert_as<ast::Expr>(res.old), new)
        }
    }
    let mutable elide_braces = res.elide_braces
    if not elide_braces {
        {
            let (new_block, ok) = try_as<&ast::BlockStmt>(res.new)
            if ok {
                let i = slices::index(caller.path, res.old)
                let parent = caller.path[i + 1]
                let mutable body: [ast::Stmt] = nil
                when parent is {
                    &ast::BlockStmt as parent => {
                        body = parent.list
                    }
                    &ast::CommClause as parent => {
                        body = parent.body
                    }
                    &ast::CaseClause as parent => {
                        body = parent.body
                    }
                }
                if body != nil {
                    let mutable caller_names = declares(body)
                    let add_field_names = function(fields: &ast::FieldList) {
                        if fields != nil {
                            for field in fields.list {
                                for id in field.names {
                                    caller_names[id.name] = true
                                }
                            }
                        }
                    }
                    when caller.path[i + 2] is {
                        &ast::FuncDecl as f => {
                            add_field_names(f.recv)
                            add_field_names(f.type.params)
                            add_field_names(f.type.results)
                        }
                        &ast::FuncLit as f => {
                            add_field_names(f.type.params)
                            add_field_names(f.type.results)
                        }
                    }
                    if caller_labels(caller.path).length() > 0 {
                        logf("keeping block braces: caller uses control labels")
                    } else if intersects(declares(new_block.list), caller_names) {
                        logf("keeping block braces: avoids name conflict")
                    } else {
                        elide_braces = true
                    }
                }
            }
        }
    }
    let mutable edits: [refactor::Edit] = nil
    {
        let mutable out = bytes::Buffer {}
        if elide_braces {
            for (i, stmt) in (assert_as<&ast::BlockStmt>(res.new)).list {
                if i > 0 {
                    out.write_byte('\n')
                }
                {
                    let err = format::node(&out, caller.fset, stmt)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
        } else {
            {
                let err = format::node(&out, caller.fset, res.new)
                if err != nil {
                    return (nil, err)
                }
            }
        }
        edits = edits.appending(refactor::Edit { pos: res.old.pos(), end: res.old.end(), new_text: out.bytes() })
    }
    for imp in res.new_imports {
        if not packagepath::can_import(caller.types.path(), imp.path) {
            return (nil, fmt::errorf("can't inline function %v as its body refers to inaccessible package %q", callee, imp.path))
        }
        let mutable name = ""
        if imp.explicit {
            name = imp.name
        }
        edits = edits.extend(refactor::add_import_edits(caller.file, name, imp.path))
    }
    let mutable literalized = false
    {
        let (call, ok) = try_as<&ast::CallExpr>(res.new)
        if ok and is<&ast::FuncLit>(call.fun) {
            literalized = true
        }
    }
    for old_import in res.old_imports {
        let mutable spec = old_import.spec
        let mutable pos = spec.pos()
        {
            let mutable doc = spec.doc
            if doc != nil {
                pos = doc.pos()
            }
        }
        let mutable end = spec.end()
        {
            let mutable doc = spec.comment
            if doc != nil {
                end = doc.end()
            }
        }
        for decl in caller.file.decls {
            let (mutable decl, ok) = try_as<&ast::GenDecl>(decl)
            if not (ok and decl.tok == token::IMPORT) {
                break
            }
            if internalastutil::node_contains_pos(decl, spec.pos()) and not decl.rparen.is_valid() {
                pos = decl.pos()
                {
                    let mutable doc = decl.doc
                    if doc != nil {
                        pos = doc.pos()
                    }
                }
                end = decl.end()
                break
            }
        }
        edits = edits.appending(refactor::Edit { pos: pos, end: end })
    }
    return (&Result { edits: edits, literalized: literalized, binding_decl: res.binding_decl }, nil)
}

// An oldImport is an import that will be deleted from the caller file.
struct OldImport {
    pkg_name: &types::PkgName,
    spec: &ast::ImportSpec,
}

// A newImport is an import that will be added to the caller file.
struct NewImport {
    name: string,
    path: string,
    explicit: boolean,
}

// ImportState tracks information about imports.
struct ImportState {
    logf: (string, [any]) -> unit,
    caller: &Caller,
    import_map: {string: [string]},
    new_imports: [NewImport],
    old_imports: [OldImport],
}

// new_import_state returns an importState with initial information about the caller's imports.
function new_import_state(logf: (string, [any]) -> unit, caller: &Caller, callee: &GobCallee) -> &ImportState {
    let mutable ist = &ImportState { logf: logf, caller: caller, import_map: ({string: [string]})::new() }
    let mutable count_uses = caller.count_uses
    if count_uses == nil {
        let mutable uses = ({&types::PkgName: integer})::new()
        for obj in caller.info.uses.values() {
            {
                let (pkgname, ok) = try_as<&types::PkgName>(obj)
                if ok {
                    uses[pkgname] += 1
                }
            }
        }
        count_uses = function(pkgname: &types::PkgName) -> integer {
            return uses[pkgname]
        }
    }
    for imp in caller.file.imports {
        {
            let (mutable pkg_name, ok) = imported_pkg_name(caller.info, imp)
            if ok and pkg_name.name() != "." and pkg_name.name() != "_" {
                let mutable needed = true
                {
                    let (sel, ok) = try_as<&ast::SelectorExpr>(ast::unparen(caller.call.fun))
                    if ok and is<&ast::Ident>(sel.x) and caller.info.uses[assert_as<&ast::Ident>(sel.x)] == pkg_name and count_uses(pkg_name) == 1 {
                        needed = false
                        for obj in callee.free_objs {
                            if obj.pkg_path == pkg_name.imported().path() and obj.shadow[pkg_name.name()] == 0 {
                                needed = true
                                break
                            }
                        }
                    }
                }
                if needed {
                    let path = pkg_name.imported().path()
                    ist.import_map[path] = ist.import_map[path].appending(pkg_name.name())
                } else {
                    ist.old_imports = ist.old_imports.appending(OldImport { pkg_name: pkg_name, spec: imp })
                }
            }
        }
    }
    return ist
}

// ImportState.import_name finds an existing import name to use in a particular shadowing
// context. It is used to determine the set of new imports in
// localName, and is also used for writing out names in inlining
// strategies below.
function (mutable i: &ImportState).import_name(pkg_path: string, shadow: ShadowMap) -> string {
    for name in i.import_map[pkg_path] {
        if shadow[name] == 0 {
            let found = i.caller.lookup(name)
            if is<&types::PkgName>(found) or found == nil {
                return name
            }
        }
    }
    return ""
}

// ImportState.find_new_local_name returns a new local package name to use in a particular shadowing context.
// It considers the existing local name used by the callee, or construct a new local name
// based on the package name.
function (mutable i: &ImportState).find_new_local_name(pkg_name: string, callee_pkg_name: string, shadow: ShadowMap) -> string {
    let newly_added = function(name: string) -> boolean {
        return slices::contains_func(i.new_imports, function(n: NewImport) -> boolean {
            return n.name == name
        })
    }
    let shadowed_in_caller = function(name: string) -> boolean {
        let obj = i.caller.lookup(name)
        if obj == nil {
            return false
        }
        return not slices::contains_func(i.old_imports, function(o: OldImport) -> boolean {
            return o.pkg_name == obj
        })
    }
    if shadow[callee_pkg_name] == 0 and not shadowed_in_caller(callee_pkg_name) and not newly_added(callee_pkg_name) and callee_pkg_name != "init" {
        return callee_pkg_name
    }
    let base = pkg_name
    let mutable name = base
    {
        let mutable n = 0
        while shadow[name] != 0 or shadowed_in_caller(name) or newly_added(name) or name == "init" {
            name = fmt::sprintf("%s%d", base, n)
            n += 1
        }
    }
    return name
}

// ImportState.local_name returns the local name for a given imported package path,
// adding one if it doesn't exists.
function (mutable i: &ImportState).local_name(pkg_path: string, pkg_name: string, callee_pkg_name: string, shadow: ShadowMap) -> string {
    {
        let name = i.import_name(pkg_path, shadow)
        if name != "" {
            return name
        }
    }
    let name = i.find_new_local_name(pkg_name, callee_pkg_name, shadow)
    i.logf("adding import %s %q", name, pkg_path)
    i.new_imports = i.new_imports.appending(NewImport { name: name, path: pkg_path, explicit: name != pkg_name or name != pathpkg::base(pkg_path) })
    i.import_map[pkg_path] = i.import_map[pkg_path].appending(name)
    return name
}

struct InlineCallResult {
    new_imports: [NewImport],
    old_imports: [OldImport],
    elide_braces: boolean,
    binding_decl: boolean,
    old: ast::Node,
    new: ast::Node,
}

// State.inline_call returns a pair of an old node (the call, or something
// enclosing it) and a new node (its replacement, which may be a
// combination of caller, callee, and new nodes), along with the set
// of new imports needed.
// TODO(adonovan): rethink the 'result' interface. The assumption of a
// one-to-one replacement seems fragile. One can easily imagine the
// transformation replacing the call and adding new variable
// declarations, for example, or replacing a call statement by zero or
// many statements.)
// NOTE(rfindley): we've sort-of done this, with the 'elideBraces' flag that
// allows inlining a statement list. However, due to loss of comments, more
// sophisticated rewrites are challenging.
// TODO(rfindley): see if we can reduce the amount of comment lossiness by
// using printer.CommentedNode, which has been useful elsewhere.
// TODO(rfindley): inlineCall is getting very long, and very stateful, making
// it very hard to read. The following refactoring may improve readability and
// maintainability:
// - Rename 'state' to 'callsite', since that is what it encapsulates.
// - Add results of pre-processing analysis into the callsite struct, such as
// the effective importMap, new/old imports, arguments, etc. Essentially
// anything that resulted from initial analysis of the call site, and which
// may be useful to inlining strategies.
// - Delegate this call site analysis to a constructor or initializer, such
// as 'analyzeCallsite', so that it does not consume bandwidth in the
// 'inlineCall' logical flow.
// - Once analyzeCallsite returns, the callsite is immutable, much in the
// same way as the Callee and Caller are immutable.
// - Decide on a standard interface for strategies (and substrategies), such
// that they may be delegated to a separate method on callsite.
// In this way, the logical flow of inline call will clearly follow the
// following structure:
// 1. Analyze the call site.
// 2. Try strategies, in order, until one succeeds.
// 3. Process the results.
// If any expensive analysis may be avoided by earlier strategies, it can be
// encapsulated in its own type and passed to subsequent strategies.
function (mutable st: &State).inline_call() -> (&InlineCallResult, Error) {
    let logf = st.opts.logf
    let mutable caller = st.caller
    let callee = &st.callee.impl
    check_info_fields(caller.info)
    let mutable callee_symbol = typeutil::static_callee(caller.info, caller.call)
    if callee_symbol == nil {
        return (nil, fmt::errorf("cannot inline: not a static function call"))
    }
    let same_pkg = caller.types.path() == callee.pkg_path
    if not same_pkg and callee.unexported.length() > 0 {
        return (nil, fmt::errorf("cannot inline call to %s because body refers to non-exported %s", callee.name, callee.unexported[0]))
    }
    let caller_go_version = caller.info.file_versions[caller.file]
    if caller_go_version != "" and callee.go_version != "" and versions::before(caller_go_version, callee.go_version) {
        return (nil, fmt::errorf("cannot inline call to %s (declared using %s) into a file using %s", callee.name, callee.go_version, caller_go_version))
    }
    (caller.path, _) = astutil::path_enclosing_interval(caller.file, caller.call.pos(), caller.call.end())
    for n in caller.path {
        {
            let (decl, ok) = try_as<&ast::FuncDecl>(n)
            if ok {
                caller.enclosing_func = decl
                break
            }
        }
    }
    let mutable assign1: (&types::Var) -> boolean = nil
    {
        let mutable updated_locals = ({&types::Var: boolean})::new()
        if caller.enclosing_func != nil {
            escape(caller.info, caller.enclosing_func, function(v: &types::Var, _: boolean) {
                updated_locals[v] = true
            })
            logf("multiple-assignment vars: %v", updated_locals)
        }
        assign1 = function(v: &types::Var) -> boolean {
            return not updated_locals[v]
        }
    }
    let istate = new_import_state(logf, caller, callee)
    let (obj_renames, mutable err) = st.rename_free_objs(istate)
    if err != nil {
        return (nil, err)
    }
    let mutable res = &InlineCallResult { new_imports: istate.new_imports, old_imports: istate.old_imports }
    let mutable callee_fset: &token::FileSet = nil
    let mutable callee_decl: &ast::FuncDecl = nil
    (callee_fset, callee_decl, err) = parse_compact(callee.content)
    if err != nil {
        return (nil, err)
    }
    let replace_callee_id = function(offset: integer, mutable repl: ast::Expr, unpack_variadic: boolean) {
        let (path, id) = find_ident(callee_decl, callee_decl.pos() + (offset as token::Pos))
        logf("- replace id %q @ #%d to %q", id.name, offset, debug_format_node(callee_fset, repl))
        {
            let (lit, ok) = try_as<&ast::CompositeLit>(repl)
            if ok and unpack_variadic and path.length() > 0 {
                {
                    let (mutable call, ok) = try_as<&ast::CallExpr>(last(path))
                    if ok and call.ellipsis.is_valid() and id == last(call.args) {
                        call.args = call.args[..<call.args.length() - 1].extend(lit.elts)
                        call.ellipsis = token::NO_POS
                        return
                    }
                }
            }
        }
        if path.length() > 0 {
            repl = internalastutil::maybe_parenthesize(last(path), id, repl)
        }
        replace_node(callee_decl, id, repl)
    }
    for ref in callee.free_refs {
        {
            let repl = obj_renames[ref.object]
            if repl != nil {
                replace_callee_id(ref.offset, repl, false)
            }
        }
    }
    let mutable args: [&Argument] = nil
    (args, err) = st.arguments(caller, callee_decl, assign1)
    if err != nil {
        return (nil, err)
    }
    let mutable params: [&Parameter] = nil
    {
        let mutable sig = assert_as<&types::Signature>(callee_symbol.type())
        if sig.recv() != nil {
            params = params.appending(&Parameter { obj: sig.recv(), field_type: callee_decl.recv.list[0].type, info: callee.params[0] })
        }
        let mutable types: [ast::Expr] = nil
        for field in callee_decl.type.params.list {
            if field.names == nil {
                types = types.appending(field.type)
            } else {
                for _ in 0..<field.names.length() {
                    types = types.appending(field.type)
                }
            }
        }
        {
            let mutable i = 0
            while i < sig.params().len() {
                params = params.appending(&Parameter { obj: sig.params().at(i), field_type: types[i], info: callee.params[params.length()] })
                i += 1
            }
        }
        if sig.variadic() {
            let mutable last_param = last(params)
            if args.length() > 0 and last(args).spread {
                last_param.variadic = true
            } else {
                let mutable last_param_field = last(callee_decl.type.params.list)
                last_param_field.type = &ast::ArrayType { elt: (assert_as<&ast::Ellipsis>(last_param_field.type)).elt }
                if caller.call.ellipsis.is_valid() {
                } else {
                    let n = params.length() - 1
                    let ordinary = args[..<n]
                    let extra = args[n..]
                    let mutable elts: [ast::Expr] = nil
                    let freevars = ({string: boolean})::new()
                    let mutable pure = true
                    let mutable effects = false
                    for arg in extra {
                        elts = elts.appending(arg.expr)
                        pure = pure and arg.pure
                        effects = effects or arg.effects
                        maps::copy(freevars, arg.freevars)
                    }
                    args = ordinary.appending(&Argument {
                        expr: &ast::CompositeLit { type: last_param_field.type, elts: elts },
                        typ: last_param.obj.type(),
                        constant: nil,
                        pure: pure,
                        effects: effects,
                        duplicable: false,
                        freevars: freevars,
                        variadic: true,
                    })
                }
            }
        }
    }
    let type_args = st.type_arguments(caller.call)
    if type_args.length() != callee.type_params.length() {
        return (nil, fmt::errorf("cannot inline: type parameter inference is not yet supported"))
    }
    {
        let err = substitute_type_params(logf, callee.type_params, type_args, params, replace_callee_id)
        if err != nil {
            return (nil, err)
        }
    }
    for (i, arg) in args {
        logf("arg #%d: %s pure=%t effects=%t duplicable=%t free=%v type=%v", i, debug_format_node(caller.fset, arg.expr), arg.pure, arg.effects, arg.duplicable, arg.freevars, arg.typ)
    }
    substitute(logf, caller, params, args, callee.effects, callee.falcon, replace_callee_id)
    update_callee_params(callee_decl, params)
    let binding_decl = create_binding_decl(logf, caller, args, callee_decl, callee.results)
    let mutable remaining_args: [ast::Expr] = nil
    for arg in args {
        if arg != nil {
            remaining_args = remaining_args.appending(arg.expr)
        }
    }
    if callee_decl.body.list.length() == 0 {
        logf("strategy: reduce call to empty body")
        {
            let stmt = call_stmt(caller.path, false)
            if stmt != nil {
                res.old = stmt
                {
                    let mutable nargs = remaining_args.length()
                    if nargs > 0 {
                        {
                            let last_1 = last(args)
                            if last_1 != nil and last_1.spread {
                                let nspread = (assert_as<&types::Tuple>(last_1.typ)).len()
                                if args.length() > 1 {
                                    res.new = &ast::GenDecl { tok: token::VAR, specs: [&ast::ValueSpec { names: [make_ident("_")], values: [args[0].expr] }, &ast::ValueSpec { names: blanks<&ast::Ident>(nspread), values: [args[1].expr] }] }
                                    return (res, nil)
                                }
                                nargs = nspread
                            }
                        }
                        res.new = &ast::AssignStmt { lhs: blanks<ast::Expr>(nargs), tok: token::ASSIGN, rhs: remaining_args }
                    } else {
                        res.new = &ast::EmptyStmt {}
                    }
                }
                return (res, nil)
            }
        }
    }
    let all_results_unreferenced = forall(callee.results, function(i: integer, r: &ParamInfo) -> boolean {
        return r.refs.length() == 0
    })
    let need_binding_decl = not all_results_unreferenced or exists(params, function(i: integer, p: &Parameter) -> boolean {
        return p != nil
    })
    if callee_decl.body.list.length() == 1 and is<&ast::ReturnStmt>(callee_decl.body.list[0]) and (assert_as<&ast::ReturnStmt>(callee_decl.body.list[0])).results.length() > 0 {
        let mutable results = (assert_as<&ast::ReturnStmt>(callee_decl.body.list[0])).results
        let (parent, grandparent) = call_context(caller.path)
        {
            let (stmt, ok) = try_as<&ast::ExprStmt>(parent)
            if ok and (not need_binding_decl or binding_decl != nil) {
                logf("strategy: reduce stmt-context call to { return exprs }")
                clear_positions(callee_decl.body)
                if callee.valid_for_call_stmt {
                    logf("callee body is valid as statement")
                    if not need_binding_decl {
                        res.old = caller.call
                        res.new = results[0]
                    } else {
                        res.binding_decl = true
                        res.old = stmt
                        res.new = &ast::BlockStmt { list: [binding_decl.stmt, &ast::ExprStmt { x: results[0] }] }
                    }
                } else {
                    logf("callee body is not valid as statement")
                    let discard = &ast::AssignStmt { lhs: blanks<ast::Expr>(callee.num_results), tok: token::ASSIGN, rhs: results }
                    res.old = stmt
                    if not need_binding_decl {
                        res.new = discard
                    } else {
                        res.binding_decl = true
                        res.new = &ast::BlockStmt { list: [binding_decl.stmt, discard] }
                    }
                }
                return (res, nil)
            }
        }
        {
            let (stmt, ok) = try_as<&ast::AssignStmt>(parent)
            if ok and is<&ast::BlockStmt>(grandparent) and (not need_binding_decl or (binding_decl != nil and binding_decl.names.length() == 0)) {
                {
                    let (new_stmts, ok) = st.assign_stmts(stmt, results, istate.import_name)
                    if ok {
                        logf("strategy: reduce assign-context call to { return exprs }")
                        clear_positions(callee_decl.body)
                        let mutable block = &ast::BlockStmt { list: new_stmts }
                        if need_binding_decl {
                            res.binding_decl = true
                            block.list = prepend(binding_decl.stmt, block.list...)
                        }
                        res.elide_braces = true
                        res.old = stmt
                        res.new = block
                        return (res, nil)
                    }
                }
            }
        }
        if not need_binding_decl {
            clear_positions(callee_decl.body)
            let any_non_trivial_returns = has_non_trivial_return(callee.returns)
            if callee.num_results == 1 {
                logf("strategy: reduce expr-context call to { return expr }")
                if any_non_trivial_returns {
                    results[0] = convert(callee_decl.type.results.list[0].type, results[0])
                }
                res.old = caller.call
                res.new = results[0]
                return (res, nil)
            } else if not any_non_trivial_returns {
                logf("strategy: reduce spread-context call to { return expr }")
                res.old = parent
                {
                    let context = parent
                    when context is {
                        &ast::AssignStmt as context => {
                            let mutable assign = shallow_copy(context)
                            assign.rhs = results
                            res.new = assign
                        }
                        &ast::ValueSpec as context => {
                            let mutable spec = shallow_copy(context)
                            spec.values = results
                            res.new = spec
                        }
                        &ast::CallExpr as context => {
                            let mutable call = shallow_copy(context)
                            call.args = results
                            res.new = call
                        }
                        &ast::ReturnStmt as context => {
                            let mutable ret = shallow_copy(context)
                            ret.results = results
                            res.new = ret
                        }
                        _ => {
                            return (nil, fmt::errorf("internal error: unexpected context %T for spread call", context))
                        }
                    }
                }
                return (res, nil)
            }
        }
    }
    let (parent, _) = call_context(caller.path)
    {
        let (ret, ok) = try_as<&ast::ReturnStmt>(parent)
        if ok and ret.results.length() == 1 and tail_call_safe_return(caller, callee_symbol, callee) and not callee.has_bare_return and (not need_binding_decl or binding_decl != nil) and not has_label_conflict(caller.path, callee.labels) and all_results_unreferenced {
            logf("strategy: reduce tail-call")
            let mutable body = callee_decl.body
            clear_positions(body)
            if need_binding_decl {
                res.binding_decl = true
                body.list = prepend(binding_decl.stmt, body.list...)
            }
            res.old = ret
            res.new = body
            return (res, nil)
        }
    }
    {
        let stmt = call_stmt(caller.path, true)
        if stmt != nil and (not need_binding_decl or binding_decl != nil) and not callee.has_defer and not has_label_conflict(caller.path, callee.labels) and callee.returns.length() == 0 {
            logf("strategy: reduce stmt-context call to { stmts }")
            let mutable body = callee_decl.body
            let repl: ast::Stmt = body
            clear_positions(repl)
            if need_binding_decl {
                body.list = prepend(binding_decl.stmt, body.list...)
            }
            res.old = stmt
            res.new = repl
            return (res, nil)
        }
    }
    if args.length() == 2 and args[0] != nil and args[1] != nil and is<&types::Tuple>(args[1].typ) {
        return (nil, fmt::errorf("can't yet inline spread call to method"))
    }
    logf("strategy: literalization")
    let mutable func_lit = &ast::FuncLit { type: callee_decl.type, body: callee_decl.body }
    clear_positions(func_lit)
    if binding_decl != nil and all_results_unreferenced {
        func_lit.type.params.list = nil
        remaining_args = nil
        res.binding_decl = true
        func_lit.body.list = prepend(binding_decl.stmt, func_lit.body.list...)
    }
    let new_call = &ast::CallExpr { fun: func_lit, ellipsis: token::NO_POS, args: remaining_args }
    res.old = caller.call
    res.new = new_call
    return (res, nil)
}

// State.rename_free_objs computes the renaming of the callee's free identifiers.
// It returns a slice of names (identifiers or selector expressions) corresponding
// to the callee's free objects (gobCallee.FreeObjs).
function (mutable st: &State).rename_free_objs(mutable istate: &ImportState) -> ([ast::Expr], Error) {
    let mutable caller = st.caller
    let callee = &st.callee.impl
    let mutable obj_renames = ([ast::Expr])::with_length(callee.free_objs.length())
    for (i, obj) in callee.free_objs {
        let mutable new_name: ast::Expr = nil
        if obj.kind == "pkgname" {
            let n = istate.local_name(obj.pkg_path, obj.pkg_name, obj.name, obj.shadow)
            new_name = make_ident(n)
        } else if not obj.valid_pos {
            let found = caller.lookup(obj.name)
            if found.pos().is_valid() {
                return (nil, fmt::errorf("cannot inline, because the callee refers to built-in %q, which in the caller is shadowed by a %s (declared at line %d)", obj.name, object_kind(found), caller.fset.position_for(found.pos(), false).line))
            }
        } else {
            let mutable qualify = false
            if obj.pkg_path == callee.pkg_path {
                if caller.types.path() == callee.pkg_path {
                    let found = caller.lookup(obj.name)
                    if found != nil and not is_pkg_level(found) {
                        return (nil, fmt::errorf("cannot inline, because the callee refers to %s %q, which in the caller is shadowed by a %s (declared at line %d)", obj.kind, obj.name, object_kind(found), caller.fset.position_for(found.pos(), false).line))
                    }
                } else {
                    qualify = true
                }
            } else {
                qualify = true
            }
            if qualify {
                let pkg_name = istate.local_name(obj.pkg_path, obj.pkg_name, obj.pkg_name, obj.shadow)
                new_name = &ast::SelectorExpr { x: make_ident(pkg_name), sel: make_ident(obj.name) }
            }
        }
        obj_renames[i] = new_name
    }
    return (obj_renames, nil)
}

struct Argument {
    expr: ast::Expr,
    typ: types::Type,
    constant: constant::Value,
    spread: boolean,
    pure: boolean,
    effects: boolean,
    duplicable: boolean,
    freevars: {string: boolean},
    variadic: boolean,
    desugared_recv: boolean,
}

// State.type_arguments returns the type arguments of the call.
// It only collects the arguments that are explicitly provided; it does
// not attempt type inference.
function (st: &State).type_arguments(call: &ast::CallExpr) -> [&Argument] {
    let mutable exprs: [ast::Expr] = nil
    when ast::unparen(call.fun) is {
        &ast::IndexExpr as d => {
            exprs = [d.index]
        }
        &ast::IndexListExpr as d => {
            exprs = d.indices
        }
        _ => {
            return nil
        }
    }
    let mutable args: [&Argument] = nil
    for e in exprs {
        let arg = &Argument { expr: e, freevars: free_vars(st.caller.info, e) }
        args = args.appending(arg)
    }
    return args
}

// State.arguments returns the effective arguments of the call.
// If the receiver argument and parameter have
// different pointerness, make the "&" or "*" explicit.
// Also, if x.f() is shorthand for promoted method x.y.f(),
// make the .y explicit in T.f(x.y, ...).
// Beware that:
// - a method can only be called through a selection, but only
// the first of these two forms needs special treatment:
// expr.f(args)     -> ([&*]expr, args)	MethodVal
// T.f(recv, args)  -> (    expr, args)	MethodExpr
// - the presence of a value in receiver-position in the call
// is a property of the caller, not the callee. A method
// (calleeDecl.Recv != nil) may be called like an ordinary
// function.
// - the types.Signatures seen by the caller (from
// StaticCallee) and by the callee (from decl type)
// differ in this case.
// In a spread call f(g()), the sole ordinary argument g(),
// always last in args, has a tuple type.
// We compute type-based predicates like pure, duplicable,
// freevars, etc, now, before we start modifying syntax.
function (mutable st: &State).arguments(mutable caller: &Caller, callee_decl: &ast::FuncDecl, assign1: (&types::Var) -> boolean) -> ([&Argument], Error) {
    let mutable args: [&Argument] = nil
    let mutable call_args = caller.call.args
    if callee_decl.recv != nil {
        if st.callee.impl.type_params.length() > 0 {
            return (nil, fmt::errorf("cannot inline: generic methods not yet supported"))
        }
        let sel = assert_as<&ast::SelectorExpr>(ast::unparen(caller.call.fun))
        let mutable seln = caller.info.selections[sel]
        let mutable recv_arg: ast::Expr = nil
        when seln.kind() is {
            types::METHOD_VAL => {
                recv_arg = sel.x
            }
            types::METHOD_EXPR => {
                recv_arg = call_args[0]
                call_args = call_args[1..]
            }
        }
        if recv_arg != nil {
            let mutable arg = &Argument {
                expr: recv_arg,
                typ: caller.info.type_of(recv_arg),
                constant: caller.info.types[recv_arg].value,
                pure: pure(caller.info, assign1, recv_arg),
                effects: st.effects(caller.info, recv_arg),
                duplicable: duplicable(caller.info, recv_arg),
                freevars: free_vars(caller.info, recv_arg),
            }
            recv_arg = nil
            args = args.appending(arg)
            let indices = seln.index()
            for index in indices[..<indices.length() - 1] {
                let mutable fld = (assert_as<&types::Struct>(typeparams::core_type(typeparams::deref(arg.typ)))).field(index)
                if fld.pkg() != caller.types and not fld.exported() {
                    return (nil, fmt::errorf("in %s, implicit reference to unexported field .%s cannot be made explicit", debug_format_node(caller.fset, caller.call.fun), fld.name()))
                }
                if is_pointer(arg.typ) {
                    arg.pure = false
                }
                arg.expr = &ast::SelectorExpr { x: arg.expr, sel: make_ident(fld.name()) }
                arg.typ = fld.type()
                arg.duplicable = false
            }
            let arg_is_ptr = is_pointer(arg.typ)
            let param_is_ptr = is_pointer((assert_as<&types::Signature>(seln.obj().type().underlying())).recv().type())
            if not arg_is_ptr and param_is_ptr {
                arg.expr = &ast::UnaryExpr { op: token::AND, x: arg.expr }
                arg.typ = types::new_pointer(arg.typ)
                arg.desugared_recv = true
            } else if arg_is_ptr and not param_is_ptr {
                arg.expr = &ast::StarExpr { x: arg.expr }
                arg.typ = typeparams::deref(arg.typ)
                arg.duplicable = false
                arg.pure = false
                arg.desugared_recv = true
            }
        }
    }
    for expr in call_args {
        let tv = caller.info.types[expr]
        args = args.appending(&Argument {
            expr: expr,
            typ: tv.type,
            constant: tv.value,
            spread: is<&types::Tuple>(tv.type),
            pure: pure(caller.info, assign1, expr),
            effects: st.effects(caller.info, expr),
            duplicable: duplicable(caller.info, expr),
            freevars: free_vars(caller.info, expr),
        })
    }
    for arg in args {
        if arg.constant == nil {
            continue
        }
        let mutable info = &types::Info { types: ({ast::Expr: types::TypeAndValue})::new() }
        {
            let err = types::check_expr(caller.fset, caller.types, caller.call.pos(), arg.expr, info)
            if err != nil {
                return (nil, err)
            }
        }
        arg.typ = info.type_of(arg.expr)
    }
    return (args, nil)
}

struct Parameter {
    obj: &types::Var,
    field_type: ast::Expr,
    info: &ParamInfo,
    variadic: boolean,
}

// A replacer replaces an identifier at the given offset in the callee.
// The replacement tree must not belong to the caller; use cloneNode as needed.
// If unpackVariadic is set, the replacement is a composite resulting from
// variadic elimination, and may be unpacked into variadic calls.
alias Replacer = (integer, ast::Expr, boolean) -> unit

// substitute_type_params replaces type parameters in the callee with the corresponding type arguments
// from the call.
function substitute_type_params(logf: Logger, type_params: [&ParamInfo], type_args: [&Argument], params: [&Parameter], replace: Replacer) -> Error {
    assert(type_params.length() == type_args.length(), "mismatched number of type params/args")
    for (i, param_info) in type_params {
        let arg = type_args[i]
        for free in arg.freevars.keys() {
            if param_info.shadow[free] != 0 {
                return fmt::errorf("cannot inline: type argument #%d (type parameter %s) is shadowed", i, param_info.name)
            }
        }
        logf("replacing type param %s with %s", param_info.name, debug_format_node(token::new_file_set(), arg.expr))
        for ref in param_info.refs {
            replace(ref.offset, internalastutil::clone_node(arg.expr), false)
        }
        for p in params {
            {
                let (id, ok) = try_as<&ast::Ident>(p.field_type)
                if ok and id.name == param_info.name {
                    p.field_type = arg.expr
                } else {
                    for id in idents_named(p.field_type, param_info.name) {
                        replace_node(p.field_type, id, arg.expr)
                    }
                }
            }
        }
    }
    return nil
}

function idents_named(n: ast::Node, name: string) -> [&ast::Ident] {
    let mutable ids: [&ast::Ident] = nil
    ast::inspect(n, function(n: ast::Node) -> boolean {
        {
            let (id, ok) = try_as<&ast::Ident>(n)
            if ok and id.name == name {
                ids = ids.appending(id)
            }
        }
        return true
    })
    return ids
}

// substitute implements parameter elimination by substitution.
// It considers each parameter and its corresponding argument in turn
// and evaluate these conditions:
// - the parameter is neither address-taken nor assigned;
// - the argument is pure;
// - if the parameter refcount is zero, the argument must
// not contain the last use of a local var;
// - if the parameter refcount is > 1, the argument must be duplicable;
// - the argument (or types.Default(argument) if it's untyped) has
// the same type as the parameter.
// If all conditions are met then the parameter can be substituted and
// each reference to it replaced by the argument. In that case, the
// replaceCalleeID function is called for each reference to the
// parameter, and is provided with its relative offset and replacement
// expression (argument), and the corresponding elements of params and
// args are replaced by nil.
function substitute(logf: Logger, mutable caller: &Caller, mutable params: [&Parameter], mutable args: [&Argument], effects: [integer], falcon: FalconResult, replace: Replacer) {
    assert(args.length() <= params.length(), "too many arguments")
    let mutable sg = SubstGraph::new()
    label 'next:
    for (i, param) in params {
        let arg = args[i]
        if arg.spread {
            logf("keeping param %q and following ones: argument %s is spread", param.info.name, debug_format_node(caller.fset, arg.expr))
            return
        }
        assert(not param.variadic, "unsimplified variadic parameter")
        if param.info.escapes {
            logf("keeping param %q: escapes from callee", param.info.name)
            continue
        }
        if param.info.assigned {
            logf("keeping param %q: assigned by callee", param.info.name)
            continue
        }
        if param.info.refs.length() > 1 and not arg.duplicable {
            logf("keeping param %q: argument is not duplicable", param.info.name)
            continue
        }
        if param.info.refs.length() == 0 {
            if arg.effects {
                logf("keeping param %q: though unreferenced, it has effects", param.info.name)
                continue
            }
            if caller.enclosing_func != nil {
                for free in arg.freevars.keys() {
                    {
                        let (mutable v, ok) = try_as<&types::Var>(caller.lookup(free))
                        if ok and within(v.pos(), caller.enclosing_func.body) and not is_used_outside_call(caller, v) {
                            let used_elsewhere = function() -> boolean {
                                for (i, param) in params {
                                    if i < args.length() and param.info.refs.length() > 0 {
                                        for name in args[i].freevars.keys() {
                                            if caller.lookup(name) == v {
                                                return true
                                            }
                                        }
                                    }
                                }
                                return false
                            }
                            if not used_elsewhere() {
                                logf("keeping param %q: arg contains perhaps the last reference to caller local %v @ %v", param.info.name, v, caller.fset.position_for(v.pos(), false))
                                continue 'next
                            }
                        }
                    }
                }
            }
        }
        sg[arg] = nil
        for free in arg.freevars.keys() {
            {
                let s = param.info.shadow[free]
                when {
                    s < 0 => {
                        sg.remove(arg)
                    }
                    s > 0 => {
                        if s > args.length() {
                            sg.remove(arg)
                        }
                        {
                            let (edges, ok) = sg[arg]
                            if ok {
                                sg[arg] = edges.appending(args[s - 1])
                            }
                        }
                    }
                }
            }
        }
    }
    sg.prune()
    while check_falcon_constraints(logf, params, args, falcon, sg) {
        sg.prune()
    }
    while resolve_effects(logf, args, effects, sg) {
        sg.prune()
    }
    for (i, param) in params {
        {
            let arg = args[i]
            if sg.has(arg) {
                logf("replacing parameter %q by argument %q", param.info.name, debug_format_node(caller.fset, arg.expr))
                for ref in param.info.refs {
                    let mutable arg_expr = arg.expr
                    if ref.is_selection_operand and arg.desugared_recv {
                        when arg_expr is {
                            &ast::UnaryExpr as e => {
                                arg_expr = e.x
                            }
                            &ast::StarExpr as e => {
                                arg_expr = e.x
                            }
                        }
                    }
                    let need_type = ref.affects_inference or (ref.assignable and ref.iface_assignment and not param.info.is_interface) or (not ref.assignable and not trivial_conversion(arg.constant, arg.typ, param.obj.type()))
                    if need_type and not types::identical(types::default(arg.typ), param.obj.type()) {
                        {
                            let (call, ok) = try_as<&ast::CallExpr>(arg_expr)
                            if ok and call.args.length() == 1 {
                                {
                                    let (typ, ok) = is_conversion(caller.info, call)
                                    if ok and is_non_type_param_interface(typ) {
                                        arg_expr = call.args[0]
                                    }
                                }
                            }
                        }
                        arg_expr = convert(param.field_type, arg_expr)
                        logf("param %q (offset %d): adding explicit %s -> %s conversion around argument", param.info.name, ref.offset, arg.typ, param.obj.type())
                    }
                    replace(ref.offset, assert_as<ast::Expr>(internalastutil::clone_node(arg_expr)), arg.variadic)
                }
                params[i] = nil
                args[i] = nil
            }
        }
    }
}

// is_conversion reports whether the given call is a type conversion, returning
// (operand, true) if so.
// If the call is not a conversion, it returns (nil, false).
function is_conversion(info: &types::Info, call: &ast::CallExpr) -> (types::Type, boolean) {
    {
        let (tv, ok) = info.types[call.fun]
        if ok and tv.is_type() {
            return (tv.type, true)
        }
    }
    return (nil, false)
}

// is_non_type_param_interface reports whether t is a non-type parameter interface
// type.
function is_non_type_param_interface(t: types::Type) -> boolean {
    return not typeparams::is_type_param(t) and types::is_interface(t)
}

// is_used_outside_call reports whether v is used outside of caller.Call, within
// the body of caller.enclosingFunc.
function is_used_outside_call(caller: &Caller, v: &types::Var) -> boolean {
    let mutable used = false
    ast::inspect(caller.enclosing_func.body, function(n: ast::Node) -> boolean {
        if n == caller.call {
            return false
        }
        when n is {
            &ast::Ident as n => {
                {
                    let use = caller.info.uses[n]
                    if use == v {
                        used = true
                    }
                }
            }
            &ast::FuncType as n => {
                for fld in n.params.list {
                    for n in fld.names {
                        {
                            let def = caller.info.defs[n]
                            if def == v {
                                used = true
                            }
                        }
                    }
                }
            }
        }
        return not used
    })
    return used
}

// check_falcon_constraints checks whether constant arguments
// are safe to substitute (e.g. s[i] -> ""[0] is not safe.)
// Any failed constraint causes us to reject all constant arguments as
// substitution candidates (by clearing args[i].substitution=false).
// TODO(adonovan): we could obtain a finer result rejecting only the
// freevars of each failed constraint, and processing constraints in
// order of increasing arity, but failures are quite rare.
function check_falcon_constraints(logf: Logger, params: [&Parameter], args: [&Argument], falcon: FalconResult, sg: SubstGraph) -> boolean {
    let mutable pkg = types::new_package("falcon", "falcon")
    for typ in falcon.types {
        logf("falcon env: type %s %s", typ.name, types::typ[typ.kind])
        pkg.scope().insert(types::new_type_name(token::NO_POS, pkg, typ.name, types::typ[typ.kind]))
    }
    let mutable nconst = 0
    for (i, param) in params {
        let name = param.info.name
        if name == "" {
            continue
        }
        let arg = args[i]
        if arg.constant != nil and sg.has(arg) and param.info.falcon_type != "" {
            let t = pkg.scope().lookup(param.info.falcon_type).type()
            pkg.scope().insert(types::new_const(token::NO_POS, pkg, name, t, arg.constant))
            logf("falcon env: const %s %s = %v", name, param.info.falcon_type, arg.constant)
            nconst += 1
        } else {
            let v = types::new_var(token::NO_POS, pkg, name, arg.typ)
            typesinternal::set_var_kind(v, typesinternal::PACKAGE_VAR)
            pkg.scope().insert(v)
            logf("falcon env: var %s %s", name, arg.typ)
        }
    }
    if nconst == 0 {
        return false
    }
    let fset = token::new_file_set()
    let mutable removed = false
    for falcon in falcon.constraints {
        let (expr, err) = parser::parse_expr_from(fset, "falcon", falcon, 0)
        if err != nil {
            panic(fmt::sprintf("failed to parse falcon constraint %s: %v", falcon, err))
        }
        {
            let err = types::check_expr(fset, pkg, token::NO_POS, expr, nil)
            if err != nil {
                logf("falcon: constraint %s violated: %v", falcon, err)
                for (j, arg) in args {
                    if arg.constant != nil and sg.has(arg) {
                        logf("keeping param %q due falcon violation", params[j].info.name)
                        removed = sg.remove(arg) or removed
                    }
                }
                break
            }
        }
        logf("falcon: constraint %s satisfied", falcon)
    }
    return removed
}

// resolve_effects marks arguments as non-substitutable to resolve
// hazards resulting from the callee evaluation order described by the
// effects list.
// To do this, each argument is categorized as a read (R), write (W),
// or pure. A hazard occurs when the order of evaluation of a W
// changes with respect to any R or W. Pure arguments can be
// effectively ignored, as they can be safely evaluated in any order.
// The callee effects list contains the index of each parameter in the
// order it is first evaluated during execution of the callee. In
// addition, the two special values R∞ and W∞ indicate the relative
// position of the callee's first non-parameter read and its first
// effects (or other unknown behavior).
// For example, the list [0 2 1 R∞ 3 W∞] for func(a, b, c, d)
// indicates that the callee referenced parameters a, c, and b,
// followed by an arbitrary read, then parameter d, and finally
// unknown behavior.
// When an argument is marked as not substitutable, we say that it is
// 'bound', in the sense that its evaluation occurs in a binding decl
// or literalized call. Such bindings always occur in the original
// callee parameter order.
// In this context, "resolving hazards" means binding arguments so
// that they are evaluated in a valid, hazard-free order. A trivial
// solution to this problem would be to bind all arguments, but of
// course that's not useful. The goal is to bind as few arguments as
// possible.
// The algorithm proceeds by inspecting arguments in reverse parameter
// order (right to left), preserving the invariant that every
// higher-ordered argument is either already substituted or does not
// need to be substituted. At each iteration, if there is an
// evaluation hazard in the callee effects relative to the current
// argument, the argument must be bound. Subsequently, if the argument
// is bound for any reason, each lower-ordered argument must also be
// bound if either the argument or lower-order argument is a
// W---otherwise the binding itself would introduce a hazard.
// Thus, after each iteration, there are no hazards relative to the
// current argument. Subsequent iterations cannot introduce hazards
// with that argument because they can result only in additional
// binding of lower-ordered arguments.
function resolve_effects(logf: Logger, args: [&Argument], effects: [integer], sg: SubstGraph) -> boolean {
    let effect_str = function(effects: boolean, idx: integer) -> string {
        let mutable i = fmt::sprint(idx)
        if idx == args.length() {
            i = "∞"
        }
        return ("RW"[btoi(effects)] as string) + i
    }
    let mutable removed = false
    for (i, argi) in slices::backward(args) {
        if sg.has(argi) and not argi.pure {
            let idx = slices::index(effects, i)
            if idx >= 0 {
                for j in effects[..<idx] {
                    let mutable ji: integer = 0
                    let mutable jw: boolean = false
                    if j == WINF or j == RINF {
                        jw = j == WINF
                        ji = args.length()
                    } else {
                        jw = args[j].effects
                        ji = j
                    }
                    if ji > i and (jw or argi.effects) {
                        logf("binding argument %s: preceded by %s", effect_str(argi.effects, i), effect_str(jw, ji))
                        removed = sg.remove(argi) or removed
                        break
                    }
                }
            }
        }
        if not sg.has(argi) {
            for j in 0..<i {
                let argj = args[j]
                if argj.pure {
                    continue
                }
                if (argi.effects or argj.effects) and sg.has(argj) {
                    logf("binding argument %s: %s is bound", effect_str(argj.effects, j), effect_str(argi.effects, i))
                    removed = sg.remove(argj) or removed
                }
            }
        }
    }
    return removed
}

// A substGraph is a directed graph representing arguments that may be
// substituted, provided all of their related arguments (or "dependencies") are
// also substituted. The candidates arguments for substitution are the keys in
// this graph, and the edges represent shadowing of free variables of the key
// by parameters corresponding to the dependency arguments.
// Any argument not present as a map key is known not to be substitutable. Some
// arguments may have edges leading to other arguments that are not present in
// the graph. In this case, those arguments also cannot be substituted, because
// they have free variables that are shadowed by parameters that cannot be
// substituted. Calling `SubstGraph.prune` removes these arguments from the
// graph.
// The 'prune' operation is not built into the 'remove' step both because
// analyses (falcon, effects) need local information about each argument
// independent of dependencies, and for the efficiency of pruning once en masse
// after each analysis.
type SubstGraph = {&Argument: [&Argument]}

// SubstGraph.has reports whether arg is a candidate for substitution.
function (g: SubstGraph).has(arg: &Argument) -> boolean {
    let (_, ok) = g[arg]
    return ok
}

// SubstGraph.remove marks arg as not substitutable, reporting whether the arg was
// previously substitutable.
// remove does not have side effects on other arguments that may be
// unsubstitutable as a result of their dependency being removed.
// Call `SubstGraph.prune` to propagate these side effects, removing dependent
// arguments.
function (g: SubstGraph).remove(arg: &Argument) -> boolean {
    let pre = g.length()
    g.remove(arg)
    return g.length() < pre
}

// SubstGraph.prune updates the graph to remove any keys that reach other arguments not
// present in the graph.
function (g: SubstGraph).prune() {
    let mutable visit: (&Argument, {&Argument: UnitType}) -> boolean = nil
    visit = function(arg: &Argument, mutable seen: {&Argument: UnitType}) -> boolean {
        let (deps, ok) = g[arg]
        if not ok {
            return false
        }
        {
            let (_, ok) = seen[arg]
            if not ok {
                seen[arg] = UnitType {}
                for dep in deps {
                    if not visit(dep, seen) {
                        g.remove(arg)
                        return false
                    }
                }
            }
        }
        return true
    }
    for arg in g.keys() {
        visit(arg, ({&Argument: UnitType})::new())
    }
}

// update_callee_params updates the calleeDecl syntax to remove
// substituted parameters and move the receiver (if any) to the head
// of the ordinary parameters.
function update_callee_params(mutable callee_decl: &ast::FuncDecl, params: [&Parameter]) {
    let mutable param_idx = 0
    let mutable new_params: [&ast::Field] = nil
    let filter_params = function(field: &ast::Field) {
        let mutable names: [&ast::Ident] = nil
        if field.names == nil {
            if params[param_idx] != nil {
                names = names.appending(make_ident("_"))
            }
            param_idx += 1
        } else {
            for id in field.names {
                {
                    let pinfo = params[param_idx]
                    if pinfo != nil {
                        if pinfo.info.refs.length() == 0 {
                            id = make_ident("_")
                        }
                        names = names.appending(id)
                    }
                }
                param_idx += 1
            }
        }
        if names != nil {
            new_params = new_params.appending(&ast::Field { names: names, type: field.type })
        }
    }
    if callee_decl.recv != nil {
        filter_params(callee_decl.recv.list[0])
        callee_decl.recv = nil
    }
    for field in callee_decl.type.params.list {
        filter_params(field)
    }
    callee_decl.type.params.list = new_params
}

// BindingDeclInfo records information about the binding decl produced by
// createBindingDecl.
struct BindingDeclInfo {
    names: {string: boolean},
    stmt: ast::Stmt,
}

// create_binding_decl constructs a "binding decl" that implements
// parameter assignment and declares any named result variables
// referenced by the callee. It returns nil if there were no
// unsubstituted parameters.
// It may not always be possible to create the decl (e.g. due to
// shadowing), in which case it also returns nil; but if it succeeds,
// the declaration may be used by reduction strategies to relax the
// requirement that all parameters have been substituted.
// For example, a call:
// f(a0, a1, a2)
// where:
// func f(p0, p1 T0, p2 T1) { body }
// reduces to:
// {
// var (
// p0, p1 T0 = a0, a1
// p2     T1 = a2
// )
// body
// }
// so long as p0, p1 ∉ freevars(T1) or freevars(a2), and so on,
// because each spec is statically resolved in sequence and
// dynamically assigned in sequence. By contrast, all
// parameters are resolved simultaneously and assigned
// simultaneously.
// The pX names should already be blank ("_") if the parameter
// is unreferenced; this avoids "unreferenced local var" checks.
// Strategies may impose additional checks on return
// conversions, labels, defer, etc.
function create_binding_decl(logf: Logger, caller: &Caller, args: [&Argument], callee_decl: &ast::FuncDecl, results: [&ParamInfo]) -> &BindingDeclInfo {
    {
        let last_arg = last(args)
        if last_arg != nil and last_arg.spread {
            logf("binding decls not yet supported for spread calls")
            return nil
        }
    }
    let mutable specs: [ast::Spec] = nil
    let mutable names = ({string: boolean})::new()
    let shadow = function(spec: &ast::ValueSpec) -> boolean {
        // Compute union of free names of type and values
        // and detect shadowing. Values is the arguments
        // (caller syntax), so we can use type info.
        // But Type is the untyped callee syntax,
        // so we have to use a syntax-only algorithm.
        const INCLUDE_COMPLIT_IDENTS = true
        let mutable free = free::names(spec.type, INCLUDE_COMPLIT_IDENTS)
        for value in spec.values {
            for name in free_vars(caller.info, value).keys() {
                free[name] = true
            }
        }
        for name in free.keys() {
            if names[name] {
                logf("binding decl would shadow free name %q", name)
                return true
            }
        }
        for id in spec.names {
            if id.name != "_" {
                names[id.name] = true
            }
        }
        return false
    }
    let mutable values: [ast::Expr] = nil
    for arg in args {
        if arg != nil {
            values = values.appending(arg.expr)
        }
    }
    for field in callee_decl.type.params.list {
        let spec = &ast::ValueSpec { names: clean_nodes(field.names), type: clean_node(field.type), values: values[..<field.names.length()] }
        values = values[field.names.length()..]
        if shadow(spec) {
            return nil
        }
        specs = specs.appending(spec)
    }
    assert(values.length() == 0, "args/params mismatch")
    if callee_decl.type.results != nil {
        let mutable result_idx = 0
        for field in callee_decl.type.results.list {
            if field.names == nil {
                result_idx += 1
                continue
            }
            let mutable names: [&ast::Ident] = nil
            for id in field.names {
                if results[result_idx].refs.length() > 0 {
                    names = names.appending(id)
                }
                result_idx += 1
            }
            if names.length() > 0 {
                let spec = &ast::ValueSpec { names: clean_nodes(names), type: clean_node(field.type) }
                if shadow(spec) {
                    return nil
                }
                specs = specs.appending(spec)
            }
        }
    }
    if specs.length() == 0 {
        logf("binding decl not needed: all parameters substituted")
        return nil
    }
    let stmt = &ast::DeclStmt { decl: &ast::GenDecl { tok: token::VAR, specs: specs } }
    logf("binding decl: %s", debug_format_node(caller.fset, stmt))
    return &BindingDeclInfo { names: names, stmt: stmt }
}

// Caller.lookup does a symbol lookup in the lexical environment of the caller.
function (mutable caller: &Caller).lookup(name: string) -> types::Object {
    let pos = caller.call.pos()
    for n in caller.path {
        {
            let mutable scope = scope_for(caller.info, n)
            if scope != nil {
                {
                    let (_, obj) = scope.lookup_parent(name, pos)
                    if obj != nil {
                        return obj
                    }
                }
            }
        }
    }
    return nil
}

function scope_for(info: &types::Info, mutable n: ast::Node) -> &types::Scope {
    when n is {
        &ast::FuncDecl as fn => {
            n = fn.type
        }
        &ast::FuncLit as fn => {
            n = fn.type
        }
    }
    return info.scopes[n]
}

// free_vars returns the names of all free identifiers of e:
// those lexically referenced by it but not defined within it.
// (Fields and methods are not included.)
function free_vars(info: &types::Info, e: ast::Expr) -> {string: boolean} {
    let mutable free = ({string: boolean})::new()
    ast::inspect(e, function(n: ast::Node) -> boolean {
        {
            let (id, ok) = try_as<&ast::Ident>(n)
            if ok {
                {
                    let (obj, ok) = info.uses[id]
                    if ok and not within(obj.pos(), e) and not is_field(obj) {
                        free[obj.name()] = true
                    }
                }
            }
        }
        return true
    })
    return free
}

// State.effects reports whether an expression might change the state of the
// program (through function calls and channel receives) and affect
// the evaluation of subsequent expressions.
function (st: &State).effects(info: &types::Info, expr: ast::Expr) -> boolean {
    let mutable effects = false
    ast::inspect(expr, function(n: ast::Node) -> boolean {
        when n is {
            &ast::FuncLit => {
                return false
            }
            &ast::CallExpr as n => {
                if info.types[n.fun].is_type() {
                } else if not typesinternal::calls_pure_builtin(info, n) {
                    effects = true
                }
            }
            &ast::UnaryExpr as n => {
                if n.op == token::ARROW {
                    effects = true
                }
            }
        }
        return true
    })
    if st.opts.ignore_effects and effects {
        effects = false
        st.opts.logf("ignoring potential effects of argument %s", debug_format_node(st.caller.fset, expr))
    }
    return effects
}

// pure reports whether an expression has the same result no matter
// when it is executed relative to other expressions, so it can be
// commuted with any other expression or statement without changing
// its meaning.
// An expression is considered impure if it reads the contents of any
// variable, with the exception of "single assignment" local variables
// (as classified by the provided callback), which are never updated
// after their initialization.
// Pure does not imply duplicable: for example, new(T) and T{} are
// pure expressions but both return a different value each time they
// are evaluated, so they are not safe to duplicate.
// Purity does not imply freedom from run-time panics. We assume that
// target programs do not encounter run-time panics nor depend on them
// for correct operation.
// TODO(adonovan): add unit tests of this function.
function pure(info: &types::Info, assign1: (&types::Var) -> boolean, e: ast::Expr) -> boolean {
    let mutable pure: (ast::Expr) -> boolean = nil
    pure = function(e: ast::Expr) -> boolean {
        when e is {
            &ast::ParenExpr as e => {
                return pure(e.x)
            }
            &ast::Ident as e => {
                {
                    let (v, ok) = try_as<&types::Var>(info.uses[e])
                    if ok {
                        return not is_pkg_level(v) and assign1(v)
                    }
                }
                return true
            }
            &ast::FuncLit => {
                return true
            }
            &ast::BasicLit => {
                return true
            }
            &ast::UnaryExpr as e => {
                return e.op != token::ARROW and pure(e.x)
            }
            &ast::BinaryExpr as e => {
                return pure(e.x) and pure(e.y)
            }
            &ast::CallExpr as e => {
                if info.types[e.fun].is_type() {
                    return pure(e.args[0])
                }
                if typesinternal::calls_pure_builtin(info, e) {
                    for arg in e.args {
                        if not pure(arg) {
                            return false
                        }
                    }
                    return true
                }
                return false
            }
            &ast::CompositeLit as e => {
                for elt in e.elts {
                    {
                        let (kv, ok) = try_as<&ast::KeyValueExpr>(elt)
                        if ok {
                            if not pure(kv.value) {
                                return false
                            }
                            {
                                let (id, ok) = try_as<&ast::Ident>(kv.key)
                                if ok {
                                    {
                                        let (mutable v, ok) = try_as<&types::Var>(info.uses[id])
                                        if ok and v.is_field() {
                                            continue
                                        }
                                    }
                                }
                            }
                            if not pure(kv.key) {
                                return false
                            }
                        } else if not pure(elt) {
                            return false
                        }
                    }
                }
                return true
            }
            &ast::SelectorExpr as e => {
                {
                    let (mutable seln, ok) = info.selections[e]
                    if ok {
                        when seln.kind() is {
                            types::METHOD_EXPR => {
                                return true
                            }
                            types::METHOD_VAL | types::FIELD_VAL => {
                                return not indirect_selection(seln) and pure(e.x)
                            }
                            _ => {
                                panic(seln)
                            }
                        }
                    } else {
                        return pure(e.sel)
                    }
                }
            }
            &ast::StarExpr => {
                return false
            }
            _ => {
                return false
            }
        }
    }
    return pure(e)
}

// duplicable reports whether it is appropriate for the expression to
// be freely duplicated.
// Given the declaration
// func f(x T) T { return x + g() + x }
// an argument y is considered duplicable if we would wish to see a
// call f(y) simplified to y+g()+y. This is true for identifiers,
// integer literals, unary negation, and selectors x.f where x is not
// a pointer. But we would not wish to duplicate expressions that:
// - have side effects (e.g. nearly all calls),
// - are not referentially transparent (e.g. &T{}, ptr.field, *ptr), or
// - are long (e.g. "huge string literal").
function duplicable(mutable info: &types::Info, e: ast::Expr) -> boolean {
    when e is {
        &ast::ParenExpr as e => {
            return duplicable(info, e.x)
        }
        &ast::Ident => {
            return true
        }
        &ast::BasicLit as e => {
            let v = info.types[e].value
            when e.kind is {
                token::INT => {
                    return true
                }
                token::STRING => {
                    return consteq(v, k_zero_string)
                }
                token::FLOAT => {
                    return consteq(v, k_zero_float) or consteq(v, k_one_float)
                }
            }
        }
        &ast::UnaryExpr as e => {
            return (e.op == token::ADD or e.op == token::SUB) and duplicable(info, e.x)
        }
        &ast::CompositeLit as e => {
            if e.elts.length() == 0 {
                when info.type_of(e).underlying() is {
                    &types::Struct | &types::Array => {
                        return true
                    }
                }
            }
            return false
        }
        &ast::CallExpr as e => {
            if not info.types[e.fun].is_type() {
                return false
            }
            let fun = info.type_of(e.fun)
            let arg = info.type_of(e.args[0])
            when fun.underlying() is {
                &types::Slice as fun => {
                    let (mutable elem, ok) = try_as<&types::Basic>(fun.elem().underlying())
                    if ok and (elem.kind() == types::RUNE or elem.kind() == types::BYTE) {
                        let (mutable from, ok) = try_as<&types::Basic>(arg.underlying())
                        let is_string = ok and from.info() & types::IS_STRING != 0
                        return not is_string
                    }
                }
                &types::TypeParam => {
                    return false
                }
            }
            return true
        }
        &ast::SelectorExpr as e => {
            {
                let (seln, ok) = info.selections[e]
                if ok {
                    return not indirect_selection(seln)
                }
            }
            return true
        }
    }
    return false
}

function consteq(x: constant::Value, y: constant::Value) -> boolean {
    return constant::compare(x, token::EQL, y)
}

let k_zero_int = constant::make_int64(0)

let k_zero_string = constant::make_string("")

let k_zero_float = constant::make_float64(0.0)

let k_one_float = constant::make_float64(1.0)

function assert(cond: boolean, msg: string) {
    if not cond {
        panic(msg)
    }
}

// blanks returns a slice of n > 0 blank identifiers.
function blanks<E: ast::Expr>(n: integer) -> [E] {
    if n == 0 {
        panic("blanks(0)")
    }
    let mutable res = ([E])::with_length(n)
    for i in 0..<res.length() {
        res[i] = assert_as<E>(make_ident("_") as ast::Expr)
    }
    return res
}

function make_ident(name: string) -> &ast::Ident {
    return &ast::Ident { name: name }
}

// imported_pkg_name returns the PkgName object declared by an ImportSpec.
// TODO(adonovan): make this a method of types.Info (#62037).
function imported_pkg_name(info: &types::Info, imp: &ast::ImportSpec) -> (&types::PkgName, boolean) {
    let mutable obj: types::Object = nil
    if imp.name != nil {
        obj = info.defs[imp.name]
    } else {
        obj = info.implicits[imp]
    }
    let (pkgname, ok) = try_as<&types::PkgName>(obj)
    return (pkgname, ok)
}

function is_pkg_level(obj: types::Object) -> boolean {
    return obj.pkg().scope().lookup(obj.name()) == obj
}

// call_context returns the two nodes immediately enclosing the call
// (specified as a PathEnclosingInterval), ignoring parens.
function call_context(call_path: [ast::Node]) -> (ast::Node, ast::Node) {
    let mutable parent: ast::Node = nil
    _ = assert_as<&ast::CallExpr>(call_path[0])
    for n in call_path[1..] {
        if not is<&ast::ParenExpr>(n) {
            if parent == nil {
                parent = n
            } else {
                return (parent, n)
            }
        }
    }
    return (parent, nil)
}

// has_label_conflict reports whether the set of labels of the function
// enclosing the call (specified as a PathEnclosingInterval)
// intersects with the set of callee labels.
function has_label_conflict(call_path: [ast::Node], callee_labels: [string]) -> boolean {
    let labels = caller_labels(call_path)
    for label in callee_labels {
        if labels[label] {
            return true
        }
    }
    return false
}

// caller_labels returns the set of control labels in the function (if
// any) enclosing the call (specified as a PathEnclosingInterval).
function caller_labels(call_path: [ast::Node]) -> {string: boolean} {
    let mutable caller_body: &ast::BlockStmt = nil
    when caller_func(call_path) is {
        &ast::FuncDecl as f => {
            caller_body = f.body
        }
        &ast::FuncLit as f => {
            caller_body = f.body
        }
    }
    let mutable labels: {string: boolean} = nil
    if caller_body != nil {
        ast::inspect(caller_body, function(n: ast::Node) -> boolean {
            when n is {
                &ast::FuncLit => {
                    return false
                }
                &ast::LabeledStmt as n => {
                    if labels == nil {
                        labels = ({string: boolean})::new()
                    }
                    labels[n.label.name] = true
                }
            }
            return true
        })
    }
    return labels
}

// caller_func returns the innermost Func{Decl,Lit} node enclosing the
// call (specified as a PathEnclosingInterval).
function caller_func(call_path: [ast::Node]) -> ast::Node {
    _ = assert_as<&ast::CallExpr>(call_path[0])
    for n in call_path[1..] {
        if is<&ast::FuncDecl>(n) or is<&ast::FuncLit>(n) {
            return n
        }
    }
    return nil
}

// call_stmt reports whether the function call (specified
// as a PathEnclosingInterval) appears within an ExprStmt,
// and returns it if so.
// If unrestricted, callStmt returns nil if the ExprStmt f() appears
// in a restricted context (such as "if f(); cond {") where it cannot
// be replaced by an arbitrary statement. (See "statement theory".)
function call_stmt(call_path: [ast::Node], unrestricted: boolean) -> &ast::ExprStmt {
    let (parent, _) = call_context(call_path)
    let (stmt, ok) = try_as<&ast::ExprStmt>(parent)
    if ok and unrestricted {
        when call_path[slices::index(call_path, stmt as ast::Node) + 1] is {
            &ast::LabeledStmt | &ast::BlockStmt | &ast::CaseClause | &ast::CommClause => {
            }
            _ => {
                return nil
            }
        }
    }
    return stmt
}

// replace_node performs a destructive update of the tree rooted at
// root, replacing each occurrence of "from" with "to". If to is nil and
// the element is within a slice, the slice element is removed.
// The root itself cannot be replaced; an attempt will panic.
// This function must not be called on the caller's syntax tree.
// TODO(adonovan): polish this up and move it to astutil package.
// TODO(adonovan): needs a unit test.
function replace_node(root: ast::Node, from: ast::Node, to: ast::Node) {
    if from == nil {
        panic("from == nil")
    }
    if reflect::value_of(from).is_nil() {
        panic(fmt::sprintf("from == (%T)(nil)", from))
    }
    if from == root {
        panic("from == root")
    }
    let mutable found = false
    let mutable parent = reflect::Value {}
    let mutable visit: (reflect::Value) -> unit = nil
    visit = function(mutable v: reflect::Value) {
        when v.kind() is {
            reflect::POINTER => {
                if v.interface() == from {
                    found = true
                    if not v.can_addr() {
                        v = parent
                    }
                    let mutable to_v = reflect::Value {}
                    if to != nil {
                        to_v = reflect::value_of(to)
                    } else {
                        to_v = reflect::zero(v.type())
                    }
                    v.set(to_v)
                } else if not v.is_nil() {
                    when v.interface() is {
                        &ast::Object | &ast::Scope => {
                        }
                        _ => {
                            visit(v.elem())
                        }
                    }
                }
            }
            reflect::STRUCT => {
                for i in 0..<v.type().num_field() {
                    visit(v.field(i))
                }
            }
            reflect::SLICE => {
                let mutable compact = false
                for i in 0..<v.len() {
                    visit(v.index(i))
                    if v.index(i).is_nil() {
                        compact = true
                    }
                }
                if compact {
                    let mutable j = 0
                    for i in 0..<v.len() {
                        if not v.index(i).is_nil() {
                            v.index(j).set(v.index(i))
                            j += 1
                        }
                    }
                    v.set_len(j)
                }
            }
            reflect::INTERFACE => {
                parent = v
                visit(v.elem())
            }
            reflect::ARRAY | reflect::CHAN | reflect::FUNC | reflect::MAP | reflect::UNSAFE_POINTER => {
                panic(v)
            }
            _ => {
            }
        }
        parent = reflect::Value {}
    }
    visit(reflect::value_of(root))
    if not found {
        panic(fmt::sprintf("%T not found", from))
    }
}

// clean_node returns a clone of node with positions cleared.
// It should be used for any callee nodes that are formatted using the caller
// file set.
function clean_node<T: ast::Node>(node: T) -> T {
    let clone = internalastutil::clone_node(node)
    clear_positions(clone)
    return clone
}

function clean_nodes<T: ast::Node>(nodes: [T]) -> [T] {
    let mutable clean: [T] = nil
    for node in nodes {
        clean = clean.appending(clean_node(node))
    }
    return clean
}

// clear_positions destroys token.Pos information within the tree rooted at root,
// as positions in callee trees may cause caller comments to be emitted prematurely.
// In general it isn't safe to clear a valid Pos because some of them
// (e.g. CallExpr.Ellipsis, TypeSpec.Assign) are significant to
// go/printer, so this function sets each non-zero Pos to 1, which
// suffices to avoid advancing the printer's comment cursor.
// This function mutates its argument; do not invoke on caller syntax.
// TODO(adonovan): remove this horrendous workaround when #20744 is finally fixed.
function clear_positions(root: ast::Node) {
    let pos_type = reflect::type_for<token::Pos>()
    ast::inspect(root, function(n: ast::Node) -> boolean {
        if n != nil {
            let v = reflect::value_of(n).elem()
            let fields = v.type().num_field()
            for i in 0..<fields {
                let f = v.field(i)
                if f.type() == pos_type {
                    if f.interface() != token::NO_POS {
                        f.set(reflect::value_of(1 as token::Pos))
                    }
                }
            }
        }
        return true
    })
}

// find_ident finds the Ident beneath root that has the given pos.
// It returns the path to the ident (excluding the ident), and the ident
// itself, where the path is the sequence of ast.Nodes encountered in a
// depth-first search to find ident.
function find_ident(root: ast::Node, pos: token::Pos) -> ([ast::Node], &ast::Ident) {
    let mutable path: [ast::Node] = nil
    let mutable found: &ast::Ident = nil
    ast::inspect(root, function(n: ast::Node) -> boolean {
        if found != nil {
            return false
        }
        if n == nil {
            path = path[..<path.length() - 1]
            return false
        }
        {
            let (mutable id, ok) = try_as<&ast::Ident>(n)
            if ok {
                if id.pos() == pos {
                    found = id
                    return true
                }
            }
        }
        path = path.appending(n)
        return true
    })
    if found == nil {
        panic(fmt::sprintf("findIdent %d not found in %s", pos, debug_format_node(token::new_file_set(), root)))
    }
    return (path, found)
}

function prepend<T>(elem: T, slice: [T]...) -> [T] {
    return [elem].extend(slice)
}

// debug_format_node formats a node or returns a formatting error.
// Its sloppy treatment of errors is appropriate only for logging.
function debug_format_node(fset: &token::FileSet, n: ast::Node) -> string {
    let mutable out = strings::Builder {}
    {
        let err = format::node(&out, fset, n)
        if err != nil {
            out.write_string(err.error())
        }
    }
    return out.string()
}

function shallow_copy<T>(ptr: &T) -> &T {
    let mutable copy = *ptr
    return &copy
}

// ∀
function forall<T>(list: [T], f: (integer, T) -> boolean) -> boolean {
    for (i, x) in list {
        if not f(i, x) {
            return false
        }
    }
    return true
}

// ∃
function exists<T>(list: [T], f: (integer, T) -> boolean) -> boolean {
    for (i, x) in list {
        if f(i, x) {
            return true
        }
    }
    return false
}

// last returns the last element of a slice, or zero if empty.
function last<T>(slice: [T]) -> T {
    let n = slice.length()
    if n > 0 {
        return slice[n - 1]
    }
    return *(&T::zero())
}

// declares returns the set of lexical names declared by a
// sequence of statements from the same block, excluding sub-blocks.
// (Lexical names do not include control labels.)
function declares(stmts: [ast::Stmt]) -> {string: boolean} {
    let mutable names = ({string: boolean})::new()
    for stmt in stmts {
        when stmt is {
            &ast::DeclStmt as stmt => {
                for spec in (assert_as<&ast::GenDecl>(stmt.decl)).specs {
                    when spec is {
                        &ast::ValueSpec as spec => {
                            for id in spec.names {
                                names[id.name] = true
                            }
                        }
                        &ast::TypeSpec as spec => {
                            names[spec.name.name] = true
                        }
                    }
                }
            }
            &ast::AssignStmt as stmt => {
                if stmt.tok == token::DEFINE {
                    for lhs in stmt.lhs {
                        names[(assert_as<&ast::Ident>(lhs)).name] = true
                    }
                }
            }
        }
    }
    names.remove("_")
    return names
}

// A importNameFunc is used to query local import names in the caller, in a
// particular shadowing context.
// The shadow map contains additional names shadowed in the inlined code, at
// the position the local import name is to be used. The shadow map only needs
// to contain newly introduced names in the inlined code; names shadowed at the
// caller are handled automatically.
alias ImportNameFunc = (string, ShadowMap) -> string

// State.assign_stmts rewrites a statement assigning the results of a call into zero
// or more statements that assign its return operands, or (nil, false) if no
// such rewrite is possible. The set of bindings created by the result of
// assignStmts is the same as the set of bindings created by the callerStmt.
// The callee must contain exactly one return statement.
// This is (once again) a surprisingly complex task. For example, depending on
// types and existing bindings, the assignment
// a, b := f()
// could be rewritten as:
// a, b := 1, 2
// but may need to be written as:
// a, b := int8(1), int32(2)
// In the case where the return statement within f is a spread call to another
// function g(), we cannot explicitly convert the return values inline, and so
// it may be necessary to split the declaration and assignment of variables
// into separate statements:
// a, b := g()
// or
// var a int32
// a, b = g()
// or
// var (
// a int8
// b int32
// )
// a, b = g()
// Note: assignStmts may return (nil, true) if it determines that the rewritten
// assignment consists only of _ = nil assignments.
function (mutable st: &State).assign_stmts(caller_stmt: &ast::AssignStmt, return_operands: [ast::Expr], import_name: ImportNameFunc) -> ([ast::Stmt], boolean) {
    let logf = st.opts.logf
    let mutable caller = st.caller
    let callee = &st.callee.impl
    assert(callee.returns.length() == 1, "unexpected multiple returns")
    let result_info = callee.returns[0]
    let mutable lhs: [ast::Expr] = nil
    let mutable defs = ([&ast::Ident])::with_length(caller_stmt.lhs.length())
    let mutable blanks = ([boolean])::with_length(caller_stmt.lhs.length())
    let mutable by_type = typeutil::Map {}
    for (i, expr) in caller_stmt.lhs {
        lhs = lhs.appending(expr)
        {
            let (name, ok) = try_as<&ast::Ident>(expr)
            if ok {
                if name.name == "_" {
                    blanks[i] = true
                    continue
                }
                {
                    let (obj, is_def) = caller.info.defs[name]
                    if is_def {
                        defs[i] = name
                        let typ = obj.type()
                        let (mutable idxs, _) = try_as<[integer]>(by_type.at(typ))
                        idxs = idxs.appending(i)
                        by_type.set(typ, idxs)
                    }
                }
            }
        }
    }
    let mutable rhs: [ast::Expr] = nil
    let mutable call_idx = -1
    let mutable nil_blank_assigns = ({integer: UnitType})::new()
    let free_names = ({string: boolean})::new()
    let mutable non_trivial = ({integer: boolean})::new()
    const INCLUDE_COMPLIT_IDENTS = true
    for (i, expr) in caller_stmt.rhs {
        if expr == caller.call {
            assert(call_idx == -1, "malformed (duplicative) AST")
            call_idx = i
            for (j, return_operand) in return_operands {
                maps::copy(free_names, free::names(return_operand, INCLUDE_COMPLIT_IDENTS))
                rhs = rhs.appending(return_operand)
                if result_info[j] & NON_TRIVIAL_RESULT != 0 {
                    non_trivial[i + j] = true
                }
                if blanks[i + j] and result_info[j] & UNTYPED_NIL_RESULT != 0 {
                    nil_blank_assigns[i + j] = UnitType {}
                }
            }
        } else {
            expr = internalastutil::clone_node(expr)
            clear_positions(expr)
            maps::copy(free_names, free::names(expr, INCLUDE_COMPLIT_IDENTS))
            rhs = rhs.appending(expr)
        }
    }
    assert(call_idx >= 0, "failed to find call in RHS")
    if non_trivial.length() == 0 {
        logf("substrategy: splice assignment")
        return ([&ast::AssignStmt { lhs: lhs, tok: caller_stmt.tok, tok_pos: caller_stmt.tok_pos, rhs: rhs }], true)
    }
    let universe_any = types::universe.lookup("any")
    let type_expr = function(typ: types::Type, shadow: ShadowMap) -> ast::Expr {
        let mutable type_name: string = ""
        let mutable obj: &types::TypeName = nil
        {
            let mutable tname = typesinternal::type_name_for(typ)
            if tname != nil {
                obj = tname
                type_name = tname.name()
            }
        }
        if typ == universe_any.type() {
            type_name = "any"
        }
        if type_name == "" {
            return nil
        }
        if obj == nil or obj.pkg() == nil or obj.pkg() == caller.types {
            if shadow[type_name] != 0 {
                logf("cannot write shadowed type name %q", type_name)
                return nil
            }
            let (mutable obj, _) = try_as<&types::TypeName>(caller.lookup(type_name))
            if obj != nil and types::identical(obj.type(), typ) {
                return ast::new_ident(type_name)
            }
        } else {
            {
                let pkg_name = import_name(obj.pkg().path(), shadow)
                if pkg_name != "" {
                    return &ast::SelectorExpr { x: ast::new_ident(pkg_name), sel: ast::new_ident(type_name) }
                }
            }
        }
        return nil
    }
    if rhs.length() != lhs.length() {
        assert(rhs.length() == 1 and return_operands.length() == 1, "expected spread call")
        for id in defs {
            if id != nil and free_names[id.name] {
                return (nil, false)
            }
        }
        let mutable specs: [ast::Spec] = nil
        let mutable spec_idxs: [integer] = nil
        let shadow = ShadowMap::new()
        let mutable failed = false
        by_type.iterate(function(typ: types::Type, v: any) {
            if failed {
                return
            }
            let idxs = assert_as<[integer]>(v)
            spec_idxs = spec_idxs.appending(idxs[0])
            let texpr = type_expr(typ, shadow)
            if texpr == nil {
                failed = true
                return
            }
            let mutable spec = &ast::ValueSpec { type: texpr }
            for idx in idxs {
                spec.names = spec.names.appending(ast::new_ident(defs[idx].name))
            }
            specs = specs.appending(spec)
        })
        if failed {
            return (nil, false)
        }
        logf("substrategy: spread assignment")
        return ([&ast::DeclStmt { decl: &ast::GenDecl { tok: token::VAR, specs: specs } }, &ast::AssignStmt { lhs: caller_stmt.lhs, tok: token::ASSIGN, rhs: return_operands }], true)
    }
    assert(lhs.length() == rhs.length(), "mismatching LHS and RHS")
    let mutable orig_idxs: [integer] = nil
    let mutable i = 0
    for j in 0..<lhs.length() {
        {
            let (_, ok) = nil_blank_assigns[j]
            if not ok {
                lhs[i] = lhs[j]
                rhs[i] = rhs[j]
                orig_idxs = orig_idxs.appending(j)
                i += 1
            }
        }
    }
    lhs = lhs[..<i]
    rhs = rhs[..<i]
    if lhs.length() == 0 {
        logf("trivial assignment after pruning nil blanks assigns")
        return (nil, true)
    }
    for (i, expr) in rhs {
        let idx = orig_idxs[i]
        if non_trivial[idx] and defs[idx] != nil {
            let typ = caller.info.type_of(lhs[i])
            let mutable texpr = type_expr(typ, nil)
            if texpr == nil {
                return (nil, false)
            }
            {
                let (_, ok) = try_as<&ast::StarExpr>(texpr)
                if ok {
                    texpr = &ast::ParenExpr { x: texpr }
                }
            }
            rhs[i] = &ast::CallExpr { fun: texpr, args: [expr] }
        }
    }
    logf("substrategy: convert assignment")
    return ([&ast::AssignStmt { lhs: lhs, tok: caller_stmt.tok, rhs: rhs }], true)
}

// tail_call_safe_return reports whether the callee's return statements may be safely
// used to return from the function enclosing the caller (which must exist).
function tail_call_safe_return(mutable caller: &Caller, mutable callee_symbol: &types::Func, callee: &GobCallee) -> boolean {
    if not has_non_trivial_return(callee.returns) {
        return true
    }
    let mutable caller_type: types::Type = nil
    label 'loop:
    for n in caller.path {
        when n is {
            &ast::FuncDecl as f => {
                caller_type = caller.info.object_of(f.name).type()
                break 'loop
            }
            &ast::FuncLit as f => {
                caller_type = caller.info.type_of(f)
                break 'loop
            }
        }
    }
    let caller_results = (assert_as<&types::Signature>(caller_type)).results()
    let callee_results = (assert_as<&types::Signature>(callee_symbol.type())).results()
    return types::identical(caller_results, callee_results)
}

// has_non_trivial_return reports whether any of the returns involve a nontrivial
// implicit conversion of a result expression.
function has_non_trivial_return(return_info: [[ReturnOperandFlags]]) -> boolean {
    for result_info in return_info {
        for r in result_info {
            if r & NON_TRIVIAL_RESULT != 0 {
                return true
            }
        }
    }
    return false
}

struct UnitType {}
