// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/inline/callee.go
module inline

import bytes
import encoding.gob
import fmt
import go.ast
import go.parser
import go.token
import go.types
import slices
import strings
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"

// A Callee holds information about an inlinable function. Gob-serializable.
export struct Callee {
    impl: GobCallee,
}

export function (callee: &Callee).string() -> string {
    return callee.impl.name
}

struct GobCallee {
    export content: [byte],
    export pkg_path: string,
    export name: string,
    export go_version: string,
    export unexported: [string],
    export free_refs: [FreeRef],
    export free_objs: [Object],
    export valid_for_call_stmt: boolean,
    export num_results: integer,
    export params: [&ParamInfo],
    export type_params: [&ParamInfo],
    export results: [&ParamInfo],
    export effects: [integer],
    export has_defer: boolean,
    export has_bare_return: boolean,
    export returns: [[ReturnOperandFlags]],
    export labels: [string],
    export falcon: FalconResult,
}

// ReturnOperandFlags records metadata about a single result expression in a return
// statement.
type ReturnOperandFlags = integer

const NON_TRIVIAL_RESULT: ReturnOperandFlags = 1

const UNTYPED_NIL_RESULT: ReturnOperandFlags = 2

// A freeRef records a reference to a free object. Gob-serializable.
// (This means free relative to the FuncDecl as a whole, i.e. excluding parameters.)
struct FreeRef {
    export offset: integer,
    export object: integer,
}

// An object abstracts a free types.Object referenced by the callee. Gob-serializable.
struct Object {
    export name: string,
    export kind: string,
    export pkg_path: string,
    export pkg_name: string,
    export valid_pos: boolean,
    export shadow: ShadowMap,
}

