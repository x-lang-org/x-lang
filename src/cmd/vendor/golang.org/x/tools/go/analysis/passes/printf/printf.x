// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/printf/printf.go
module printf

import embed as _
import fmt
import go.ast
import go.constant
import go.token
import go.types
import reflect
import regexp
import sort
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/fmtstr"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"
import "golang.org/x/tools/refactor/satisfy"

function init() {
    analyzer.flags.var(is_print, "funcs", "comma-separated list of print function names to check")
}

//go:embed doc.go
let mutable doc: string = ""

export let mutable analyzer = &analysis::Analyzer {
    name: "printf",
    doc: analyzerutil::must_extract_doc(doc, "printf"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/printf",
    requires: [inspect::analyzer],
    run: run,
    result_type: reflect::type_for<&Result>(),
    fact_types: [&IsWrapper {}],
}

// Kind is a kind of fmt function behavior.
export type Kind = integer

export const KIND_NONE: Kind = 0

export const KIND_PRINT: Kind = 1

export const KIND_PRINTF: Kind = 2

export const KIND_ERRORF: Kind = 3

export function (kind: Kind).string() -> string {
    when kind is {
        KIND_PRINT => {
            return "print"
        }
        KIND_PRINTF => {
            return "printf"
        }
        KIND_ERRORF => {
            return "errorf"
        }
    }
    return "(none)"
}

// Result is the printf analyzer's result type. Clients may query the result
// to learn whether a function behaves like fmt.Print or fmt.Printf.
export struct Result {
    funcs: {types::Object: Kind},
}

// Result.kind reports whether fn behaves like fmt.Print or fmt.Printf.
export function (r: &Result).kind(mutable fn: &types::Func) -> Kind {
    let (_, mutable ok) = is_print[fn.full_name()]
    if not ok {
        (_, ok) = is_print[strings::to_lower(fn.object.name())]
    }
    if ok {
        if strings::has_suffix(fn.object.name(), "f") {
            return KIND_PRINTF
        } else {
            return KIND_PRINT
        }
    }
    return r.funcs[fn]
}

// IsWrapper is a fact indicating that a function is a print or printf wrapper.
struct IsWrapper {
    export kind: Kind,
}

export function (f: &IsWrapper).a_fact() {
}

export function (f: &IsWrapper).string() -> string {
    when f.kind is {
        KIND_PRINTF => {
            return "printfWrapper"
        }
        KIND_PRINT => {
            return "printWrapper"
        }
        KIND_ERRORF => {
            return "errorfWrapper"
        }
        _ => {
            return "unknownWrapper"
        }
    }
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let res = &Result { funcs: ({types::Object: Kind})::new() }
    find_print_like(pass, res)
    check_calls(pass, res)
    return (res, nil)
}

// A wrapper is a candidate print/printf wrapper function.
// We represent functions generally as types.Object, not *Func, so
// that we can analyze anonymous functions such as
// printf := func(format string, args ...any) {...},
// representing them by the *types.Var symbol for the local variable
// 'printf'.
struct Wrapper {
    obj: types::Object,
    cur_body: inspector::Cursor,
    format: &types::Var,
    args: &types::Var,
    callers: [PrintfCaller],
}

// PrintfCaller is a candidate print{,f} forwarding call from candidate wrapper w.
struct PrintfCaller {
    w: &Wrapper,
    call: &ast::CallExpr,
}

// format_args_params returns the "format string" and "args ...any"
// parameters of a potential print or printf wrapper function.
// (The format is nil in the print-like case.)
function format_args_params(mutable sig: &types::Signature) -> (&types::Var, &types::Var) {
    let mutable format: &types::Var = nil
    let mutable args: &types::Var = nil
    if not sig.variadic() {
        return (nil, nil)
    }
    let mutable params = sig.params()
    let nparams = params.len()
    if nparams >= 2 {
        {
            let mutable p = params.at(nparams - 2)
            if p.object.type() == types::typ[types::STRING] {
                format = p
            }
        }
    }
    args = params.at(nparams - 1)
    let (mutable iface, ok) = try_as<&types::Interface>(types::unalias((assert_as<&types::Slice>(args.object.type())).elem()))
    if not ok or not iface.empty() {
        return (nil, nil)
    }
    return (format, args)
}

// find_print_like scans the entire package to find print or printf-like functions.
// When it returns, all such functions have been identified.
function find_print_like(pass: &analysis::Pass, res: &Result) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable info = pass.types_info
    let mutable wrappers: [&Wrapper] = nil
    let mutable by_obj = ({types::Object: &Wrapper})::new()
    for cur in inspect.root().preorder(nil as &ast::FuncDecl, nil as &ast::FuncLit, nil as &ast::InterfaceType) {
        let add_wrapper = function(obj: types::Object, sig: &types::Signature, cur_body: inspector::Cursor) -> &Wrapper {
            let (format, args) = format_args_params(sig)
            if args != nil {
                let w = &Wrapper { obj: obj, cur_body: cur_body, format: format, args: args }
                by_obj[w.obj] = w
                wrappers = wrappers.appending(w)
                return w
            }
            return nil
        }
        when cur.node() is {
            &ast::FuncDecl as f => {
                if f.body != nil {
                    let mutable fn = assert_as<&types::Func>(info.defs[f.name])
                    add_wrapper(fn, fn.signature(), cur.child_at(edge::FUNC_DECL_BODY, -1))
                }
            }
            &ast::FuncLit as f => {
                let mutable lhs: ast::Expr = nil
                {
                    let (ek, idx) = cur.parent_edge()
                    when ek is {
                        edge::VALUE_SPEC_VALUES => {
                            let cur_name = cur.parent().child_at(edge::VALUE_SPEC_NAMES, idx)
                            lhs = assert_as<&ast::Ident>(cur_name.node())
                        }
                        edge::ASSIGN_STMT_RHS => {
                            let cur_lhs = cur.parent().child_at(edge::ASSIGN_STMT_LHS, idx)
                            lhs = assert_as<ast::Expr>(cur_lhs.node())
                        }
                    }
                }
                let mutable v: &types::Var = nil
                when lhs is {
                    &ast::Ident as lhs => {
                        (v, _) = try_as<&types::Var>(info.object_of(lhs))
                    }
                    &ast::SelectorExpr as lhs => {
                        {
                            let (mutable sel, ok) = info.selections[lhs]
                            if ok {
                                v = assert_as<&types::Var>(sel.obj())
                            } else {
                                v = assert_as<&types::Var>(info.uses[lhs.sel])
                            }
                        }
                    }
                }
                if v != nil {
                    let sig = assert_as<&types::Signature>(info.type_of(f))
                    let cur_body = cur.child_at(edge::FUNC_LIT_BODY, -1)
                    add_wrapper(v, sig, cur_body)
                }
            }
            &ast::InterfaceType as f => {
                if analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(cur), versions::GO1_26) {
                    for imeth in (assert_as<&types::Interface>(info.type_of(f))).methods() {
                        add_wrapper(imeth, imeth.signature(), inspector::Cursor {})
                    }
                }
            }
        }
    }
    let impls = method_implementations(pass)
    let do_call = function(w: &Wrapper, callee: types::Object, call: &ast::CallExpr) {
        {
            let (mutable w2, ok) = by_obj[callee]
            if ok {
                w2.callers = w2.callers.appending(PrintfCaller { w: w, call: call })
            }
        }
        let kind = call_kind(pass, callee, res)
        if kind != KIND_NONE {
            propagate(pass, w, call, kind, res)
        }
    }
    for w in wrappers {
        if not w.cur_body.valid() {
            for impl in impls[assert_as<&types::Func>(w.obj)].keys() {
                do_call(w, impl, nil)
            }
            continue
        }
        label 'scan:
        for cur in w.cur_body.preorder(nil as &ast::AssignStmt, nil as &ast::UnaryExpr, nil as &ast::CallExpr) {
            when cur.node() is {
                &ast::AssignStmt as n => {
                    for lhs in n.lhs {
                        if (w.format != nil and match(info, lhs, w.format)) or match(info, lhs, w.args) {
                            break 'scan
                        }
                    }
                }
                &ast::UnaryExpr as n => {
                    if n.op == token::AND and ((w.format != nil and match(info, n.x, w.format)) or match(info, n.x, w.args)) {
                        break 'scan
                    }
                }
                &ast::CallExpr as n => {
                    if n.args.length() > 0 and match(info, n.args[n.args.length() - 1], w.args) {
                        {
                            let callee = typeutil::callee(pass.types_info, n)
                            if callee != nil {
                                do_call(w, callee, n)
                            }
                        }
                    }
                }
            }
        }
    }
}

