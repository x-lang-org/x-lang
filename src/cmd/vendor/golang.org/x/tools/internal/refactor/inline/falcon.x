// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/inline/falcon.go
module inline

import fmt
import go.ast
import go.constant
import go.format
import go.token
import go.types
import strconv
import strings
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/typeparams"

// FalconResult is the result of the analysis of the callee.
struct FalconResult {
    export types: [FalconType],
    export constraints: [string],
}

// A falconType specifies the name and underlying type of a synthetic
// defined type for use in falcon constraints.
// Unique types from callee code are bijectively mapped onto falcon
// types so that constraints are independent of callee type
// information but preserve type equivalence classes.
// Fresh names are deliberately obscure to avoid shadowing even if a
// callee parameter has a name like "int" or "any".
struct FalconType {
    export name: string,
    export kind: types::BasicKind,
}

// falcon identifies "fallible constant" expressions, which are
// expressions that may fail to compile if one or more of their
// operands is changed from non-constant to constant.
// Consider:
// func sub(s string, i, j int) string { return s[i:j] }
// If parameters are replaced by constants, the compiler is
// required to perform these additional checks:
// - if i is constant, 0 <= i.
// - if s and i are constant, i <= s.length().
// - ditto for j.
// - if i and j are constant, i <= j.
// s[i:j] is thus a "fallible constant" expression dependent on {s, i,
// j}. Each falcon creates a set of conditional constraints across one
// or more parameter variables.
// - When inlining a call such as sub("abc", -1, 2), the parameter i
// cannot be eliminated by substitution as its argument value is
// negative.
// - When inlining sub("", 2, 1), all three parameters cannot be
// simultaneously eliminated by substitution without violating i
// <= s.length() and j <= s.length(), but the parameters i and j could be
// safely eliminated without s.
// Parameters that cannot be eliminated must remain non-constant,
// either in the form of a binding declaration:
// { var i int = -1; return "abc"[i:2] }
// or a parameter of a literalization:
// func (i int) string { return "abc"[i:2] }(-1)
// These example expressions are obviously doomed to fail at run
// time, but in realistic cases such expressions are dominated by
// appropriate conditions that make them reachable only when safe:
// if 0 <= i && i <= j && j <= s.length() { _ = s[i:j] }
// (In principle a more sophisticated inliner could entirely eliminate
// such unreachable blocks based on the condition being always-false
// for the given parameter substitution, but this is tricky to do safely
// because the type-checker considers only a single configuration.
// Consider: if runtime.GOOS == "linux" { ... }.)
// We believe this is an exhaustive list of "fallible constant" operations:
// - switch z { case x: case y } 	// duplicate case values
// - s[i], s[i:j], s[i:j:k]		// index out of bounds (0 <= i <= j <= k <= s.length())
// - T{x: 0}				// index out of bounds, duplicate index
// - x/y, x%y, x/=y, x%=y		// integer division by zero; minint/-1 overflow
// - x+y, x-y, x*y			// arithmetic overflow
// - x<<y				// shift out of range
// - -x				// negation of minint
// - T(x)				// value out of range
// The fundamental reason for this elaborate algorithm is that the
// "separate analysis" of callee and caller, as required when running
// in an environment such as unitchecker, means that there is no way
// for us to simply invoke the type checker on the combination of
// caller and callee code, as by the time we analyze the caller, we no
// longer have access to type information for the callee (and, in
// particular, any of its direct dependencies that are not direct
// dependencies of the caller). So, in effect, we are forced to map
// the problem in a neutral (callee-type-independent) constraint
// system that can be verified later.
function falcon(logf: (string, [any]) -> unit, fset: &token::FileSet, params: {&types::Var: &ParamInfo}, info: &types::Info, decl: &ast::FuncDecl) -> FalconResult {
    let mutable st = &FalconState { logf: logf, fset: fset, params: params, info: info, decl: decl }
    st.int = st.typename(types::typ[types::INT])
    st.any = "interface{}"
    for (obj, info) in st.params {
        if is_basic(obj.type(), types::IS_CONST_TYPE) {
            info.falcon_type = st.typename(obj.type())
        }
    }
    st.stmt(st.decl.body)
    return st.result
}

struct FalconState {
    logf: (string, [any]) -> unit,
    fset: &token::FileSet,
    params: {&types::Var: &ParamInfo},
    info: &types::Info,
    decl: &ast::FuncDecl,
    int: string,
    any: string,
    typenames: typeutil::Map,
    result: FalconResult,
}