// analyze_callee analyzes a function that is a candidate for inlining
// and returns a Callee that describes it. The Callee object, which is
// serializable, can be passed to one or more subsequent calls to
// Inline, each with a different Caller.
// This design allows separate analysis of callers and callees in the
// golang.org/x/tools/go/analysis framework: the inlining information
// about a callee can be recorded as a "fact".
// The content should be the actual input to the compiler, not the
// apparent source file according to any //line directives that
// may be present within it.
export function analyze_callee(logf: (string, [any]) -> unit, mutable fset: &token::FileSet, mutable pkg: &types::Package, mutable info: &types::Info, mutable decl: &ast::FuncDecl, mutable content: [byte]) -> (&Callee, Error) {
    check_info_fields(info)
    let mutable fn = assert_as<&types::Func>(info.defs[decl.name])
    let mutable sig = assert_as<&types::Signature>(fn.object.type())
    logf("analyzeCallee %v @ %v", fn, fset.position_for(decl.pos(), false))
    let mutable name: string = ""
    if sig.recv() == nil {
        name = fmt::sprintf("%s.%s", fn.pkg().name(), fn.object.name())
    } else {
        name = fmt::sprintf("(%s).%s", types::type_string(sig.recv().object.type(), &types::Package::name), fn.object.name())
    }
    if decl.body == nil {
        return (nil, fmt::errorf("cannot inline function %s as it has no body", name))
    }
    let mutable go_version: string = ""
    for (file, v) in info.file_versions {
        if file.pos() < decl.pos() and decl.pos() < file.end() {
            go_version = v
            break
        }
    }
    let field_objs = field_objs(sig)
    let mutable free_obj_index = ({types::Object: integer})::new()
    let mutable free_objs: [Object] = nil
    let mutable free_refs: [FreeRef] = nil
    let mutable unexported: [string] = nil
    let mutable f: (ast::Node, [ast::Node]) -> boolean = nil
    let mutable stack: [ast::Node] = nil
    stack = stack.appending(decl.type)
    let visit = function(n: ast::Node, stack: [ast::Node]) {
        ast::preorder_stack(n, stack, f)
    }
    f = function(n: ast::Node, stack: [ast::Node]) -> boolean {
        when n is {
            &ast::SelectorExpr as n => {
                {
                    let (mutable sel, ok) = info.selections[n]
                    if ok and not within(sel.obj().pos(), decl) and not n.sel.is_exported() {
                        let sym = fmt::sprintf("(%s).%s", info.type_of(n.x), n.sel.name)
                        unexported = unexported.appending(sym)
                    }
                }
                visit(n.x, stack)
                return false
            }
            &ast::CompositeLit as n => {
                let lit_type = typeparams::deref(info.type_of(n))
                {
                    let (mutable s, ok) = try_as<&types::Struct>(typeparams::core_type(lit_type))
                    if ok {
                        if n.type != nil {
                            visit(n.type, stack)
                        }
                        for (i, elt) in n.elts {
                            let mutable field: &types::Var = nil
                            let mutable value: ast::Expr = nil
                            {
                                let (kv, ok) = try_as<&ast::KeyValueExpr>(elt)
                                if ok {
                                    field = assert_as<&types::Var>(info.uses[assert_as<&ast::Ident>(kv.key)])
                                    value = kv.value
                                } else {
                                    field = s.field(i)
                                    value = elt
                                }
                            }
                            if not within(field.object.pos(), decl) and not field.object.exported() {
                                let sym = fmt::sprintf("(%s).%s", lit_type, field.object.name())
                                unexported = unexported.appending(sym)
                            }
                            visit(value, stack)
                        }
                        return false
                    }
                }
            }
            &ast::Ident as n => {
                {
                    let (obj, ok) = info.uses[n]
                    if ok {
                        if is_field(obj) or is_method(obj) {
                            panic(obj)
                        }
                        if not n.is_exported() and obj.pkg() != nil and obj.parent() == obj.pkg().scope() {
                            unexported = unexported.appending(n.name)
                        }
                        if obj == fn or not within(obj.pos(), decl) {
                            let (mutable objidx, ok) = free_obj_index[obj]
                            if not ok {
                                objidx = free_obj_index.length()
                                let mutable pkg_path: string = ""
                                let mutable pkg_name: string = ""
                                {
                                    let (mutable pn, ok) = try_as<&types::PkgName>(obj)
                                    if ok {
                                        pkg_path = pn.imported().path()
                                        pkg_name = pn.imported().name()
                                    } else if obj.pkg() != nil {
                                        pkg_path = obj.pkg().path()
                                        pkg_name = obj.pkg().name()
                                    }
                                }
                                free_objs = free_objs.appending(Object {
                                    name: obj.name(),
                                    kind: object_kind(obj),
                                    pkg_name: pkg_name,
                                    pkg_path: pkg_path,
                                    valid_pos: obj.pos().is_valid(),
                                })
                                free_obj_index[obj] = objidx
                            }
                            free_objs[objidx].shadow = free_objs[objidx].shadow.add(info, field_objs, obj.name(), stack)
                            free_refs = free_refs.appending(FreeRef { offset: (n.pos() - decl.pos()) as integer, object: objidx })
                        }
                    }
                }
            }
        }
        return true
    }
    visit(decl, stack)
    let mutable valid_for_call_stmt = false
    if decl.body.list.length() != 1 {
    } else {
        {
            let (ret, ok) = try_as<&ast::ReturnStmt>(decl.body.list[0])
            if ok and ret.results.length() == 1 {
                valid_for_call_stmt = function() -> boolean {
                    when ast::unparen(ret.results[0]) is {
                        &ast::CallExpr as expr => {
                            let callee = typeutil::callee(info, expr)
                            if callee == nil {
                                return false
                            }
                            {
                                let (mutable builtin, ok) = try_as<&types::Builtin>(callee)
                                if ok {
                                    return builtin.object.name() == "copy" or builtin.object.name() == "recover"
                                }
                            }
                            return true
                        }
                        &ast::UnaryExpr as expr => {
                            return expr.op == token::ARROW
                        }
                    }
                    return false
                }()
            }
        }
    }
    let mutable has_defer = false
    let mutable has_bare_return = false
    let mutable return_info: [[ReturnOperandFlags]] = nil
    let mutable labels: [string] = nil
    ast::inspect(decl.body, function(n: ast::Node) -> boolean {
        when n is {
            &ast::FuncLit => {
                return false
            }
            &ast::DeferStmt => {
                has_defer = true
            }
            &ast::LabeledStmt as n => {
                labels = labels.appending(n.label.name)
            }
            &ast::ReturnStmt as n => {
                let mutable result_info: [ReturnOperandFlags] = nil
                if n.results.length() > 0 {
                    let mutable arg_info = function(i: integer) -> (ast::Expr, types::Type) {
                        let expr = n.results[i]
                        return (expr, info.type_of(expr))
                    }
                    if n.results.length() == 1 and sig.results().len() > 1 {
                        let mutable tuple = assert_as<&types::Tuple>(info.type_of(n.results[0]))
                        arg_info = function(i: integer) -> (ast::Expr, types::Type) {
                            return (nil, tuple.at(i).object.type())
                        }
                    }
                    for i in 0..<sig.results().len() {
                        let (expr, typ) = arg_info(i)
                        let mutable flags: ReturnOperandFlags = 0
                        if typ == types::typ[types::UNTYPED_NIL] {
                            flags |= UNTYPED_NIL_RESULT
                        }
                        if not trivial_conversion(info.types[expr].value, typ, sig.results().at(i).object.type()) {
                            flags |= NON_TRIVIAL_RESULT
                        }
                        result_info = result_info.appending(flags)
                    }
                } else if sig.results().len() > 0 {
                    has_bare_return = true
                }
                return_info = return_info.appending(result_info)
            }
        }
        return true
    })
    for obj in free_objs {
        if strings::has_prefix(obj.name, "_Cfunc_") or strings::has_prefix(obj.name, "_Ctype_") or strings::has_prefix(obj.name, "_Cvar_") {
            return (nil, fmt::errorf("cannot inline cgo-generated functions"))
        }
    }
    content = ("package _\n" as [byte]).extend(content[offset_of(fset, decl.pos())..<offset_of(fset, decl.end())])
    {
        let (_, _, err) = parse_compact(content)
        if err != nil {
            return (nil, err)
        }
    }
    let (params, results, effects, falcon) = analyze_params(logf, fset, info, decl)
    let tparams = analyze_type_params(logf, fset, info, decl)
    return (&Callee { impl: GobCallee {
        content: content,
        pkg_path: pkg.path(),
        name: name,
        go_version: go_version,
        unexported: unexported,
        free_objs: free_objs,
        free_refs: free_refs,
        valid_for_call_stmt: valid_for_call_stmt,
        num_results: sig.results().len(),
        params: params,
        type_params: tparams,
        results: results,
        effects: effects,
        has_defer: has_defer,
        has_bare_return: has_bare_return,
        returns: return_info,
        labels: labels,
        falcon: falcon,
    } }, nil)
}