// method_implementations returns the mapping from interface methods
// declared in this package to their corresponding implementing
// methods (which may also be interface methods), according to the set
// of assignments to interface types that appear within this package.
function method_implementations(pass: &analysis::Pass) -> {&types::Func: {&types::Func: boolean}} {
    let mutable impls = ({&types::Func: {&types::Func: boolean}})::new()
    let mutable f = satisfy::Finder {}
    f.find(pass.types_info, pass.files)
    for assign in f.result.keys() {
        for imeth in (assert_as<&types::Interface>(assign.lhs.underlying())).methods() {
            if imeth.pkg() != pass.pkg {
                continue
            }
            {
                let (_, args) = format_args_params(imeth.signature())
                if args == nil {
                    continue
                }
            }
            let (impl, _, _) = types::lookup_field_or_method(assign.rhs, false, pass.pkg, imeth.object.name())
            let (mutable set, ok) = impls[imeth]
            if not ok {
                set = ({&types::Func: boolean})::new()
                impls[imeth] = set
            }
            set[assert_as<&types::Func>(impl)] = true
        }
    }
    return impls
}

function match(mutable info: &types::Info, arg: ast::Expr, param: &types::Var) -> boolean {
    let (id, ok) = try_as<&ast::Ident>(arg)
    return ok and info.object_of(id) == param
}

