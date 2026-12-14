// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/inline/inline.go
module inline

import fmt
import go.ast
import go.types
import slices
import strings
import embed as _
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/analysis/passes/internal/gofixdirective"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/packagepath"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/refactor/inline"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"

//go:embed doc.go
let mutable doc: string

export let mutable analyzer = &analysis::Analyzer {
    name: "inline",
    doc: analyzerutil::must_extract_doc(doc, "inline"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/inline",
    run: run,
    fact_types: [nil as &GoFixInlineFuncFact, nil as &GoFixInlineConstFact, nil as &GoFixInlineAliasFact],
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
}

let mutable allow_binding_decl: boolean

let mutable lazy_edits: boolean

function init() {
    analyzer.flags.bool_var(&allow_binding_decl, "allow_binding_decl", false, "permit inlinings that require a 'var params = args' declaration")
    analyzer.flags.bool_var(&lazy_edits, "lazy_edits", false, "compute edits lazily (only meaningful to gopls driver)")
}

// Analyzer holds the state for this analysis.
struct Analyzer {
    pass: &analysis::Pass,
    root: inspector::Cursor,
    index: &typeindex::Index,
    file_content: {string: [byte]},
    inlinable_funcs: {&types::Func: &inline::Callee},
    inlinable_consts: {&types::Const: &GoFixInlineConstFact},
    inlinable_aliases: {&types::TypeName: &GoFixInlineAliasFact},
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable a = &Analyzer {
        pass: pass,
        root: (assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])).root(),
        index: assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer]),
        file_content: ({string: [byte]})::new(),
        inlinable_funcs: ({&types::Func: &inline::Callee})::new(),
        inlinable_consts: ({&types::Const: &GoFixInlineConstFact})::new(),
        inlinable_aliases: ({&types::TypeName: &GoFixInlineAliasFact})::new(),
    }
    gofixdirective::find(pass, a.root, a)
    a.inline()
    return (nil, nil)
}

// Analyzer.handle_func exports a fact for functions marked with go:fix.
export function (mutable a: &Analyzer).handle_func(mutable decl: &ast::FuncDecl) {
    let (content, mutable err) = a.read_file(decl)
    if err != nil {
        a.pass.reportf(decl.doc.pos(), "invalid inlining candidate: cannot read source file: %v", err)
        return
    }
    let mutable callee: &inline::Callee = nil
    (callee, err) = inline::analyze_callee(discard, a.pass.fset, a.pass.pkg, a.pass.types_info, decl, content)
    if err != nil {
        a.pass.reportf(decl.doc.pos(), "invalid inlining candidate: %v", err)
        return
    }
    let fn = assert_as<&types::Func>(a.pass.types_info.defs[decl.name])
    a.pass.export_object_fact(fn, &GoFixInlineFuncFact { callee: callee })
    a.inlinable_funcs[fn] = callee
}

// Analyzer.handle_alias exports a fact for aliases marked with go:fix.
export function (mutable a: &Analyzer).handle_alias(spec: &ast::TypeSpec) {
    let typ = &GoFixInlineAliasFact {}
    let mutable lhs = assert_as<&types::TypeName>(a.pass.types_info.defs[spec.name])
    a.inlinable_aliases[lhs] = typ
    if lhs.exported() and typesinternal::is_package_level(lhs) {
        a.pass.export_object_fact(lhs, typ)
    }
}

// Analyzer.handle_const exports a fact for constants marked with go:fix.
export function (mutable a: &Analyzer).handle_const(name_ident: &ast::Ident, rhs_ident: &ast::Ident) {
    let mutable lhs = assert_as<&types::Const>(a.pass.types_info.defs[name_ident])
    let mutable rhs = assert_as<&types::Const>(a.pass.types_info.uses[rhs_ident])
    let mutable con = &GoFixInlineConstFact { rhs_name: rhs.name(), rhs_pkg_name: rhs.pkg().name(), rhs_pkg_path: rhs.pkg().path() }
    if rhs.pkg() == a.pass.pkg {
        con.rhs_obj = rhs
    }
    a.inlinable_consts[lhs] = con
    if lhs.exported() and typesinternal::is_package_level(lhs) {
        a.pass.export_object_fact(lhs, con)
    }
}

// Analyzer.inline inlines each static call to an inlinable function
// and each reference to an inlinable constant or type alias.
function (mutable a: &Analyzer).inline() {
    for cur in a.root.preorder(nil as &ast::CallExpr, nil as &ast::Ident) {
        when cur.node() is {
            &ast::CallExpr as n => {
                a.inline_call(n, cur)
            }
            &ast::Ident as n => {
                when a.pass.types_info.uses[n] is {
                    &types::TypeName as t => {
                        a.inline_alias(t, cur)
                    }
                    &types::Const as t => {
                        a.inline_const(t, cur)
                    }
                }
            }
        }
    }
}