// parse_compact parses a Go source file of the form "package _\n func f() { ... }"
// and returns the sole function declaration.
function parse_compact(content: [byte]) -> (&token::FileSet, &ast::FuncDecl, Error) {
    let fset = token::new_file_set()
    const MODE = parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION | parser::ALL_ERRORS
    let (f, err) = parser::parse_file(fset, "callee.go", content, MODE)
    if err != nil {
        return (nil, nil, fmt::errorf("internal error: cannot compact file: %v", err))
    }
    return (fset, assert_as<&ast::FuncDecl>(f.decls[0]), nil)
}

// A paramInfo records information about a callee receiver, parameter, or result variable.
struct ParamInfo {
    export name: string,
    export index: integer,
    export is_result: boolean,
    export is_interface: boolean,
    export assigned: boolean,
    export escapes: boolean,
    export refs: [RefInfo],
    export shadow: ShadowMap,
    export falcon_type: string,
}

struct RefInfo {
    export offset: integer,
    export assignable: boolean,
    export iface_assignment: boolean,
    export affects_inference: boolean,
    export is_selection_operand: boolean,
}

// analyze_params computes information about parameters of the function declared by decl,
// including a simple "address taken" escape analysis.
// It returns two new arrays, one of the receiver and parameters, and
// the other of the result variables of the function.
// The input must be well-typed.
function analyze_params(logf: (string, [any]) -> unit, fset: &token::FileSet, info: &types::Info, mutable decl: &ast::FuncDecl) -> ([&ParamInfo], [&ParamInfo], [integer], FalconResult) {
    let mutable params: [&ParamInfo] = nil
    let mutable results: [&ParamInfo] = nil
    let mutable effects: [integer] = nil
    let mutable sig = signature(fset, info, decl)
    let mutable param_infos = ({&types::Var: &ParamInfo})::new()
    {
        let new_param_info = function(mutable param: &types::Var, is_result: boolean) -> &ParamInfo {
            let info = &ParamInfo {
                name: param.object.name(),
                is_result: is_result,
                index: param_infos.length(),
                is_interface: is_non_type_param_interface(param.object.type()),
            }
            param_infos[param] = info
            return info
        }
        if sig.recv() != nil {
            params = params.appending(new_param_info(sig.recv(), false))
        }
        for v in sig.params().variables() {
            params = params.appending(new_param_info(v, false))
        }
        for v in sig.results().variables() {
            results = results.appending(new_param_info(v, true))
        }
    }
    escape(info, decl, function(v: &types::Var, escapes: boolean) {
        {
            let mutable info = param_infos[v]
            if info != nil {
                if escapes {
                    info.escapes = true
                } else {
                    info.assigned = true
                }
            }
        }
    })
    let field_objs = field_objs(sig)
    let mutable stack: [ast::Node] = nil
    stack = stack.appending(decl.type)
    ast::preorder_stack(decl.body, stack, function(n: ast::Node, mutable stack: [ast::Node]) -> boolean {
        {
            let (id, ok) = try_as<&ast::Ident>(n)
            if ok {
                {
                    let (v, ok) = try_as<&types::Var>(info.uses[id])
                    if ok {
                        {
                            let (mutable pinfo, ok) = param_infos[v]
                            if ok {
                                stack = stack.appending(n)
                                let (assignable, iface_assign, affects_inference) = analyze_assignment(info, stack)
                                let ref = RefInfo {
                                    offset: (n.pos() - decl.pos()) as integer,
                                    assignable: assignable,
                                    iface_assignment: iface_assign,
                                    affects_inference: affects_inference,
                                    is_selection_operand: is_selection_operand(stack),
                                }
                                pinfo.refs = pinfo.refs.appending(ref)
                                pinfo.shadow = pinfo.shadow.add(info, field_objs, pinfo.name, stack)
                            }
                        }
                    }
                }
            }
        }
        return true
    })
    effects = calleefx(info, decl.body, param_infos)
    logf("effects list = %v", effects)
    let falcon = falcon(logf, fset, param_infos, info, decl)
    return (params, results, effects, falcon)
}