// propagate propagates changes in wrapper (non-None) kind information backwards
// through the wrapper.callers graph of well-formed forwarding calls.
function propagate(pass: &analysis::Pass, w: &Wrapper, call: &ast::CallExpr, kind: Kind, mutable res: &Result) {
    if call != nil and not check_forward(pass, w, call, kind) {
        return
    }
    if res.funcs[w.obj] != kind {
        res.funcs[w.obj] = kind
        if w.obj.pkg() == pass.pkg {
            pass.export_object_fact(origin(w.obj), &IsWrapper { kind: kind })
        }
        for caller in w.callers {
            propagate(pass, caller.w, caller.call, kind, res)
        }
    }
}

// check_forward checks whether a call from wrapper w is a well-formed
// forwarding call of the specified (non-None) kind.
// If not, it reports a diagnostic that the user wrote
// fmt.Printf(format, args) instead of fmt.Printf(format, args...).
function check_forward(mutable pass: &analysis::Pass, w: &Wrapper, call: &ast::CallExpr, kind: Kind) -> boolean {
    when kind is {
        KIND_PRINTF | KIND_ERRORF => {
            if call.args.length() < 2 or not match(pass.types_info, call.args[call.args.length() - 2], w.format) {
                return false
            }
        }
    }
    if not call.ellipsis.is_valid() {
        let (mutable typ, ok) = try_as<&types::Signature>(pass.types_info.types[call.fun].type)
        if not ok {
            return false
        }
        if call.args.length() > typ.params().len() {
            return false
        }
        pass.report_rangef(call, "missing ... in args forwarded to %s-like function", kind)
        return false
    }
    return true
}

function origin(obj: types::Object) -> types::Object {
    when obj is {
        &types::Func as obj => {
            return obj.origin()
        }
        &types::Var as obj => {
            return obj.origin()
        }
    }
    return obj
}

// is_print records the print functions.
// If a key ends in 'f' then it is assumed to be a formatted print.
// Keys are either values returned by (*types.Func).FullName,
// or case-insensitive identifiers such as "errorf".
// The -funcs flag adds to this set.
// The set below includes facts for many important standard library
// functions, even though the analysis is capable of deducing that, for
// example, fmt.Printf forwards to fmt.Fprintf. We avoid relying on the
// driver applying analyzers to standard packages because "go vet" does
// not do so with gccgo, and nor do some other build systems.
let is_print = {
    "fmt.Appendf": true,
    "fmt.Append": true,
    "fmt.Appendln": true,
    "fmt.Errorf": true,
    "fmt.Fprint": true,
    "fmt.Fprintf": true,
    "fmt.Fprintln": true,
    "fmt.Print": true,
    "fmt.Printf": true,
    "fmt.Println": true,
    "fmt.Sprint": true,
    "fmt.Sprintf": true,
    "fmt.Sprintln": true,
    "runtime/trace.Logf": true,
    "log.Print": true,
    "log.Printf": true,
    "log.Println": true,
    "log.Fatal": true,
    "log.Fatalf": true,
    "log.Fatalln": true,
    "log.Panic": true,
    "log.Panicf": true,
    "log.Panicln": true,
    "(*log.Logger).Fatal": true,
    "(*log.Logger).Fatalf": true,
    "(*log.Logger).Fatalln": true,
    "(*log.Logger).Panic": true,
    "(*log.Logger).Panicf": true,
    "(*log.Logger).Panicln": true,
    "(*log.Logger).Print": true,
    "(*log.Logger).Printf": true,
    "(*log.Logger).Println": true,
    "(*testing.common).Error": true,
    "(*testing.common).Errorf": true,
    "(*testing.common).Fatal": true,
    "(*testing.common).Fatalf": true,
    "(*testing.common).Log": true,
    "(*testing.common).Logf": true,
    "(*testing.common).Skip": true,
    "(*testing.common).Skipf": true,
    "(testing.TB).Error": true,
    "(testing.TB).Errorf": true,
    "(testing.TB).Fatal": true,
    "(testing.TB).Fatalf": true,
    "(testing.TB).Log": true,
    "(testing.TB).Logf": true,
    "(testing.TB).Skip": true,
    "(testing.TB).Skipf": true,
}

