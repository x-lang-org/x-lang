// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/stringintconv/string.go
module stringintconv

import embed as _
import fmt
import go.ast
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "stringintconv",
    doc: analyzerutil::must_extract_doc(doc, "stringintconv"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/stringintconv",
    requires: [inspect::analyzer],
    run: run,
}

// describe returns a string describing the type typ contained within the type
// set of inType. If non-empty, inName is used as the name of inType (this is
// necessary so that we can use alias type names that may not be reachable from
// inType itself).
function describe(typ: types::Type, in_type: types::Type, in_name: string) -> string {
    let mutable name = in_name
    if typ != in_type {
        name = type_name(typ)
    }
    if name == "" {
        return ""
    }
    let mutable parentheticals: [string] = nil
    {
        let under_name = type_name(typ.underlying())
        if under_name != "" and under_name != name {
            parentheticals = parentheticals.appending(under_name)
        }
    }
    if typ != in_type and in_name != "" and in_name != name {
        parentheticals = parentheticals.appending("in " + in_name)
    }
    if parentheticals.length() > 0 {
        name += " (" + strings::join(parentheticals, ", ") + ")"
    }
    return name
}

function type_name(t: types::Type) -> string {
    {
        let (mutable basic, ok) = try_as<&types::Basic>(t)
        if ok {
            return basic.name()
        }
    }
    {
        let mutable tname = typesinternal::type_name_for(t)
        if tname != nil {
            return tname.object.name()
        }
    }
    return ""
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::File, nil as &ast::CallExpr]
    let mutable file: &ast::File = nil
    inspect.preorder(node_filter, function(n: ast::Node) {
        {
            let (n, ok) = try_as<&ast::File>(n)
            if ok {
                file = n
                return
            }
        }
        let call = assert_as<&ast::CallExpr>(n)
        if call.args.length() != 1 {
            return
        }
        let arg = call.args[0]
        let mutable tname: &types::TypeName = nil
        when call.fun is {
            &ast::Ident as fun => {
                (tname, _) = try_as<&types::TypeName>(pass.types_info.uses[fun])
            }
            &ast::SelectorExpr as fun => {
                (tname, _) = try_as<&types::TypeName>(pass.types_info.uses[fun.sel])
            }
        }
        if tname == nil {
            return
        }
        let t_1 = tname.object.type()
        let (ttypes, mutable err) = structural_types(t_1)
        if err != nil {
            return
        }
        let mutable t0: types::Type = nil
        for tt in ttypes {
            let (mutable u, _) = try_as<&types::Basic>(tt.underlying())
            if u != nil and u.kind() == types::STRING {
                t0 = tt
                break
            }
        }
        if t0 == nil {
            return
        }
        let v = pass.types_info.type_of(arg)
        let mutable vtypes: [types::Type] = nil
        (vtypes, err) = structural_types(v)
        if err != nil {
            return
        }
        let mutable v0: types::Type = nil
        for vt in vtypes {
            let (mutable u, _) = try_as<&types::Basic>(vt.underlying())
            if u != nil and u.info() & types::IS_INTEGER != 0 {
                when u.kind() is {
                    types::BYTE | types::RUNE | types::UNTYPED_RUNE => {
                        continue
                    }
                }
                v0 = vt
                break
            }
        }
        if v0 == nil {
            return
        }
        let mutable convertible_to_rune = true
        for t in vtypes {
            if not types::convertible_to(t, types::typ[types::RUNE]) {
                convertible_to_rune = false
                break
            }
        }
        let target = describe(t0, t_1, tname.object.name())
        let source = describe(v0, v, type_name(v))
        if target == "" or source == "" {
            return
        }
        let mutable diag = analysis::Diagnostic { pos: n.pos(), message: fmt::sprintf("conversion from %s to %s yields a string of one rune, not a string of digits", source, target) }
        let add_fix = function(message: string, edits: [analysis::TextEdit]) {
            diag.suggested_fixes = diag.suggested_fixes.appending(analysis::SuggestedFix { message: message, text_edits: edits })
        }
        if ttypes.length() == 1 and vtypes.length() == 1 and types::new_method_set(v0).len() == 0 {
            let (prefix, import_edits) = refactor::add_import(pass.types_info, file, "fmt", "fmt", "Sprint", arg.pos())
            if types::identical(t0, types::typ[types::STRING]) {
                add_fix("Format the number as a decimal", import_edits.appending(analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: (prefix + "Sprint") as [byte] }))
            } else {
                add_fix("Format the number as a decimal", import_edits.appending_all([analysis::TextEdit { pos: call.lparen + 1, end: call.lparen + 1, new_text: (prefix + "Sprint(") as [byte] }, analysis::TextEdit { pos: call.rparen, end: call.rparen, new_text: ")" as [byte] }]))
            }
        }
        if convertible_to_rune {
            add_fix("Convert a single rune to a string", [analysis::TextEdit { pos: arg.pos(), end: arg.pos(), new_text: "rune(" as [byte] }, analysis::TextEdit { pos: arg.end(), end: arg.end(), new_text: ")" as [byte] }])
        }
        pass.report(diag)
    })
    return (nil, nil)
}

function structural_types(t: types::Type) -> ([types::Type], Error) {
    let mutable structural_types: [types::Type] = nil
    {
        let (tp, ok) = try_as<&types::TypeParam>(types::unalias(t))
        if ok {
            let (terms, err) = typeparams::structural_terms(tp)
            if err != nil {
                return (nil, err)
            }
            for term in terms {
                structural_types = structural_types.appending(term.type())
            }
        } else {
            structural_types = structural_types.appending(t)
        }
    }
    return (structural_types, nil)
}