// analyze_type_params computes information about the type parameters of the function declared by decl.
function analyze_type_params(_: Logger, fset: &token::FileSet, info: &types::Info, mutable decl: &ast::FuncDecl) -> [&ParamInfo] {
    let mutable sig = signature(fset, info, decl)
    let mutable param_infos = ({&types::TypeName: &ParamInfo})::new()
    let mutable params: [&ParamInfo] = nil
    let collect = function(mutable tpl: &types::TypeParamList) {
        for tparam in tpl.type_params() {
            let mutable type_name = tparam.obj()
            let info = &ParamInfo { name: type_name.object.name() }
            params = params.appending(info)
            param_infos[type_name] = info
        }
    }
    collect(sig.recv_type_params())
    collect(sig.type_params())
    let visit = function(n: ast::Node, stack: [ast::Node]) -> boolean {
        {
            let (id, ok) = try_as<&ast::Ident>(n)
            if ok {
                {
                    let (v, ok) = try_as<&types::TypeName>(info.uses[id])
                    if ok {
                        {
                            let (mutable pinfo, ok) = param_infos[v]
                            if ok {
                                let ref = RefInfo { offset: (n.pos() - decl.pos()) as integer }
                                pinfo.refs = pinfo.refs.appending(ref)
                                pinfo.shadow = pinfo.shadow.add(info, nil, pinfo.name, stack)
                            }
                        }
                    }
                }
            }
        }
        return true
    }
    let mutable stack: [ast::Node] = nil
    stack = stack.appending(decl.type)
    if decl.type.params != nil {
        ast::preorder_stack(decl.type.params, stack, visit)
    }
    if decl.type.results != nil {
        ast::preorder_stack(decl.type.results, stack, visit)
    }
    ast::preorder_stack(decl.body, stack, visit)
    return params
}