// format_string_index returns the index of the format string (the last
// non-variadic parameter) within the given printf-like call
// expression, or -1 if unknown.
function format_string_index(pass: &analysis::Pass, call: &ast::CallExpr) -> integer {
    let typ = pass.types_info.types[call.fun].type
    if typ == nil {
        return -1
    }
    let (mutable sig, ok) = try_as<&types::Signature>(typ)
    if not ok {
        return -1
    }
    if not sig.variadic() {
        return -1
    }
    let idx = sig.params().len() - 2
    if idx < 0 {
        return -1
    }
    return idx
}

// string_constant_expr returns expression's string constant value.
// ("", false) is returned if expression isn't a string
// constant.
function string_constant_expr(pass: &analysis::Pass, expr: ast::Expr) -> (string, boolean) {
    let lit = pass.types_info.types[expr].value
    if lit != nil and lit.kind() == constant::STRING {
        return (constant::string_val(lit), true)
    }
    return ("", false)
}

// check_calls triggers the print-specific checks for calls that invoke a print
// function.
function check_calls(pass: &analysis::Pass, res: &Result) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::File, nil as &ast::CallExpr]
    let mutable file_version: string = ""
    inspect.preorder(node_filter, function(n: ast::Node) {
        when n is {
            &ast::File as n => {
                file_version = versions::lang(versions::file_version(pass.types_info, n))
            }
            &ast::CallExpr as n => {
                {
                    let callee = typeutil::callee(pass.types_info, n)
                    if callee != nil {
                        let kind = call_kind(pass, callee, res)
                        when kind is {
                            KIND_PRINTF | KIND_ERRORF => {
                                check_printf(pass, file_version, kind, n, fullname(callee))
                            }
                            KIND_PRINT => {
                                check_print(pass, n, fullname(callee))
                            }
                        }
                    }
                }
            }
        }
    })
}

function fullname(obj: types::Object) -> string {
    {
        let (mutable fn, ok) = try_as<&types::Func>(obj)
        if ok {
            return fn.full_name()
        }
    }
    return obj.name()
}

// call_kind returns the symbol of the called function
// and its print/printf kind, if any.
// (The symbol may be a var for an anonymous function.)
// The result is memoized in res.funcs.
function call_kind(pass: &analysis::Pass, mutable obj: types::Object, mutable res: &Result) -> Kind {
    let (mutable kind, ok) = res.funcs[obj]
    if not ok {
        let (_, mutable ok) = is_print[fullname(obj)]
        if not ok {
            (_, ok) = is_print[strings::to_lower(obj.name())]
        }
        if ok {
            if fullname(obj) == "fmt.Errorf" {
                kind = KIND_ERRORF
            } else if strings::has_suffix(obj.name(), "f") {
                kind = KIND_PRINTF
            } else {
                kind = KIND_PRINT
            }
        } else {
            obj = origin(obj)
            let mutable fact = IsWrapper {}
            if pass.import_object_fact(obj, &fact) {
                kind = fact.kind
            }
        }
        res.funcs[obj] = kind
    }
    return kind
}

// is_formatter reports whether t could satisfy fmt.Formatter.
// The only interface method to look for is "Format(State, character)".
function is_formatter(typ: types::Type) -> boolean {
    {
        let (_, ok) = try_as<&types::Interface>(typ.underlying())
        if ok {
            if not typeparams::is_type_param(typ) {
                return true
            }
        }
    }
    let (obj, _, _) = types::lookup_field_or_method(typ, false, nil, "Format")
    let (mutable fn, ok) = try_as<&types::Func>(obj)
    if not ok {
        return false
    }
    let mutable sig = assert_as<&types::Signature>(fn.object.type())
    return sig.params().len() == 2 and sig.results().len() == 0 and typesinternal::is_type_named(sig.params().at(0).object.type(), "fmt", "State") and types::identical(sig.params().at(1).object.type(), types::typ[types::RUNE])
}

