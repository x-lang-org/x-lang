// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package composite defines an Analyzer that checks for unkeyed
// composite literals.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/composite/composite.go
module composite

import fmt
import go.ast
import go.types
import slices
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/typeparams"

export const DOC = "check for unkeyed composite literals\n\nThis analyzer reports a diagnostic for composite literals of struct\ntypes imported from another package that do not use the field-keyed\nsyntax. Such literals are fragile because the addition of a new field\n(even if unexported) to the struct will cause compilation to fail.\n\nAs an example,\n\n\terr = &net.DNSConfigError{err}\n\nshould be replaced by:\n\n\terr = &net.DNSConfigError{Err: err}\n"

export let mutable analyzer = &analysis::Analyzer {
    name: "composites",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/composite",
    requires: [inspect::analyzer],
    run_despite_errors: true,
    run: run,
}

let mutable whitelist = true

function init() {
    analyzer.flags.bool_var(&whitelist, "whitelist", whitelist, "use composite white list; for testing only")
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    for cur_lit in inspect.root().preorder(nil as &ast::CompositeLit) {
        let mutable complit = assert_as<&ast::CompositeLit>(cur_lit.node())
        if complit.elts.length() == 0 or slices::contains_func(complit.elts, function(e: ast::Expr) -> boolean {
            return is<&ast::KeyValueExpr>(e)
        }) {
            continue
        }
        let typ = pass.types_info.types[complit].type
        if typ == nil {
            continue
        }
        let (mutable terms, err) = typeparams::normal_terms(typ)
        if err != nil or terms.length() == 0 {
            continue
        }
        let t = terms[0].type()
        let (mutable strct, ok) = try_as<&types::Struct>(typeparams::deref(t).underlying())
        if not ok {
            continue
        }
        if is_same_package_type(pass, t) {
            continue
        }
        let type_name = typ.string()
        if whitelist and unkeyed_literal[type_name] {
            continue
        }
        let mutable fixes: [analysis::SuggestedFix] = nil
        if complit.elts.length() == strct.num_fields() {
            let mutable edits: [analysis::TextEdit] = nil
            for (i, elt) in complit.elts {
                let mutable field = strct.field(i)
                if not field.object.exported() {
                    edits = nil
                    break
                }
                edits = edits.appending(analysis::TextEdit { pos: elt.pos(), end: elt.pos(), new_text: fmt::appendf(nil, "%s: ", field.object.name()) })
            }
            if edits != nil {
                fixes = [analysis::SuggestedFix { message: "Add field names to struct literal", text_edits: edits }]
            }
        }
        pass.report(analysis::Diagnostic {
            pos: complit.pos(),
            end: complit.end(),
            message: fmt::sprintf("%s struct literal uses unkeyed fields", type_name),
            suggested_fixes: fixes,
        })
    }
    return (nil, nil)
}

// is_same_package_type reports whether typ belongs to the same package as pass.
function is_same_package_type(mutable pass: &analysis::Pass, typ: types::Type) -> boolean {
    when types::unalias(typ) is {
        &types::Struct => {
            return true
        }
        &types::Pointer as x => {
            return is_same_package_type(pass, x.elem())
        }
        interface { function obj() -> &types::TypeName } as x => {
            return x.obj().object.pkg() != nil and strings::trim_suffix(x.obj().object.pkg().path(), "_test") == strings::trim_suffix(pass.pkg.path(), "_test")
        }
    }
    return false
}

function is<T>(x: any) -> boolean {
    let (_, ok) = try_as<T>(x)
    return ok
}