function signature(mutable fset: &token::FileSet, info: &types::Info, mutable decl: &ast::FuncDecl) -> &types::Signature {
    let (fnobj, ok) = info.defs[decl.name]
    if not ok {
        panic(fmt::sprintf("%s: no func object for %q", fset.position_for(decl.name.pos(), false), decl.name))
    }
    return assert_as<&types::Signature>(fnobj.type())
}

// analyze_assignment looks at the given stack, and analyzes certain
// attributes of the innermost expression.
// In all cases we 'fail closed' when we cannot detect (or for simplicity
// choose not to detect) the condition in question, meaning we err on the side
// of the more restrictive rule. This is noted for each result below.
// - assignable reports whether the expression is used in a position where
// assignability rules apply, such as in an actual assignment, as call
// argument, or in a send to a channel. Defaults to 'false'. If assignable
// is false, the other two results are irrelevant.
// - ifaceAssign reports whether that assignment is to an interface type.
// This is important as we want to preserve the concrete type in that
// assignment. Defaults to 'true'. Notably, if the assigned type is a type
// parameter, we assume that it could have interface type.
// - affectsInference is (somewhat vaguely) defined as whether or not the
// type of the operand may affect the type of the surrounding syntax,
// through type inference. It is infeasible to completely reverse engineer
// type inference, so we over approximate: if the expression is an argument
// to a call to a generic function (but not method!) that uses type
// parameters, assume that unification of that argument may affect the
// inferred types.
function analyze_assignment(mutable info: &types::Info, stack: [ast::Node]) -> (boolean, boolean, boolean) {
    let (remaining, parent, expr) = expr_context(stack)
    if parent == nil {
        return (false, false, false)
    }
    {
        let (assign, ok) = try_as<&ast::AssignStmt>(parent)
        if ok {
            for (i, v) in assign.rhs {
                if v == expr {
                    if i >= assign.lhs.length() {
                        return (false, false, false)
                    }
                    if i < assign.lhs.length() {
                        {
                            let (id, _) = try_as<&ast::Ident>(assign.lhs[i])
                            if id != nil and info.defs[id] != nil {
                                return (false, false, false)
                            }
                        }
                        let typ = info.type_of(assign.lhs[i])
                        return (true, typ == nil or types::is_interface(typ), false)
                    }
                    return (assign.tok == token::ASSIGN, true, false)
                }
            }
        }
    }
    {
        let (spec, ok) = try_as<&ast::ValueSpec>(parent)
        if ok and spec.type != nil {
            if slices::contains(spec.values, expr) {
                let typ = info.type_of(spec.type)
                return (true, typ == nil or types::is_interface(typ), false)
            }
        }
    }
    {
        let (ix, ok) = try_as<&ast::IndexExpr>(parent)
        if ok {
            if ix.index == expr {
                let typ = info.type_of(ix.x)
                if typ == nil {
                    return (true, true, false)
                }
                let (mutable m, _) = try_as<&types::Map>(typeparams::core_type(typ))
                return (true, m == nil or types::is_interface(m.key()), false)
            }
        }
    }
    {
        let (kv, ok) = try_as<&ast::KeyValueExpr>(parent)
        if ok {
            let mutable under: types::Type = nil
            if remaining.length() > 0 {
                {
                    let (complit, ok) = try_as<&ast::CompositeLit>(remaining[remaining.length() - 1])
                    if ok {
                        {
                            let typ = info.type_of(complit)
                            if typ != nil {
                                under = typesinternal::unpointer(typeparams::core_type(typ))
                            }
                        }
                    }
                }
            }
            if kv.key == expr {
                let (mutable m, _) = try_as<&types::Map>(under)
                return (true, m == nil or types::is_interface(m.key()), false)
            }
            if kv.value == expr {
                when under is {
                    interface { function elem() -> types::Type } as under => {
                        return (true, types::is_interface(under.elem()), false)
                    }
                    &types::Struct as under => {
                        {
                            let (id, _) = try_as<&ast::Ident>(kv.key)
                            if id != nil {
                                for field in under.fields() {
                                    if info.uses[id] == field {
                                        return (true, types::is_interface(field.object.type()), false)
                                    }
                                }
                            }
                        }
                    }
                    _ => {
                        return (true, true, false)
                    }
                }
            }
        }
    }
    {
        let (lit, ok) = try_as<&ast::CompositeLit>(parent)
        if ok {
            for (i, v) in lit.elts {
                if v == expr {
                    let typ = info.type_of(lit)
                    if typ == nil {
                        return (true, true, false)
                    }
                    let under = typesinternal::unpointer(typeparams::core_type(typ))
                    when under is {
                        interface { function elem() -> types::Type } as under => {
                            return (true, types::is_interface(under.elem()), false)
                        }
                        &types::Struct as under => {
                            if i < under.num_fields() {
                                return (true, types::is_interface(under.field(i).object.type()), false)
                            }
                        }
                    }
                    return (true, true, false)
                }
            }
        }
    }
    {
        let (send, ok) = try_as<&ast::SendStmt>(parent)
        if ok {
            if send.value == expr {
                let typ = info.type_of(send.chan)
                if typ == nil {
                    return (true, true, false)
                }
                let (mutable ch, _) = try_as<&types::Chan>(typeparams::core_type(typ))
                return (true, ch == nil or types::is_interface(ch.elem()), false)
            }
        }
    }
    {
        let (call, ok) = try_as<&ast::CallExpr>(parent)
        if ok {
            {
                let (_, ok) = is_conversion(info, call)
                if ok {
                    return (false, false, false)
                }
            }
            for (i, arg) in call.args {
                if arg == expr {
                    let typ = info.type_of(call.fun)
                    if typ == nil {
                        return (true, true, false)
                    }
                    let (sig, _) = try_as<&types::Signature>(typeparams::core_type(typ))
                    if sig != nil {
                        let param_type = param_type_at_index(sig, call, i)
                        let iface_assign = param_type == nil or types::is_interface(param_type)
                        let mutable affects_inference = false
                        when typeutil::callee(info, call) is {
                            &types::Builtin as callee => {
                                when callee.object.name() is {
                                    "new" | "complex" | "real" | "imag" | "min" | "max" => {
                                        affects_inference = true
                                    }
                                }
                            }
                            &types::Func as callee => {
                                {
                                    let mutable sig2 = callee.signature()
                                    if sig2.recv() == nil {
                                        let origin_param_type = param_type_at_index(sig2, call, i)
                                        affects_inference = origin_param_type == nil or (&typeparams::Free {}).has(origin_param_type)
                                    }
                                }
                            }
                        }
                        return (true, iface_assign, affects_inference)
                    }
                }
            }
        }
    }
    return (false, false, false)
}