// check_printf checks a call to a formatted print routine such as Printf.
function check_printf(mutable pass: &analysis::Pass, file_version: string, kind: Kind, call: &ast::CallExpr, name: string) {
    let idx = format_string_index(pass, call)
    if idx < 0 or idx >= call.args.length() {
        return
    }
    let format_arg = call.args[idx]
    let (format, ok) = string_constant_expr(pass, format_arg)
    if not ok {
        if idx == call.args.length() - 1 and file_version != "" and versions::at_least(file_version, versions::GO1_24) {
            pass.report(analysis::Diagnostic {
                pos: format_arg.pos(),
                end: format_arg.end(),
                message: fmt::sprintf("non-constant format string in call to %s", name),
                suggested_fixes: [analysis::SuggestedFix { message: "Insert \"%s\" format string", text_edits: [analysis::TextEdit { pos: format_arg.pos(), end: format_arg.pos(), new_text: "\"%s\", " as [byte] }] }],
            })
        }
        return
    }
    let first_arg = idx + 1
    if not strings::contains(format, "%") {
        if call.args.length() > first_arg {
            pass.report_rangef(call.args[first_arg], "%s call has arguments but no formatting directives", name)
        }
        return
    }
    let (operations, err) = fmtstr::parse(format, idx)
    if err != nil {
        pass.report_rangef(format_arg, "%s %s", name, err)
        return
    }
    let mutable max_arg_index = first_arg - 1
    let mutable any_index = false
    for op in operations {
        if op.prec.index != -1 or op.width.index != -1 or op.verb.index != -1 {
            any_index = true
        }
        let rng = op_range(format_arg, op)
        if op.verb.verb == 'w' {
            when kind is {
                KIND_NONE | KIND_PRINT | KIND_PRINTF => {
                    pass.report_rangef(rng, "%s does not support error-wrapping directive %%w", name)
                    return
                }
            }
        }
        if not ok_printf_arg(pass, file_version, call, rng, &max_arg_index, first_arg, name, op) {
            return
        }
    }
    if call.ellipsis.is_valid() and max_arg_index >= call.args.length() - 2 {
        return
    }
    if any_index {
        return
    }
    if max_arg_index + 1 < call.args.length() {
        let expect = max_arg_index + 1 - first_arg
        let num_args = call.args.length() - first_arg
        pass.report_rangef(call, "%s call needs %v but has %v", name, count(expect, "arg"), count(num_args, "arg"))
    }
}

// op_range returns the source range for the specified printf operation,
// such as the position of the %v substring of "...%v...".
function op_range(format_arg: ast::Expr, op: &fmtstr::Operation) -> analysis::Range {
    {
        let (lit, ok) = try_as<&ast::BasicLit>(format_arg)
        if ok {
            let (rng, err) = astutil::range_in_string_literal(lit, op.range.start, op.range.end)
            if err == nil {
                return rng
            }
        }
    }
    return format_arg
}

// PrintfArgType encodes the types of expressions a printf verb accepts. It is a bitmask.
type PrintfArgType = integer

const ARG_BOOL: PrintfArgType = 1

const ARG_BYTE: PrintfArgType = 2

const ARG_INT: PrintfArgType = 4

const ARG_RUNE: PrintfArgType = 8

const ARG_STRING: PrintfArgType = 16

const ARG_FLOAT: PrintfArgType = 32

const ARG_COMPLEX: PrintfArgType = 64

const ARG_POINTER: PrintfArgType = 128

const ARG_ERROR: PrintfArgType = 256

const ANY_TYPE: PrintfArgType = ~0

struct PrintVerb {
    verb: character,
    flags: string,
    typ: PrintfArgType,
}

const NO_FLAG = ""

const NUM_FLAG = " -+.0"

const SHARP_NUM_FLAG = " -+.0#"

const ALL_FLAGS = " -+.0#"

