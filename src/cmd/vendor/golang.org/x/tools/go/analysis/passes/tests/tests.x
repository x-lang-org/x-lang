// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/tests/tests.go
module tests

import embed as _
import go.ast
import go.token
import go.types
import regexp
import strings
import unicode
import unicode.utf8
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "tests",
    doc: analyzerutil::must_extract_doc(doc, "tests"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/tests",
    run: run,
}

let accepted_fuzz_types: [types::Type] = [
    types::typ[types::STRING], types::typ[types::BOOL], types::typ[types::FLOAT32],
    types::typ[types::FLOAT64], types::typ[types::INT], types::typ[types::INT8],
    types::typ[types::INT16], types::typ[types::INT32], types::typ[types::INT64],
    types::typ[types::UINT], types::typ[types::UINT8], types::typ[types::UINT16],
    types::typ[types::UINT32], types::typ[types::UINT64],
    types::new_slice(types::universe.lookup("byte").type())
]

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    for f in pass.files {
        if not strings::has_suffix(pass.fset.file(f.file_start).name(), "_test.go") {
            continue
        }
        for decl in f.decls {
            let (fn, ok) = try_as<&ast::FuncDecl>(decl)
            if not ok or fn.recv != nil {
                continue
            }
            when {
                strings::has_prefix(fn.name.name, "Example") => {
                    check_example_name(pass, fn)
                    check_example_output(pass, fn, f.comments)
                }
                strings::has_prefix(fn.name.name, "Test") => {
                    check_test(pass, fn, "Test")
                }
                strings::has_prefix(fn.name.name, "Benchmark") => {
                    check_test(pass, fn, "Benchmark")
                }
                strings::has_prefix(fn.name.name, "Fuzz") => {
                    check_test(pass, fn, "Fuzz")
                    check_fuzz(pass, fn)
                }
            }
        }
    }
    return (nil, nil)
}

// check_fuzz checks the contents of a fuzz function.
function check_fuzz(pass: &analysis::Pass, fn: &ast::FuncDecl) {
    let params = check_fuzz_call(pass, fn)
    if params != nil {
        check_add_calls(pass, fn, params)
    }
}

// check_fuzz_call checks the arguments of f.Fuzz() calls:
// 1. f.Fuzz() should call a function and it should be of type (*testing.F).Fuzz().
// 2. The called function in f.Fuzz(func(){}) should not return result.
// 3. First argument of func() should be of type *testing.T
// 4. Second argument onwards should be of type [byte], string, bool, byte,
// character, float32, float64, int, int8, int16, int32, int64, uint, uint8, uint16,
// uint32, uint64
// 5. func() must not call any *F methods, e.g. (*F).Log, (*F).Error, (*F).Skip
// The only *F methods that are allowed in the (*F).Fuzz function are (*F).Failed and (*F).Name.
// Returns the list of parameters to the fuzz function, if they are valid fuzz parameters.
function check_fuzz_call(mutable pass: &analysis::Pass, fn: &ast::FuncDecl) -> &types::Tuple {
    let mutable params: &types::Tuple = nil
    ast::inspect(fn, function(n: ast::Node) -> boolean {
        let (call, ok) = try_as<&ast::CallExpr>(n)
        if ok {
            if not is_fuzz_target_dot_fuzz(pass, call) {
                return true
            }
            if call.args.length() != 1 {
                return true
            }
            let expr = call.args[0]
            if pass.types_info.types[expr].type == nil {
                return true
            }
            let t = pass.types_info.types[expr].type.underlying()
            let (mutable t_sign, arg_ok) = try_as<&types::Signature>(t)
            if not arg_ok {
                pass.report_rangef(expr, "argument to Fuzz must be a function")
                return false
            }
            if t_sign.results().len() != 0 {
                pass.report_rangef(expr, "fuzz target must not return any value")
            }
            if t_sign.params().len() == 0 {
                pass.report_rangef(expr, "fuzz target must have 1 or more argument")
                return false
            }
            let ok = validate_fuzz_args(pass, t_sign.params(), expr)
            if ok and params == nil {
                params = t_sign.params()
            }
            ast::inspect(expr, function(n: ast::Node) -> boolean {
                {
                    let (call, ok) = try_as<&ast::CallExpr>(n)
                    if ok {
                        if not is_fuzz_target_dot(pass, call, "") {
                            return true
                        }
                        if not is_fuzz_target_dot(pass, call, "Name") and not is_fuzz_target_dot(pass, call, "Failed") {
                            pass.report_rangef(call, "fuzz target must not call any *F methods")
                        }
                    }
                }
                return true
            })
            return false
        }
        return true
    })
    return params
}