// If call is a call to an inlinable func, suggest inlining its use at cur.
function (mutable a: &Analyzer).inline_call(mutable call: &ast::CallExpr, cur: inspector::Cursor) {
    {
        let fn = typeutil::static_callee(a.pass.types_info, call)
        if fn != nil {
            let (mutable callee, ok) = a.inlinable_funcs[fn]
            if not ok {
                let mutable fact = GoFixInlineFuncFact {}
                if a.pass.import_object_fact(fn, &fact) {
                    callee = fact.callee
                    a.inlinable_funcs[fn] = callee
                }
            }
            if callee == nil {
                return
            }
            if a.within_test_of(cur, fn) {
                return
            }
            let mutable edits: [analysis::TextEdit] = nil
            if not lazy_edits {
                let caller = &inline::Caller {
                    fset: a.pass.fset,
                    types: a.pass.pkg,
                    info: a.pass.types_info,
                    file: astutil::enclosing_file(cur),
                    call: call,
                    count_uses: function(pkgname: &types::PkgName) -> integer {
                        return moreiters::len(a.index.uses(pkgname))
                    },
                }
                let (res, err) = inline::inline(caller, callee, &inline::Options { logf: discard })
                if err != nil {
                    a.pass.reportf(call.lparen, "%v", err)
                    return
                }
                if res.literalized {
                    return
                }
                if res.binding_decl and not allow_binding_decl {
                    return
                }
                edits = res.edits
            }
            a.pass.report(analysis::Diagnostic {
                pos: call.pos(),
                end: call.end(),
                message: fmt::sprintf("Call of %v should be inlined", callee),
                category: "inline_call",
                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Inline call of %v", callee), text_edits: edits }],
            })
        }
    }
}

// Analyzer.within_test_of reports whether cur is within a dedicated test
// function for the inlinable target function.
// A call within its dedicated test should not be inlined.
function (mutable a: &Analyzer).within_test_of(cur: inspector::Cursor, mutable target: &types::Func) -> boolean {
    let (cur_func_decl, ok) = moreiters::first(cur.enclosing(nil as &ast::FuncDecl))
    if not ok {
        return false
    }
    let mutable func_decl = assert_as<&ast::FuncDecl>(cur_func_decl.node())
    if func_decl.recv != nil {
        return false
    }
    if strings::trim_suffix(a.pass.pkg.path(), "_test") != target.pkg().path() {
        return false
    }
    if not strings::has_suffix(a.pass.fset.file(func_decl.pos()).name(), "_test.go") {
        return false
    }
    let mutable symbol = target.name()
    {
        let recv = target.signature().recv()
        if recv != nil {
            let (_, mutable named) = typesinternal::receiver_named(recv)
            symbol = named.obj().name() + "_" + symbol
        }
    }
    let fname = func_decl.name.name
    for pre in ["Test", "Example", "Bench"] {
        if fname == pre + symbol or strings::has_prefix(fname, pre + symbol + "_") {
            return true
        }
    }
    return false
}