// print_verbs identifies which flags are known to printf for each verb.
let print_verbs: [PrintVerb] = [
    PrintVerb { verb: '%', flags: NO_FLAG, typ: 0 },
    PrintVerb { verb: 'b', flags: SHARP_NUM_FLAG, typ: ARG_INT | ARG_FLOAT | ARG_COMPLEX | ARG_POINTER },
    PrintVerb { verb: 'c', flags: "-", typ: ARG_RUNE | ARG_INT },
    PrintVerb { verb: 'd', flags: NUM_FLAG, typ: ARG_INT | ARG_POINTER },
    PrintVerb { verb: 'e', flags: SHARP_NUM_FLAG, typ: ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'E', flags: SHARP_NUM_FLAG, typ: ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'f', flags: SHARP_NUM_FLAG, typ: ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'F', flags: SHARP_NUM_FLAG, typ: ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'g', flags: SHARP_NUM_FLAG, typ: ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'G', flags: SHARP_NUM_FLAG, typ: ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'o', flags: SHARP_NUM_FLAG, typ: ARG_INT | ARG_POINTER },
    PrintVerb { verb: 'O', flags: SHARP_NUM_FLAG, typ: ARG_INT | ARG_POINTER },
    PrintVerb { verb: 'p', flags: "-#", typ: ARG_POINTER },
    PrintVerb { verb: 'q', flags: " -+.0#", typ: ARG_RUNE | ARG_INT | ARG_STRING },
    PrintVerb { verb: 's', flags: " -+.0", typ: ARG_STRING },
    PrintVerb { verb: 't', flags: "-", typ: ARG_BOOL },
    PrintVerb { verb: 'T', flags: "-", typ: ANY_TYPE },
    PrintVerb { verb: 'U', flags: "-#", typ: ARG_RUNE | ARG_INT },
    PrintVerb { verb: 'v', flags: ALL_FLAGS, typ: ANY_TYPE },
    PrintVerb { verb: 'w', flags: ALL_FLAGS, typ: ARG_ERROR },
    PrintVerb { verb: 'x', flags: SHARP_NUM_FLAG, typ: ARG_RUNE | ARG_INT | ARG_STRING | ARG_POINTER | ARG_FLOAT | ARG_COMPLEX },
    PrintVerb { verb: 'X', flags: SHARP_NUM_FLAG, typ: ARG_RUNE | ARG_INT | ARG_STRING | ARG_POINTER | ARG_FLOAT | ARG_COMPLEX }
]

// ok_printf_arg compares the operation to the arguments actually present,
// reporting any discrepancies it can discern, maxArgIndex was the index of the highest used index.
// If the final argument is ellipsissed, there's little it can do for that.
function ok_printf_arg(mutable pass: &analysis::Pass, file_version: string, call: &ast::CallExpr, rng: analysis::Range, mutable max_arg_index: &integer, first_arg: integer, name: string, operation: &fmtstr::Operation) -> boolean {
    let ok: boolean = false
    let verb = operation.verb.verb
    let mutable v = PrintVerb {}
    let mutable found = false
    for v in print_verbs {
        if v.verb == verb {
            found = true
            break
        }
    }
    if verb == 'q' and file_version != "" and versions::at_least(file_version, versions::GO1_26) {
        v.typ = ARG_RUNE | ARG_BYTE | ARG_STRING
    }
    let mutable formatter = false
    if v.typ != ARG_ERROR and operation.verb.arg_index < call.args.length() {
        {
            let (tv, ok) = pass.types_info.types[call.args[operation.verb.arg_index]]
            if ok {
                formatter = is_formatter(tv.type)
            }
        }
    }
    if not formatter {
        if not found {
            pass.report_rangef(rng, "%s format %s has unknown verb %c", name, operation.text, verb)
            return false
        }
        for flag in operation.flags {
            if flag == '0' {
                continue
            }
            if not strings::contains_rune(v.flags, flag as character) {
                pass.report_rangef(rng, "%s format %s has unrecognized flag %c", name, operation.text, flag)
                return false
            }
        }
    }
    let mutable arg_indexes: [integer] = nil
    if operation.width.dynamic != -1 {
        arg_indexes = arg_indexes.appending(operation.width.dynamic)
    }
    if operation.prec.dynamic != -1 {
        arg_indexes = arg_indexes.appending(operation.prec.dynamic)
    }
    for arg_index in arg_indexes {
        if not arg_can_be_checked(pass, call, rng, arg_index, first_arg, operation, name) {
            return ok
        }
        let arg = call.args[arg_index]
        {
            let (reason, ok) = match_arg_type(pass, ARG_INT, arg)
            if not ok {
                let mutable details = ""
                if reason != "" {
                    details = " (" + reason + ")"
                }
                pass.report_rangef(rng, "%s format %s uses non-int %s%s as argument of *", name, operation.text, astutil::format(pass.fset, arg), details)
                return false
            }
        }
    }
    if operation.verb.arg_index != -1 and verb != '%' {
        arg_indexes = arg_indexes.appending(operation.verb.arg_index)
    }
    for index in arg_indexes {
        *max_arg_index = max(*max_arg_index, index)
    }
    if verb == '%' or formatter {
        return true
    }
    let verb_arg_index = operation.verb.arg_index
    if not arg_can_be_checked(pass, call, rng, verb_arg_index, first_arg, operation, name) {
        return false
    }
    let arg = call.args[verb_arg_index]
    if verb == 'w' {
        let typ = pass.types_info.types[arg].type
        {
            let (mutable t, ok) = try_as<&types::Pointer>(typ.underlying())
            if ok and types::implements(t.elem(), error_type) and versions::at_least(file_version, versions::GO1_27) {
                let qual = function(mutable p: &types::Package) -> string {
                    if p == pass.pkg {
                        return ""
                    }
                    return p.name()
                }
                pass.report_rangef(rng, "%%w wants operand of error type %s, not pointer type %s (defeats errors.Is)", types::type_string(t.elem(), qual), types::type_string(typ, qual))
                return false
            }
        }
    }
    if is_function_value(pass, arg) and verb != 'p' and verb != 'T' {
        pass.report_rangef(rng, "%s format %s arg %s is a func value, not called", name, operation.text, astutil::format(pass.fset, arg))
        return false
    }
    {
        let (reason, ok) = match_arg_type(pass, v.typ, arg)
        if not ok {
            let mutable type_string = ""
            {
                let typ = pass.types_info.types[arg].type
                if typ != nil {
                    type_string = typ.string()
                }
            }
            let mutable details = ""
            if reason != "" {
                details = " (" + reason + ")"
            }
            pass.report_rangef(rng, "%s format %s has arg %s of wrong type %s%s", name, operation.text, astutil::format(pass.fset, arg), type_string, details)
            return false
        }
    }
    if v.typ & ARG_STRING != 0 and v.verb != 'T' and (not strings::contains(operation.flags, "#") or strings::contains_rune("qxX", v.verb)) {
        {
            let (method_name, ok) = recursive_stringer(pass, arg)
            if ok {
                pass.report_rangef(rng, "%s format %s with arg %s causes recursive %s method call", name, operation.text, astutil::format(pass.fset, arg), method_name)
                return false
            }
        }
    }
    return true
}