// check_add_calls checks that the arguments of f.Add calls have the same number and type of arguments as
// the signature of the function passed to (*testing.F).Fuzz
function check_add_calls(mutable pass: &analysis::Pass, fn: &ast::FuncDecl, mutable params: &types::Tuple) {
    ast::inspect(fn, function(n: ast::Node) -> boolean {
        let (call, ok) = try_as<&ast::CallExpr>(n)
        if ok {
            if not is_fuzz_target_dot_add(pass, call) {
                return true
            }
            if call.args.length() != params.len() - 1 {
                pass.report_rangef(call, "wrong number of values in call to (*testing.F).Add: %d, fuzz target expects %d", call.args.length(), params.len() - 1)
                return true
            }
            let mutable mismatched: [integer] = nil
            for (i, expr) in call.args {
                if pass.types_info.types[expr].type == nil {
                    return true
                }
                let t = pass.types_info.types[expr].type
                if not types::identical(t, params.at(i + 1).object.type()) {
                    mismatched = mismatched.appending(i)
                }
            }
            if mismatched.length() == 1 {
                let i = mismatched[0]
                let expr = call.args[i]
                let t = pass.types_info.types[expr].type
                pass.report_rangef(expr, "mismatched type in call to (*testing.F).Add: %v, fuzz target expects %v", t, params.at(i + 1).object.type())
            } else if mismatched.length() > 1 {
                let mutable got_args: [types::Type] = nil
                let mutable want_args: [types::Type] = nil
                {
                    let mutable i = 0
                    while i < call.args.length() {
                        (got_args, want_args) = (got_args.appending(pass.types_info.types[call.args[i]].type), want_args.appending(params.at(i + 1).object.type()))
                        i += 1
                    }
                }
                pass.report_rangef(call, "mismatched types in call to (*testing.F).Add: %v, fuzz target expects %v", got_args, want_args)
            }
        }
        return true
    })
}

// is_fuzz_target_dot_fuzz reports whether call is (*testing.F).Fuzz().
function is_fuzz_target_dot_fuzz(pass: &analysis::Pass, call: &ast::CallExpr) -> boolean {
    return is_fuzz_target_dot(pass, call, "Fuzz")
}

// is_fuzz_target_dot_add reports whether call is (*testing.F).Add().
function is_fuzz_target_dot_add(pass: &analysis::Pass, call: &ast::CallExpr) -> boolean {
    return is_fuzz_target_dot(pass, call, "Add")
}

// is_fuzz_target_dot reports whether call is (*testing.F).<name>().
function is_fuzz_target_dot(pass: &analysis::Pass, call: &ast::CallExpr, name: string) -> boolean {
    {
        let (sel_expr, ok) = try_as<&ast::SelectorExpr>(call.fun)
        if ok {
            if not is_testing_type(pass.types_info.types[sel_expr.x].type, "F") {
                return false
            }
            if name == "" or sel_expr.sel.name == name {
                return true
            }
        }
    }
    return false
}

// Validate the arguments of fuzz target.
function validate_fuzz_args(mutable pass: &analysis::Pass, mutable params: &types::Tuple, expr: ast::Expr) -> boolean {
    let (f_lit, is_func_lit) = try_as<&ast::FuncLit>(expr)
    let mutable expr_range = expr
    let mutable ok = true
    if not is_testing_type(params.at(0).object.type(), "T") {
        if is_func_lit {
            expr_range = f_lit.type.params.list[0].type
        }
        pass.report_rangef(expr_range, "the first parameter of a fuzz target must be *testing.T")
        ok = false
    }
    {
        let mutable i = 1
        while i < params.len() {
            if not is_accepted_fuzz_type(params.at(i).object.type()) {
                if is_func_lit {
                    let mutable curr = 0
                    for field in f_lit.type.params.list {
                        curr += field.names.length()
                        if i < curr {
                            expr_range = field.type
                            break
                        }
                    }
                }
                pass.report_rangef(expr_range, "fuzzing arguments can only have the following types: %s", format_accepted_fuzz_type())
                ok = false
            }
            i += 1
        }
    }
    return ok
}

function is_testing_type(typ: types::Type, testing_type: string) -> boolean {
    let (mutable ptr, ok) = try_as<&types::Pointer>(typ)
    if not ok {
        return false
    }
    return typesinternal::is_type_named(ptr.elem(), "testing", testing_type)
}

// Validate that fuzz target function's arguments are of accepted types.
function is_accepted_fuzz_type(param_type: types::Type) -> boolean {
    for typ in accepted_fuzz_types {
        if types::identical(typ, param_type) {
            return true
        }
    }
    return false
}

function format_accepted_fuzz_type() -> string {
    let mutable accepted_fuzz_types_strings: [string] = nil
    for typ in accepted_fuzz_types {
        accepted_fuzz_types_strings = accepted_fuzz_types_strings.appending(typ.string())
    }
    let accepted_fuzz_types_msg = strings::join(accepted_fuzz_types_strings, ", ")
    return accepted_fuzz_types_msg
}

function is_example_suffix(s: string) -> boolean {
    let (r, size) = utf8::decode_rune_in_string(s)
    return size > 0 and unicode::is_lower(r)
}

function is_test_suffix(name: string) -> boolean {
    if name.length() == 0 {
        return true
    }
    let (r, _) = utf8::decode_rune_in_string(name)
    return not unicode::is_lower(r)
}

