// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/modernize.go
module modernize

import embed as _
import go.ast
import go.constant
import go.format
import go.token
import go.types
import iter
import regexp
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/packagepath"
import "golang.org/x/tools/internal/stdlib"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

// suite lists all modernize analyzers.
export let suite: [&analysis::Analyzer] = [
    any_analyzer, atomic_types_analyzer, embed_lit_analyzer, errors_as_type_analyzer,
    for_var_analyzer, maps_loop_analyzer, min_max_analyzer, new_expr_analyzer,
    omit_zero_analyzer, plus_build_analyzer, range_int_analyzer, reflect_type_for_analyzer,
    slices_backward_analyzer, slices_contains_analyzer, slices_sort_analyzer,
    std_iterators_analyzer, strings_cut_analyzer, strings_cut_prefix_analyzer,
    strings_seq_analyzer, strings_builder_analyzer, testing_context_analyzer,
    unsafe_funcs_analyzer, wait_group_go_analyzer
]

// format_exprs formats a comma-separated list of expressions.
function format_exprs(fset: &token::FileSet, exprs: [ast::Expr]) -> string {
    let mutable buf = strings::Builder {}
    for (i, e) in exprs {
        if i > 0 {
            buf.write_string(",  ")
        }
        format::node(&buf, fset, e)
    }
    return buf.string()
}

// is_zero_int_const reports whether e is an integer whose value is 0.
function is_zero_int_const(info: &types::Info, e: ast::Expr) -> boolean {
    return is_int_literal(info, e, 0)
}

// is_int_literal reports whether e is an integer with given value.
function is_int_literal(info: &types::Info, e: ast::Expr, n: int64) -> boolean {
    return info.types[e].value == constant::make_int64(n)
}

// is_integer reports whether t is an integer type.
function is_integer(t: types::Type) -> boolean {
    let (mutable basic, ok) = try_as<&types::Basic>(t.underlying())
    return ok and basic.info() & types::IS_INTEGER != 0
}

// files_using_go_version returns a cursor for each *ast.File in the inspector
// that uses at least the specified version of Go (e.g. "go1.24").
// The pass's analyzer must require `inspect::analyzer`.
// TODO(adonovan): opt: eliminate this function, instead following the
// approach of `fmtappendf`, which uses typeindex and
// `analyzerutil::file_uses_go_version`; see "Tip" documented at the
// latter function for motivation.
function files_using_go_version(pass: &analysis::Pass, version: string) -> iter::Seq<inspector::Cursor> {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    return function(yield: (inspector::Cursor) -> boolean) {
        for cur_file in inspect.root().children() {
            let file = assert_as<&ast::File>(cur_file.node())
            if analyzerutil::file_uses_go_version(pass, file, version) and not yield(cur_file) {
                break
            }
        }
    }
}

// within reports whether the current pass is analyzing one of the
// specified standard packages or their dependencies.
function within(mutable pass: &analysis::Pass, pkgs: [string]...) -> boolean {
    let path = pass.pkg.path()
    return packagepath::is_std_package(path) and moreiters::contains(stdlib::dependencies(pkgs...), path)
}

let builtin_any = types::universe.lookup("any")

let builtin_append = types::universe.lookup("append")

let builtin_bool = types::universe.lookup("bool")

let builtin_int = types::universe.lookup("int")

let builtin_false = types::universe.lookup("false")

let builtin_len = types::universe.lookup("len")

let builtin_make = types::universe.lookup("make")

let builtin_new = types::universe.lookup("new")

let builtin_nil = types::universe.lookup("nil")

let builtin_string = types::universe.lookup("string")

let builtin_true = types::universe.lookup("true")

let byte_slice_type = types::new_slice(types::typ[types::BYTE])

let mutable omitempty_regex = regexp::must_compile("(?:^json| json):\"[^\"]*(,omitempty)(?:\"|,[^\"]*\")\\s?")

let error_type = types::universe.lookup("error").type()

// lookup returns the symbol denoted by name at the position of the cursor.
function lookup(info: &types::Info, cur: inspector::Cursor, name: string) -> types::Object {
    let mutable scope = typesinternal::enclosing_scope(info, cur)
    let (_, obj) = scope.lookup_parent(name, cur.node().pos())
    return obj
}

function first<T>(x: T, _: any) -> T {
    return x
}

// fresh_name returns a fresh name at the given pos and scope based on preferredName.
// It generates a new name using refactor.FreshName only if:
// (a) the preferred name is already defined at definedCur, and
// (b) there are references to it from within usedCur.
// If useAfterPos.IsValid(), the references must be after
// useAfterPos within usedCur in order to warrant a fresh name.
// Otherwise, it returns preferredName, since shadowing is valid in this case.
// (declaredCur and usedCur may be identical in some use cases).
function fresh_name(info: &types::Info, mutable index: &typeindex::Index, scope: &types::Scope, pos: token::Pos, def_cur: inspector::Cursor, use_cur: inspector::Cursor, use_after_pos: token::Pos, preferred_name: string) -> string {
    let obj = lookup(info, def_cur, preferred_name)
    if obj == nil {
        return preferred_name
    }
    for use in index.uses(obj) {
        if use_cur.contains(use) and use.node().pos() >= use_after_pos {
            return refactor::fresh_name(scope, pos, preferred_name)
        }
    }
    return preferred_name
}

// is_local reports whether obj is local to some function.
// Precondition: not a struct field or interface method.
function is_local(obj: types::Object) -> boolean {
    let mutable depth: integer = 0
    {
        let mutable scope = obj.parent()
        while scope != nil {
            depth += 1
            scope = scope.parent()
        }
    }
    return depth >= 4
}

function is<T>(x: any) -> boolean {
    let (_, ok) = try_as<T>(x)
    return ok
}

function cond<T>(cond: boolean, t: T, f: T) -> T {
    if cond {
        return t
    } else {
        return f
    }
}