// recursive_stringer reports whether the argument e is a potential
// recursive call to stringer or is an error, such as t and &t in these examples:
// func (t *T) String() string { printf("%s",  t) }
// func (t  T) Error() string { printf("%s",  t) }
// func (t  T) String() string { printf("%s", &t) }
function recursive_stringer(pass: &analysis::Pass, mutable e: ast::Expr) -> (string, boolean) {
    let typ = pass.types_info.types[e].type
    if is_formatter(typ) {
        return ("", false)
    }
    let (str_obj, _, _) = types::lookup_field_or_method(typ, false, pass.pkg, "String")
    let (mutable str_method, str_ok) = try_as<&types::Func>(str_obj)
    let (err_obj, _, _) = types::lookup_field_or_method(typ, false, pass.pkg, "Error")
    let (mutable err_method, err_ok) = try_as<&types::Func>(err_obj)
    if not str_ok and not err_ok {
        return ("", false)
    }
    let in_scope = function(e: ast::Expr, mutable f: &types::Func) -> boolean {
        return f.scope() != nil and f.scope().contains(e.pos())
    }
    let mutable method: &types::Func = nil
    if str_ok and str_method.pkg() == pass.pkg and in_scope(e, str_method) {
        method = str_method
    } else if err_ok and err_method.pkg() == pass.pkg and in_scope(e, err_method) {
        method = err_method
    } else {
        return ("", false)
    }
    let mutable sig = assert_as<&types::Signature>(method.object.type())
    if not is_stringer(sig) {
        return ("", false)
    }
    {
        let (u, ok) = try_as<&ast::UnaryExpr>(e)
        if ok and u.op == token::AND {
            e = u.x
        }
    }
    {
        let (id, ok) = try_as<&ast::Ident>(e)
        if ok {
            if pass.types_info.uses[id] == sig.recv().origin() {
                return (method.full_name(), true)
            }
        }
    }
    return ("", false)
}

// is_stringer reports whether the method signature matches the String() definition in fmt.Stringer.
function is_stringer(mutable sig: &types::Signature) -> boolean {
    return sig.params().len() == 0 and sig.results().len() == 1 and sig.results().at(0).object.type() == types::typ[types::STRING]
}

// is_function_value reports whether the expression is a function as opposed to a function call.
// It is almost always a mistake to print a function value.
function is_function_value(pass: &analysis::Pass, e: ast::Expr) -> boolean {
    {
        let typ = pass.types_info.types[e].type
        if typ != nil {
            let (_, ok) = try_as<&types::Signature>(typ)
            return ok
        }
    }
    return false
}

// arg_can_be_checked reports whether the specified argument is statically present;
// it may be beyond the list of arguments or in a terminal slice... argument, which
// means we can't see it.
function arg_can_be_checked(mutable pass: &analysis::Pass, call: &ast::CallExpr, rng: analysis::Range, arg_index: integer, first_arg: integer, operation: &fmtstr::Operation, name: string) -> boolean {
    if arg_index <= 0 {
        panic("negative argIndex")
    }
    if arg_index < call.args.length() - 1 {
        return true
    }
    if call.ellipsis.is_valid() {
        return false
    }
    if arg_index < call.args.length() {
        return true
    }
    let arg = arg_index - first_arg + 1
    pass.report_rangef(rng, "%s format %s reads arg #%d, but call has %v", name, operation.text, arg, count(call.args.length() - first_arg, "arg"))
    return false
}