// param_type_at_index returns the effective parameter type at the given argument
// index in call, if valid.
function param_type_at_index(mutable sig: &types::Signature, call: &ast::CallExpr, index: integer) -> types::Type {
    {
        let plen = sig.params().len()
        if sig.variadic() and index >= plen - 1 and not call.ellipsis.is_valid() {
            {
                let (mutable s, ok) = try_as<&types::Slice>(sig.params().at(plen - 1).object.type())
                if ok {
                    return s.elem()
                }
            }
        } else if index < plen {
            return sig.params().at(index).object.type()
        }
    }
    return nil
}

// expr_context returns the innermost parent->child expression nodes for the
// given outer-to-inner stack, after stripping parentheses, along with the
// remaining stack up to the parent node.
// If no such context exists, returns (nil, nil, nil).
function expr_context(stack: [ast::Node]) -> ([ast::Node], ast::Node, ast::Expr) {
    let mutable parent: ast::Node = nil
    let mutable expr: ast::Expr = nil
    (expr, _) = try_as<ast::Expr>(stack[stack.length() - 1])
    if expr == nil {
        return (nil, nil, nil)
    }
    let mutable i = stack.length() - 2
    while i >= 0 {
        {
            let (pexpr, ok) = try_as<&ast::ParenExpr>(stack[i])
            if ok {
                expr = pexpr
            } else {
                parent = stack[i]
                break
            }
        }
        i -= 1
    }
    if parent == nil {
        return (nil, nil, nil)
    }
    return (stack[..<i], parent, expr)
}