function is_test_param(typ: ast::Expr, want_type: string) -> boolean {
    let (ptr, ok) = try_as<&ast::StarExpr>(typ)
    if not ok {
        return false
    }
    {
        let (name, ok) = try_as<&ast::Ident>(ptr.x)
        if ok {
            return name.name == want_type
        }
    }
    {
        let (sel, ok) = try_as<&ast::SelectorExpr>(ptr.x)
        if ok {
            return sel.sel.name == want_type
        }
    }
    return false
}

function lookup(mutable pkg: &types::Package, name: string) -> [types::Object] {
    {
        let o = pkg.scope().lookup(name)
        if o != nil {
            return [o]
        }
    }
    let mutable ret: [types::Object] = nil
    for imp in pkg.imports() {
        {
            let obj = imp.scope().lookup(name)
            if obj != nil {
                ret = ret.appending(obj)
            }
        }
    }
    return ret
}

// This pattern is taken from /go/src/go/doc/example.go
let mutable output_re = regexp::must_compile("(?i)^[[:space:]]*(unordered )?output:")

struct CommentMetadata {
    is_output: boolean,
    pos: token::Pos,
}

function check_example_output(pass: &analysis::Pass, mutable fn: &ast::FuncDecl, file_comments: [&ast::CommentGroup]) {
    let mutable comments_in_example = []
    let mutable num_outputs = 0
    for cg in file_comments {
        if cg.pos() < fn.pos() {
            continue
        } else if cg.end() > fn.end() {
            break
        }
        let is_output = output_re.match_string(cg.text())
        if is_output {
            num_outputs += 1
        }
        comments_in_example = comments_in_example.appending(CommentMetadata { is_output: is_output, pos: cg.pos() })
    }
    let mutable msg = "output comment block must be the last comment block"
    if num_outputs > 1 {
        msg = "there can only be one output comment block per example"
    }
    for (i, cg) in comments_in_example {
        let is_last = i == comments_in_example.length() - 1
        if cg.is_output and not is_last {
            pass.report(analysis::Diagnostic { pos: cg.pos, message: msg })
        }
    }
}

function check_example_name(mutable pass: &analysis::Pass, mutable fn: &ast::FuncDecl) {
    let fn_name = fn.name.name
    {
        let params = fn.type.params
        if params.list.length() != 0 {
            pass.reportf(fn.pos(), "%s should be niladic", fn_name)
        }
    }
    {
        let results = fn.type.results
        if results != nil and results.list.length() != 0 {
            pass.reportf(fn.pos(), "%s should return nothing", fn_name)
        }
    }
    {
        let tparams = fn.type.type_params
        if tparams != nil and tparams.list.length() > 0 {
            pass.reportf(fn.pos(), "%s should not have type params", fn_name)
        }
    }
    if fn_name == "Example" {
        return
    }
    let ex_name = strings::trim_prefix(fn_name, "Example")
    let elems = strings::split_n(ex_name, "_", 3)
    let ident = elems[0]
    let objs = lookup(pass.pkg, ident)
    if ident != "" and objs.length() == 0 {
        pass.reportf(fn.pos(), "%s refers to unknown identifier: %s", fn_name, ident)
        return
    }
    if elems.length() < 2 {
        return
    }
    if ident == "" {
        {
            let residual = strings::trim_prefix(ex_name, "_")
            if not is_example_suffix(residual) {
                pass.reportf(fn.pos(), "%s has malformed example suffix: %s", fn_name, residual)
            }
        }
        return
    }
    let mmbr = elems[1]
    if not is_example_suffix(mmbr) {
        let mutable found = false
        for obj in objs {
            {
                let (obj, _, _) = types::lookup_field_or_method(obj.type(), true, obj.pkg(), mmbr)
                if obj != nil {
                    found = true
                    break
                }
            }
        }
        if not found {
            pass.reportf(fn.pos(), "%s refers to unknown field or method: %s.%s", fn_name, ident, mmbr)
        }
    }
    if elems.length() == 3 and not is_example_suffix(elems[2]) {
        pass.reportf(fn.pos(), "%s has malformed example suffix: %s", fn_name, elems[2])
    }
}

function check_test(mutable pass: &analysis::Pass, fn: &ast::FuncDecl, prefix: string) {
    if (fn.type.results != nil and fn.type.results.list.length() > 0) or fn.type.params == nil or fn.type.params.list.length() != 1 or fn.type.params.list[0].names.length() > 1 {
        return
    }
    if not is_test_param(fn.type.params.list[0].type, prefix[..<1]) {
        return
    }
    {
        let tparams = fn.type.type_params
        if tparams != nil and tparams.list.length() > 0 {
            pass.report_rangef(astutil::range_of(tparams.opening, tparams.closing), "%s has type parameters: it will not be run by go test as a %sXXX function", fn.name.name, prefix)
        }
    }
    if not is_test_suffix(fn.name.name[prefix.length()..]) {
        pass.report_rangef(fn.name, "%s has malformed name: first letter after '%s' must not be lowercase", fn.name.name, prefix)
    }
}