// FalconState.typename returns the name in the falcon constraint system
// of a given string/number/bool type t. Falcon types are
// specified directly in go/types data structures rather than
// by name, avoiding potential shadowing conflicts with
// confusing parameter names such as "int".
// Also, each distinct type (as determined by types.Identical)
// is mapped to a fresh type in the falcon system so that we
// can map the types in the callee code into a neutral form
// that does not depend on imports, allowing us to detect
// potential conflicts such as
// map[any]{T1(1): 0, T2(1): 0}
// where T1=T2.
function (mutable st: &FalconState).typename(t: types::Type) -> string {
    let (mutable name, ok) = try_as<string>(st.typenames.at(t))
    if not ok {
        let mutable basic = assert_as<&types::Basic>(t.underlying())
        name = fmt::sprintf("%s۰%d", basic, st.typenames.len())
        st.typenames.set(t, name)
        st.logf("falcon: emit type %s %s // %q", name, basic, t)
        st.result.types = st.result.types.appending(FalconType { name: name, kind: basic.kind() })
    }
    return name
}

// FalconState.emit emits a Go expression that must have a legal type.
// In effect, we let the go/types constant folding algorithm
// do most of the heavy lifting (though it may be hard to
// believe from the complexity of this algorithm!).
function (mutable st: &FalconState).emit(constraint: ast::Expr) {
    let mutable out = strings::Builder {}
    {
        let err = format::node(&out, st.fset, constraint)
        if err != nil {
            panic(err)
        }
    }
    let syntax = out.string()
    st.logf("falcon: emit constraint %s", syntax)
    st.result.constraints = st.result.constraints.appending(syntax)
}

// FalconState.emit_non_negative emits an []T{}[index] constraint,
// which ensures index is non-negative if constant.
function (mutable st: &FalconState).emit_non_negative(index: ast::Expr) {
    st.emit(&ast::IndexExpr { x: &ast::CompositeLit { type: &ast::ArrayType { elt: make_ident(st.int) } }, index: index })
}

// FalconState.emit_monotonic emits an []T{}[i:j] constraint,
// which ensures i <= j if both are constant.
function (mutable st: &FalconState).emit_monotonic(i: ast::Expr, j: ast::Expr) {
    st.emit(&ast::SliceExpr { x: &ast::CompositeLit { type: &ast::ArrayType { elt: make_ident(st.int) } }, low: i, high: j })
}

// FalconState.emit_unique emits a T{elem1: 0, ... elemN: 0} constraint,
// which ensures that all constant elems are unique.
// T may be a map, slice, or array depending
// on the desired check semantics.
function (mutable st: &FalconState).emit_unique(typ: ast::Expr, elems: [ast::Expr]) {
    if elems.length() > 1 {
        let mutable elts: [ast::Expr] = nil
        for elem in elems {
            elts = elts.appending(&ast::KeyValueExpr { key: elem, value: make_int_lit(0) })
        }
        st.emit(&ast::CompositeLit { type: typ, elts: elts })
    }
}

function (mutable st: &FalconState).stmt(s: ast::Stmt) {
    ast::inspect(s, function(n: ast::Node) -> boolean {
        when n is {
            ast::Expr as n => {
                _ = st.expr(n)
                return false
            }
            &ast::AssignStmt as n => {
                when n.tok is {
                    token::QUO_ASSIGN | token::REM_ASSIGN => {
                        _ = st.expr(n.lhs[0])
                        let k_y = st.expr(n.rhs[0])
                        {
                            let (k_y, ok) = try_as<ast::Expr>(k_y)
                            if ok {
                                let mutable op = token::QUO
                                if n.tok == token::REM_ASSIGN {
                                    op = token::REM
                                }
                                st.emit(&ast::BinaryExpr { op: op, x: make_int_lit(1), y: k_y })
                            }
                        }
                        return false
                    }
                }
            }
            &ast::SwitchStmt as n => {
                if n.init != nil {
                    st.stmt(n.init)
                }
                let t_bool = types::typ[types::BOOL] as types::Type
                let mutable tag_type = t_bool
                if n.tag != nil {
                    st.expr(n.tag)
                    tag_type = st.info.type_of(n.tag)
                }
                let mutable unique: [ast::Expr] = nil
                for clause in n.body.list {
                    let clause = assert_as<&ast::CaseClause>(clause)
                    for caseval in clause.list {
                        {
                            let k = st.expr(caseval)
                            if k != nil {
                                unique = unique.appending(st.to_expr(k))
                            }
                        }
                    }
                    for stmt in clause.body {
                        st.stmt(stmt)
                    }
                }
                if unique != nil and not types::identical(tag_type.underlying(), t_bool) {
                    let mutable tname = st.any
                    if not types::is_interface(tag_type) {
                        tname = st.typename(tag_type)
                    }
                    let t = &ast::MapType { key: make_ident(tname), value: make_ident(st.int) }
                    st.emit_unique(t, unique)
                }
            }
        }
        return true
    })
}