// If tn is the TypeName of an inlinable alias, suggest inlining its use at cur.
function (mutable a: &Analyzer).inline_alias(mutable tn: &types::TypeName, mutable cur_id: inspector::Cursor) {
    let (mutable inalias, ok) = a.inlinable_aliases[tn]
    if not ok {
        let mutable fact = GoFixInlineAliasFact {}
        if a.pass.import_object_fact(tn, &fact) {
            inalias = &fact
            a.inlinable_aliases[tn] = inalias
        }
    }
    if inalias == nil {
        return
    }
    let mutable alias = assert_as<&types::Alias>(tn.type())
    let mutable type_param_names = ({&types::TypeName: boolean})::new()
    for tp in alias.type_params().type_params() {
        type_param_names[tp.obj()] = true
    }
    let mutable rhs = alias.rhs()
    let cur_path = a.pass.pkg.path()
    let cur_file = astutil::enclosing_file(cur_id)
    let mutable id = assert_as<&ast::Ident>(cur_id.node())
    let mutable expr: ast::Expr = id
    if cur_id.parent_edge_kind() == edge::SELECTOR_EXPR_SEL {
        cur_id = cur_id.parent()
        expr = assert_as<ast::Expr>(cur_id.node())
    }
    when cur_id.parent_edge_kind() is {
        edge::INDEX_EXPR_X => {
            cur_id = cur_id.parent()
            expr = assert_as<&ast::IndexExpr>(cur_id.node())
        }
        edge::INDEX_LIST_EXPR_X => {
            cur_id = cur_id.parent()
            expr = assert_as<&ast::IndexListExpr>(cur_id.node())
        }
    }
    {
        let (mutable v, ok) = try_as<&types::Var>(a.pass.types_info.defs[id])
        if ok and v.embedded() {
            let mutable identical_name = false
            {
                let (mutable rhs, ok) = try_as<&types::Named>(alias.rhs())
                if ok {
                    identical_name = alias.obj().name() == rhs.obj().name()
                }
            }
            if not identical_name {
                return
            }
        }
    }
    let mutable t = assert_as<&types::Alias>(a.pass.types_info.type_of(expr))
    {
        let mutable targs = t.type_args()
        if targs.len() > 0 {
            let (inst_alias, _) = types::instantiate(nil, alias, slices::collect(targs.types()), false)
            rhs = (assert_as<&types::Alias>(inst_alias)).rhs()
        }
    }
    let mutable import_prefixes = { cur_path: "" }
    let mutable edits: [analysis::TextEdit] = nil
    for tn in typenames(rhs) {
        if type_param_names[tn] {
            continue
        }
        let mutable pkg_path: string = ""
        let mutable pkg_name: string = ""
        {
            let mutable pkg = tn.pkg()
            if pkg != nil {
                pkg_path = pkg.path()
                pkg_name = pkg.name()
            }
        }
        if pkg_path == "" or pkg_path == cur_path {
            let mutable scope = a.pass.types_info.scopes[cur_file].innermost(id.pos())
            let (_, obj) = scope.lookup_parent(tn.name(), id.pos())
            if obj != tn {
                return
            }
        } else if not packagepath::can_import(a.pass.pkg.path(), pkg_path) {
            return
        } else {
            {
                let (_, ok) = import_prefixes[pkg_path]
                if not ok {
                    let (prefix, eds) = refactor::add_import(a.pass.types_info, cur_file, pkg_name, pkg_path, tn.name(), id.pos())
                    import_prefixes[pkg_path] = strings::trim_suffix(prefix, ".")
                    edits = edits.extend(eds)
                }
            }
        }
    }
    let new_text = types::type_string(rhs, function(mutable p: &types::Package) -> string {
        if p == a.pass.pkg {
            return ""
        }
        {
            let (prefix, ok) = import_prefixes[p.path()]
            if ok {
                return prefix
            }
        }
        panic(fmt::sprintf("in %q, package path %q has no import prefix", rhs, p.path()))
    })
    a.report_inline("type alias", "Type alias", expr, edits, new_text)
}

// typenames returns the TypeNames for types within t (including t itself) that have
// them: basic types, named types and alias types.
// The same name may appear more than once.
function typenames(t: types::Type) -> [&types::TypeName] {
    let mutable tns: [&types::TypeName] = nil
    let mutable visit: (types::Type) -> unit = nil
    visit = function(t: types::Type) {
        {
            let (has_name, ok) = try_as<interface { function obj() -> &types::TypeName }>(t)
            if ok {
                tns = tns.appending(has_name.obj())
            }
        }
        {
            let t = t
            when t is {
                &types::Basic as t => {
                    tns = tns.appending(assert_as<&types::TypeName>(types::universe.lookup(t.name())))
                }
                &types::Named as t => {
                    for t in t.type_args().types() {
                        visit(t)
                    }
                }
                &types::Alias as t => {
                    for t in t.type_args().types() {
                        visit(t)
                    }
                }
                &types::TypeParam as t => {
                    tns = tns.appending(t.obj())
                }
                &types::Pointer as t => {
                    visit(t.elem())
                }
                &types::Slice as t => {
                    visit(t.elem())
                }
                &types::Array as t => {
                    visit(t.elem())
                }
                &types::Chan as t => {
                    visit(t.elem())
                }
                &types::Map as t => {
                    visit(t.key())
                    visit(t.elem())
                }
                &types::Struct as t => {
                    for field in t.fields() {
                        visit(field.type())
                    }
                }
                &types::Signature as t => {
                    if t.type_params() != nil {
                        panic("Signature.TypeParams in type expression")
                    }
                    visit(t.params())
                    visit(t.results())
                }
                &types::Interface as t => {
                    for etyp in t.embedded_types() {
                        visit(etyp)
                    }
                    for method in t.explicit_methods() {
                        visit(method.type())
                    }
                }
                &types::Tuple as t => {
                    for v in t.variables() {
                        visit(v.type())
                    }
                }
                &types::Union => {
                    panic("Union in type expression")
                }
                _ => {
                    panic(fmt::sprintf("unknown type %T", t))
                }
            }
        }
    }
    visit(t)
    return tns
}

