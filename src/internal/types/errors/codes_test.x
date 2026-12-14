// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/types/errors/codes_test.go
module errors_test

import fmt
import go.ast
import go.constant
import go.importer
import go.parser
import go.token
import internal.testenv
import reflect
import strings
import testing
import go.types as .

export function test_error_code_examples(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    walk_codes(t, function(name: string, value: integer, mutable spec: &ast::ValueSpec) {
        t.run(name, function(mutable t: &testing::T) {
            let doc = spec.doc.text()
            let examples = strings::split(doc, "Example:")
            {
                let mutable i = 1
                while i < examples.length() {
                    let example = strings::trim_space(examples[i])
                    let err = check_example(t, example)
                    if err == nil {
                        t.common.fatalf("no error in example #%d", i)
                    }
                    let (typerr, ok) = try_as<ErrorValue>(err)
                    if not ok {
                        t.common.fatalf("not a types.Error: %v", err)
                    }
                    {
                        let got = read_code(typerr)
                        if got != value {
                            t.common.errorf("%s: example #%d returned code %d (%s), want %d", name, i, got, err, value)
                        }
                    }
                    i += 1
                }
            }
        })
    })
}

function walk_codes(mutable t: &testing::T, f: (string, integer, &ast::ValueSpec) -> unit) {
    t.common.helper()
    let fset = token::new_file_set()
    let (file, mutable err) = parser::parse_file(fset, "codes.go", nil, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable conf = Config { importer: importer::default() }
    let mutable info = &Info { types: ({ast::Expr: TypeAndValue})::new(), defs: ({&ast::Ident: Object})::new(), uses: ({&ast::Ident: Object})::new() }
    (_, err) = conf.check("types", fset, [file], info)
    if err != nil {
        t.common.fatal(err)
    }
    for decl in file.decls {
        let (decl, ok) = try_as<&ast::GenDecl>(decl)
        if not ok or decl.tok != token::CONST {
            continue
        }
        for spec in decl.specs {
            let (spec, ok) = try_as<&ast::ValueSpec>(spec)
            if not ok or spec.names.length() == 0 {
                continue
            }
            let obj = info.object_of(spec.names[0])
            {
                let (mutable named, ok) = try_as<&Named>(obj.type())
                if ok and named.obj().object.name() == "Code" {
                    if spec.names.length() != 1 {
                        t.common.fatalf("bad Code declaration for %q: got %d names, want exactly 1", spec.names[0].name, spec.names.length())
                    }
                    let codename = spec.names[0].name
                    let value = assert_as<int64>(constant::val((assert_as<&Const>(obj)).val())) as integer
                    f(codename, value, spec)
                }
            }
        }
    }
}

function read_code(err: ErrorValue) -> integer {
    let v = reflect::value_of(err)
    return v.field_by_name("go116code").int() as integer
}

function check_example(mutable t: &testing::T, mutable example: string) -> Error {
    t.common.helper()
    let fset = token::new_file_set()
    if not strings::has_prefix(example, "package") {
        example = "package p\n\n" + example
    }
    let (file, mutable err) = parser::parse_file(fset, "example.go", example, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable conf = Config { fake_import_c: true, importer: importer::default() }
    (_, err) = conf.check("example", fset, [file], nil)
    return err
}

export function test_error_code_style(mutable t: &testing::T) {
    let forbidden_in_ident = [
        "illegal", "argument", "assertion", "assignment", "boolean", "channel", "condition",
        "declaration", "expression", "function", "initial", "integer", "interface", "iterat",
        "literal", "operation", "package", "pointer", "receiver", "signature", "statement",
        "variable"
    ]
    let forbidden_in_comment = ["lhs", "rhs", "builtin", "ellipsis"]
    let mutable name_hist = ({integer: integer})::new()
    let mutable longest_name = ""
    let mutable max_value = 0
    walk_codes(t, function(name: string, value: integer, mutable spec: &ast::ValueSpec) {
        if name == "_" {
            return
        }
        name_hist[name.length()] += 1
        if value > max_value {
            max_value = value
        }
        if name.length() > longest_name.length() {
            longest_name = name
        }
        if not token::is_exported(name) {
            t.common.errorf("%q is not exported", name)
        }
        let lower = strings::to_lower(name)
        for bad in forbidden_in_ident {
            if strings::contains(lower, bad) {
                t.common.errorf("%q contains forbidden word %q", name, bad)
            }
        }
        let doc = spec.doc.text()
        if doc == "" {
            t.common.errorf("%q is undocumented", name)
        } else if not strings::has_prefix(doc, name) {
            t.common.errorf("doc for %q does not start with the error code name", name)
        }
        let lower_comment = strings::to_lower(strings::trim_prefix(doc, name))
        for bad in forbidden_in_comment {
            if strings::contains(lower_comment, bad) {
                t.common.errorf("doc for %q contains forbidden word %q", name, bad)
            }
        }
    })
    if testing::verbose() {
        let mutable tot_chars: integer = 0
        let mutable tot_count: integer = 0
        for (chars, count) in name_hist {
            tot_chars += chars * count
            tot_count += count
        }
        let avg = (tot_chars as float) / (tot_count as float)
        fmt::println()
        fmt::printf("%d error codes\n", tot_count)
        fmt::printf("average length: %.2f chars\n", avg)
        fmt::printf("max length: %d (%s)\n", longest_name.length(), longest_name)
    }
}