// is_selection_operand reports whether the innermost node of stack is operand
// (x) of a selection x.f.
function is_selection_operand(stack: [ast::Node]) -> boolean {
    let (_, parent, expr) = expr_context(stack)
    if parent == nil {
        return false
    }
    let (sel, ok) = try_as<&ast::SelectorExpr>(parent)
    return ok and sel.x == expr
}

// A shadowMap records information about shadowing at any of the parameter's
// references within the callee decl.
// For each name shadowed at a reference to the parameter within the callee
// body, shadow map records the 1-based index of the callee decl parameter
// causing the shadowing, or -1, if the shadowing is not due to a callee decl.
// A value of zero (or missing) indicates no shadowing. By convention,
// self-shadowing is excluded from the map.
// For example, in the following callee
// func f(a, b int) int {
// c := 2 + b
// return a + c
// }
// the shadow map of a is {b: 2, c: -1}, because b is shadowed by the 2nd
// parameter. The shadow map of b is {a: 1}, because c is not shadowed at the
// use of b.
type ShadowMap = {string: integer}

// ShadowMap.add returns the `ShadowMap` augmented by the set of names
// locally shadowed at the location of the reference in the callee
// (identified by the stack). The name of the reference itself is
// excluded.
// These shadowed names may not be used in a replacement expression
// for the reference.
function (mutable s: ShadowMap).add(info: &types::Info, param_indexes: {types::Object: integer}, exclude: string, stack: [ast::Node]) -> ShadowMap {
    for n in stack {
        {
            let mutable scope = scope_for(info, n)
            if scope != nil {
                for name in scope.names() {
                    if name != exclude {
                        if s == nil {
                            s = ShadowMap::new()
                        }
                        let obj = scope.lookup(name)
                        {
                            let (idx, ok) = param_indexes[obj]
                            if ok {
                                s[name] = idx + 1
                            } else {
                                s[name] = -1
                            }
                        }
                    }
                }
            }
        }
    }
    return s
}

// field_objs returns a map of each types.Object defined by the given signature
// to its index in the parameter list. Parameters with missing or blank name
// are skipped.
function field_objs(mutable sig: &types::Signature) -> {types::Object: integer} {
    let mutable m = ({types::Object: integer})::new()
    for i in 0..<sig.params().len() {
        {
            let mutable p = sig.params().at(i)
            if p.object.name() != "" and p.object.name() != "_" {
                m[p] = i
            }
        }
    }
    return m
}

function is_field(obj: types::Object) -> boolean {
    {
        let (mutable v, ok) = try_as<&types::Var>(obj)
        if ok and v.is_field() {
            return true
        }
    }
    return false
}

function is_method(obj: types::Object) -> boolean {
    {
        let (mutable f, ok) = try_as<&types::Func>(obj)
        if ok and (assert_as<&types::Signature>(f.object.type())).recv() != nil {
            return true
        }
    }
    return false
}

export function (callee: &Callee).gob_encode() -> ([byte], Error) {
    let mutable out = bytes::Buffer {}
    {
        let err = gob::new_encoder(&out).encode(callee.impl)
        if err != nil {
            return (nil, err)
        }
    }
    return (out.bytes(), nil)
}

export function (mutable callee: &Callee).gob_decode(data: [byte]) -> Error {
    return gob::new_decoder(bytes::new_reader(data)).decode(&callee.impl)
}