// print_format_re is the regexp we match and report as a possible format string
// in the first argument to unformatted prints like fmt.Print.
// We exclude the space flag, so that printing a string like "x % y" is not reported as a format.
let mutable print_format_re = regexp::must_compile("%" + FLAGS_RE + NUM_OPT_RE + "\\.?" + NUM_OPT_RE + INDEX_OPT_RE + VERB_RE)

const FLAGS_RE = "[+\\-#]*"

const INDEX_OPT_RE = "(\\[[0-9]+\\])?"

const NUM_OPT_RE = "([0-9]+|" + INDEX_OPT_RE + "\\*)?"

const VERB_RE = "[bcdefgopqstvxEFGTUX]"

// check_print checks a call to an unformatted print routine such as Println.
function check_print(mutable pass: &analysis::Pass, call: &ast::CallExpr, name: string) {
    let mutable first_arg = 0
    let typ = pass.types_info.types[call.fun].type
    if typ == nil {
        return
    }
    {
        let (mutable sig, ok) = try_as<&types::Signature>(typ.underlying())
        if ok {
            if not sig.variadic() {
                return
            }
            let mutable params = sig.params()
            first_arg = params.len() - 1
            let mutable typ = params.at(first_arg).object.type()
            typ = (assert_as<&types::Slice>(typ)).elem()
            let (mutable it, ok) = try_as<&types::Interface>(types::unalias(typ))
            if not ok or not it.empty() {
                return
            }
        }
    }
    let mutable args = call.args
    if args.length() <= first_arg {
        return
    }
    args = args[first_arg..]
    if first_arg == 0 {
        {
            let (sel, ok) = try_as<&ast::SelectorExpr>(call.args[0])
            if ok {
                {
                    let (x, ok) = try_as<&ast::Ident>(sel.x)
                    if ok {
                        if x.name == "os" and strings::has_prefix(sel.sel.name, "Std") {
                            pass.report_rangef(call, "%s does not take io.Writer but has first arg %s", name, astutil::format(pass.fset, call.args[0]))
                        }
                    }
                }
            }
        }
    }
    let mutable arg = args[0]
    {
        let (mutable s, ok) = string_constant_expr(pass, arg)
        if ok {
            s = strings::trim_suffix(s, "%")
            if strings::contains(s, "%") {
                for m in print_format_re.find_all_string(s, -1) {
                    if m.length() >= 3 and is_hex(m[1]) and is_hex(m[2]) {
                        continue
                    }
                    pass.report_rangef(call, "%s call has possible Printf formatting directive %s", name, m)
                    break
                }
            }
        }
    }
    if strings::has_suffix(name, "ln") {
        arg = args[args.length() - 1]
        {
            let (s, ok) = string_constant_expr(pass, arg)
            if ok {
                if strings::has_suffix(s, "\n") {
                    pass.report_rangef(call, "%s arg list ends with redundant newline", name)
                }
            }
        }
    }
    for arg in args {
        if is_function_value(pass, arg) {
            pass.report_rangef(call, "%s arg %s is a func value, not called", name, astutil::format(pass.fset, arg))
        }
        {
            let (method_name, ok) = recursive_stringer(pass, arg)
            if ok {
                pass.report_rangef(call, "%s arg %s causes recursive call to %s method", name, astutil::format(pass.fset, arg), method_name)
            }
        }
    }
}

// count(n, what) returns "1 what" or "N whats"
// (assuming the plural of what is whats).
function count(n: integer, what: string) -> string {
    if n == 1 {
        return "1 " + what
    }
    return fmt::sprintf("%d %ss", n, what)
}

// StringSet is a set-of-nonempty-strings-valued flag.
// Note: elements without a '.' get lower-cased.
type StringSet = {string: boolean}

export function (ss: StringSet).string() -> string {
    let mutable list: [string] = nil
    for name in ss.keys() {
        list = list.appending(name)
    }
    sort::strings(list)
    return strings::join(list, ",")
}

export function (mutable ss: StringSet).set(flag: string) -> Error {
    for name in strings::split_seq(flag, ",") {
        if name.length() == 0 {
            return fmt::errorf("empty string")
        }
        if not strings::contains(name, ".") {
            name = strings::to_lower(name)
        }
        ss[name] = true
    }
    return nil
}

// is_hex reports whether b is a hex digit.
function is_hex(b: byte) -> boolean {
    return ('0' <= b and b <= '9') or ('A' <= b and b <= 'F') or ('a' <= b and b <= 'f')
}