// FalconState.field_types visits the .Type of each field in the list.
function (mutable st: &FalconState).field_types(fields: &ast::FieldList) {
    if fields != nil {
        for field in fields.list {
            _ = st.expr(field.type)
        }
    }
}

// FalconState.expr visits the expression (or type) and returns a
// non-nil result if the expression is constant or would
// become constant if all suitable function parameters were
// redeclared as constants.
// If the expression is constant, st.expr returns its type
// and value (types.TypeAndValue). If the expression would
// become constant, st.expr returns an ast.Expr tree whose
// leaves are literals and parameter references, and whose
// interior nodes are operations that may become constant,
// such as -x, x+y, f(x), and T(x). We call these would-be
// constant expressions "fallible constants", since they may
// fail to type-check for some values of x, i, and j. (We
// refer to the non-nil cases collectively as "maybe
// constant", and the nil case as "definitely non-constant".)
// As a side effect, st.expr emits constraints for each
// fallible constant expression; this is its main purpose.
// Consequently, st.expr must visit the entire subtree so
// that all necessary constraints are emitted. It may not
// short-circuit the traversal when it encounters a constant
// subexpression as constants may contain arbitrary other
// syntax that may impose constraints. Consider (as always)
// this contrived but legal example of a type parameter (!)
// that contains statement syntax:
// func f[T [unsafe.Sizeof(func() { stmts })]int]()
// There is no need to emit constraints for (e.g.) s[i] when s
// and i are already constants, because we know the expression
// is sound, but it is sometimes easier to emit these
// redundant constraints than to avoid them.
function (mutable st: &FalconState).expr(e: ast::Expr) -> any {
    let mutable res: any = nil
    let tv = st.info.types[e]
    if tv.value != nil {
        defer function() {
            res = tv
        }()
    }
    when e is {
        &ast::Ident as e => {
            {
                let (mutable v, ok) = try_as<&types::Var>(st.info.uses[e])
                if ok {
                    {
                        let (_, ok) = st.params[v]
                        if ok and is_basic(v.type(), types::IS_CONST_TYPE) {
                            return e
                        }
                    }
                }
            }
        }
        &ast::BasicLit => {
        }
        &ast::ParenExpr as e => {
            return st.expr(e.x)
        }
        &ast::FuncLit as e => {
            _ = st.expr(e.type)
            st.stmt(e.body)
        }
        &ast::CompositeLit as e => {
            if e.type != nil {
                _ = st.expr(e.type)
            }
            let t = types::unalias(typeparams::deref(tv.type))
            let ct = typeparams::core_type(t)
            let mutable map_keys: [ast::Expr] = nil
            for elt in e.elts {
                {
                    let (kv, ok) = try_as<&ast::KeyValueExpr>(elt)
                    if ok {
                        if is<&types::Map>(ct) {
                            {
                                let k = st.expr(kv.key)
                                if k != nil {
                                    map_keys = map_keys.appending(st.to_expr(k))
                                }
                            }
                        }
                        _ = st.expr(kv.value)
                    } else {
                        _ = st.expr(elt)
                    }
                }
            }
            if map_keys.length() > 0 {
                let mutable t = assert_as<&types::Map>(ct)
                let mutable typ: ast::Expr = nil
                if types::is_interface(t.key()) {
                    typ = &ast::MapType { key: make_ident(st.any), value: make_ident(st.int) }
                } else {
                    typ = &ast::MapType { key: make_ident(st.typename(t.key())), value: make_ident(st.int) }
                }
                st.emit_unique(typ, map_keys)
            }
        }
        &ast::SelectorExpr as e => {
            _ = st.expr(e.x)
            _ = st.expr(e.sel)
        }
        &ast::IndexExpr as e => {
            if tv.is_type() {
                _ = st.expr(e.x)
                _ = st.expr(e.index)
            } else {
                let k_x = st.expr(e.x)
                let k_i = st.expr(e.index)
                if k_i != nil and not is<&types::Map>(st.info.type_of(e.x).underlying()) {
                    {
                        let (k_i, ok) = try_as<ast::Expr>(k_i)
                        if ok {
                            st.emit_non_negative(k_i)
                        }
                    }
                    let mutable x: ast::Expr = nil
                    if k_x != nil {
                        x = st.to_expr(k_x)
                    } else {
                        {
                            let (mutable arr, ok) = try_as<&types::Array>(typeparams::core_type(typeparams::deref(st.info.type_of(e.x))))
                            if ok {
                                x = &ast::CompositeLit { type: &ast::ArrayType { len: make_int_lit(arr.len()), elt: make_ident(st.int) } }
                            }
                        }
                    }
                    if x != nil {
                        st.emit(&ast::IndexExpr { x: x, index: st.to_expr(k_i) })
                    }
                }
            }
        }
        &ast::SliceExpr as e => {
            let k_x = st.expr(e.x)
            let mutable k_low: any = nil
            let mutable k_high: any = nil
            let mutable k_max: any = nil
            if e.low != nil {
                k_low = st.expr(e.low)
                if k_low != nil {
                    {
                        let (k_low, ok) = try_as<ast::Expr>(k_low)
                        if ok {
                            st.emit_non_negative(k_low)
                        }
                    }
                }
            }
            if e.high != nil {
                k_high = st.expr(e.high)
                if k_high != nil {
                    {
                        let (k_high, ok) = try_as<ast::Expr>(k_high)
                        if ok {
                            st.emit_non_negative(k_high)
                        }
                    }
                    if k_low != nil {
                        st.emit_monotonic(st.to_expr(k_low), st.to_expr(k_high))
                    }
                }
            }
            if e.max != nil {
                k_max = st.expr(e.max)
                if k_max != nil {
                    {
                        let (k_max, ok) = try_as<ast::Expr>(k_max)
                        if ok {
                            st.emit_non_negative(k_max)
                        }
                    }
                    if k_high != nil {
                        st.emit_monotonic(st.to_expr(k_high), st.to_expr(k_max))
                    }
                }
            }
            let mutable x: ast::Expr = nil
            if k_x != nil {
                x = st.to_expr(k_x)
            } else {
                {
                    let (mutable arr, ok) = try_as<&types::Array>(typeparams::core_type(typeparams::deref(st.info.type_of(e.x))))
                    if ok {
                        x = &ast::CompositeLit { type: &ast::ArrayType { len: make_int_lit(arr.len()), elt: make_ident(st.int) } }
                    }
                }
            }
            if x != nil {
                let mutable high = st.to_expr(k_high)
                let max = st.to_expr(k_max)
                if high == nil {
                    high = max
                }
                st.emit(&ast::SliceExpr { x: x, low: st.to_expr(k_low), high: high, max: max })
            }
        }
        &ast::TypeAssertExpr as e => {
            _ = st.expr(e.x)
            if e.type != nil {
                _ = st.expr(e.type)
            }
        }
        &ast::CallExpr as e => {
            _ = st.expr(e.fun)
            {
                let (tv, ok) = st.info.types[e.fun]
                if ok and tv.is_type() {
                    let k_x = st.expr(e.args[0])
                    if k_x != nil and is_basic(tv.type, types::IS_CONST_TYPE) {
                        let conv = convert(make_ident(st.typename(tv.type)), st.to_expr(k_x))
                        if is<ast::Expr>(k_x) {
                            st.emit(conv)
                        }
                        return conv
                    }
                    return nil
                }
            }
            let mutable all = true
            let mutable k_args = ([ast::Expr])::with_length(e.args.length())
            for (i, arg) in e.args {
                {
                    let k_arg = st.expr(arg)
                    if k_arg != nil {
                        k_args[i] = st.to_expr(k_arg)
                    } else {
                        all = false
                    }
                }
            }
            {
                let (id, ok) = try_as<&ast::Ident>(e.fun)
                if ok and all and tv.value == nil {
                    {
                        let (mutable builtin, ok) = try_as<&types::Builtin>(st.info.uses[id])
                        if ok {
                            when builtin.name() is {
                                "len" | "imag" | "real" | "complex" | "min" | "max" => {
                                    return &ast::CallExpr { fun: id, args: k_args, ellipsis: e.ellipsis }
                                }
                            }
                        }
                    }
                }
            }
        }
        &ast::StarExpr as e => {
            _ = st.expr(e.x)
        }
        &ast::UnaryExpr as e => {
            let k_x = st.expr(e.x)
            if k_x != nil and not is<types::TypeAndValue>(k_x) {
                if e.op == token::SUB {
                    st.emit(&ast::UnaryExpr { op: e.op, x: st.to_expr(k_x) })
                }
                return &ast::UnaryExpr { op: e.op, x: st.to_expr(k_x) }
            }
        }
        &ast::BinaryExpr as e => {
            let mutable k_x = st.expr(e.x)
            let k_y = st.expr(e.y)
            when e.op is {
                token::QUO | token::REM => {
                    if k_y != nil {
                        if k_x == nil {
                            k_x = make_int_lit(1)
                        }
                        st.emit(&ast::BinaryExpr { op: e.op, x: st.to_expr(k_x), y: st.to_expr(k_y) })
                    }
                }
                token::ADD | token::SUB | token::MUL => {
                    if k_x != nil and k_y != nil {
                        st.emit(&ast::BinaryExpr { op: e.op, x: st.to_expr(k_x), y: st.to_expr(k_y) })
                    }
                }
                token::SHL | token::SHR => {
                    if k_x != nil or k_y != nil {
                        let mutable x = st.to_expr(k_x)
                        if x == nil {
                            x = make_int_lit(1)
                        }
                        let mutable y = st.to_expr(k_y)
                        if y == nil {
                            y = make_int_lit(0)
                        }
                        st.emit(&ast::BinaryExpr { op: e.op, x: x, y: y })
                    }
                }
                token::LSS | token::GTR | token::EQL | token::NEQ | token::LEQ | token::GEQ => {
                }
            }
            if k_x != nil and k_y != nil {
                return &ast::BinaryExpr { op: e.op, x: st.to_expr(k_x), y: st.to_expr(k_y) }
            }
        }
        &ast::IndexListExpr as e => {
            _ = st.expr(e.x)
            for expr in e.indices {
                _ = st.expr(expr)
            }
        }
        &ast::Ellipsis as e => {
            if e.elt != nil {
                _ = st.expr(e.elt)
            }
        }
        &ast::ArrayType as e => {
            if e.len != nil {
                _ = st.expr(e.len)
            }
            _ = st.expr(e.elt)
        }
        &ast::StructType as e => {
            st.field_types(e.fields)
        }
        &ast::FuncType as e => {
            st.field_types(e.type_params)
            st.field_types(e.params)
            st.field_types(e.results)
        }
        &ast::InterfaceType as e => {
            st.field_types(e.methods)
        }
        &ast::MapType as e => {
            _ = st.expr(e.key)
            _ = st.expr(e.value)
        }
        &ast::ChanType as e => {
            _ = st.expr(e.value)
        }
    }
    return res
}