// If con is an inlinable constant, suggest inlining its use at cur.
function (mutable a: &Analyzer).inline_const(con: &types::Const, cur: inspector::Cursor) {
    let (mutable incon, ok) = a.inlinable_consts[con]
    if not ok {
        let mutable fact = GoFixInlineConstFact {}
        if a.pass.import_object_fact(con, &fact) {
            incon = &fact
            a.inlinable_consts[con] = incon
        }
    }
    if incon == nil {
        return
    }
    let cur_file = astutil::enclosing_file(cur)
    let mutable n = assert_as<&ast::Ident>(cur.node())
    if a.pass.pkg.path() == incon.rhs_pkg_path {
        let mutable scope = a.pass.types_info.scopes[cur_file].innermost(n.pos())
        let (_, obj) = scope.lookup_parent(incon.rhs_name, n.pos())
        if obj == nil {
            panic(fmt::sprintf("no object for inlinable const %s RHS %s", n.name, incon.rhs_name))
        }
        if obj != incon.rhs_obj {
            return
        }
    } else if not packagepath::can_import(a.pass.pkg.path(), incon.rhs_pkg_path) {
        return
    }
    let mutable import_prefix: string = ""
    let mutable edits: [analysis::TextEdit] = nil
    if incon.rhs_pkg_path != a.pass.pkg.path() {
        (import_prefix, edits) = refactor::add_import(a.pass.types_info, cur_file, incon.rhs_pkg_name, incon.rhs_pkg_path, incon.rhs_name, n.pos())
    }
    let mutable expr: ast::Expr = n
    if cur.parent_edge_kind() == edge::SELECTOR_EXPR_SEL {
        expr = assert_as<ast::Expr>(cur.parent().node())
    }
    a.report_inline("constant", "Constant", expr, edits, import_prefix + incon.rhs_name)
}

// Analyzer.report_inline reports a diagnostic for fixing an inlinable name.
function (a: &Analyzer).report_inline(kind: string, cap_kind: string, ident: ast::Expr, mutable edits: [analysis::TextEdit], new_text: string) {
    edits = edits.appending(analysis::TextEdit { pos: ident.pos(), end: ident.end(), new_text: new_text as [byte] })
    let name = astutil::format(a.pass.fset, ident)
    a.pass.report(analysis::Diagnostic {
        pos: ident.pos(),
        end: ident.end(),
        message: fmt::sprintf("%s %s should be inlined", cap_kind, name),
        suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Inline %s %s", kind, name), text_edits: edits }],
    })
}

function (mutable a: &Analyzer).read_file(node: ast::Node) -> ([byte], Error) {
    let filename = a.pass.fset.file(node.pos()).name()
    let (mutable content, ok) = a.file_content[filename]
    if not ok {
        let mutable err: Error = nil
        (content, err) = a.pass.read_file(filename)
        if err != nil {
            return (nil, err)
        }
        a.file_content[filename] = content
    }
    return (content, nil)
}

// A goFixInlineFuncFact is exported for each function marked "//go:fix inline".
// It holds information about the callee to support inlining.
struct GoFixInlineFuncFact {
    export callee: &inline::Callee,
}

export function (mutable f: &GoFixInlineFuncFact).string() -> string {
    return "goFixInline " + f.callee.string()
}

export function (&GoFixInlineFuncFact).a_fact() {
}

// A goFixInlineConstFact is exported for each constant marked "//go:fix inline".
// It holds information about an inlinable constant. Gob-serializable.
struct GoFixInlineConstFact {
    export rhs_name: string,
    export rhs_pkg_path: string,
    export rhs_pkg_name: string,
    rhs_obj: types::Object,
}

export function (c: &GoFixInlineConstFact).string() -> string {
    return fmt::sprintf("goFixInline const %q.%s", c.rhs_pkg_path, c.rhs_name)
}

export function (&GoFixInlineConstFact).a_fact() {
}

// A goFixInlineAliasFact is exported for each type alias marked "//go:fix inline".
// It holds no information; its mere existence demonstrates that an alias is inlinable.
struct GoFixInlineAliasFact {}

export function (c: &GoFixInlineAliasFact).string() -> string {
    return "goFixInline alias"
}

export function (&GoFixInlineAliasFact).a_fact() {
}

function discard(_: string, _: [any]...) {
}