// FalconState.to_expr converts the result of visitExpr to a falcon expression.
// (We don't do this in visitExpr as we first need to discriminate
// constants from maybe-constants.)
function (mutable st: &FalconState).to_expr(x: any) -> ast::Expr {
    {
        let x = x
        when x is {
            nil => {
                return nil
            }
            types::TypeAndValue as x => {
                let mutable lit = make_literal(x.value)
                if not is_basic(x.type, types::IS_UNTYPED) {
                    lit = &ast::CallExpr { fun: make_ident(st.typename(x.type)), args: [lit] }
                }
                return lit
            }
            ast::Expr as x => {
                return x
            }
            _ => {
                panic(x)
            }
        }
    }
}

function make_literal(v: constant::Value) -> ast::Expr {
    when v.kind() is {
        constant::BOOL => {
            let mutable op = token::EQL
            if not constant::bool_val(v) {
                op = token::NEQ
            }
            return &ast::BinaryExpr { op: op, x: make_int_lit(0), y: make_int_lit(0) }
        }
        constant::STRING => {
            return &ast::BasicLit { kind: token::STRING, value: v.exact_string() }
        }
        constant::INT => {
            return &ast::BasicLit { kind: token::INT, value: v.exact_string() }
        }
        constant::FLOAT => {
            return &ast::BasicLit { kind: token::FLOAT, value: v.exact_string() }
        }
        constant::COMPLEX => {
            let mutable y = make_literal(constant::imag(v))
            (assert_as<&ast::BasicLit>(y)).value += "i"
            {
                let re = constant::real(v)
                if not consteq(re, k_zero_int) {
                    y = &ast::BinaryExpr { op: token::ADD, x: make_literal(re), y: y }
                }
            }
            return y
        }
        _ => {
            panic(v.kind())
        }
    }
}

function make_int_lit(x: int64) -> &ast::BasicLit {
    return &ast::BasicLit { kind: token::INT, value: strconv::format_int(x, 10) }
}

function is_basic(t: types::Type, info: types::BasicInfo) -> boolean {
    let (mutable basic, ok) = try_as<&types::Basic>(t.underlying())
    return ok and basic.info() & info != 0
}
