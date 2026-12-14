// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/example_test.go
module doc_test

import bytes
import fmt
import go.ast
import go.doc
import go.format
import go.parser
import go.token
import internal.diff
import internal.txtar
import path.filepath
import reflect
import strings
import testing

export function test_examples(mutable t: &testing::T) {
    let dir = filepath::join("testdata", "examples")
    let (filenames, err) = filepath::glob(filepath::join(dir, "*.go"))
    if err != nil {
        t.common.fatal(err)
    }
    for filename in filenames {
        t.run(strings::trim_suffix(filepath::base(filename), ".go"), function(mutable t: &testing::T) {
            let fset = token::new_file_set()
            let (ast_file, mutable err) = parser::parse_file(fset, filename, nil, parser::PARSE_COMMENTS)
            if err != nil {
                t.common.fatal(err)
            }
            let golden_filename = strings::trim_suffix(filename, ".go") + ".golden"
            let mutable archive: &txtar::Archive = nil
            (archive, err) = txtar::parse_file(golden_filename)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable golden = ({string: string})::new()
            for f in archive.files {
                golden[f.name] = strings::trim_space(f.data as string)
            }
            let mutable examples = ({string: &doc::Example})::new()
            for e in doc::examples(ast_file) {
                examples[e.name] = e
                for kind in ["Play", "Output"] {
                    let key = e.name + "." + kind
                    {
                        let (_, ok) = golden[key]
                        if not ok {
                            golden[key] = ""
                        }
                    }
                }
            }
            for (section_name, want) in golden {
                let (name, kind, found) = strings::cut(section_name, ".")
                if not found {
                    t.common.fatalf("bad section name %q, want EXAMPLE_NAME.KIND", section_name)
                }
                let ex = examples[name]
                if ex == nil {
                    t.common.fatalf("no example named %q", name)
                }
                let mutable got: string = ""
                when kind is {
                    "Play" => {
                        got = strings::trim_space(format_file(t, fset, ex.play))
                    }
                    "Output" => {
                        got = strings::trim_space(ex.output)
                    }
                    _ => {
                        t.common.fatalf("bad section kind %q", kind)
                    }
                }
                if got != want {
                    t.common.errorf("%s mismatch:\n%s", section_name, diff::diff("want", want as [byte], "got", got as [byte]))
                }
            }
        })
    }
}

function format_file(mutable t: &testing::T, fset: &token::FileSet, n: &ast::File) -> string {
    t.common.helper()
    if n == nil {
        return "<nil>"
    }
    let mutable buf = bytes::Buffer {}
    {
        let err = format::node(&buf, fset, n)
        if err != nil {
            t.common.fatal(err)
        }
    }
    return buf.string()
}

// This example illustrates how to use NewFromFiles
// to compute package documentation with examples.
export function example_new_from_files() {
    // SRC and test are two source files that make up
    // a package whose documentation will be computed.
    const SRC = "\n// This is the package comment.\npackage p\n\nimport \"fmt\"\n\n// This comment is associated with the Greet function.\nfunc Greet(who string) {\n\tfmt.Printf(\"Hello, %s!\\n\", who)\n}\n"
    const TEST = "\npackage p_test\n\n// This comment is associated with the ExampleGreet_world example.\nfunc ExampleGreet_world() {\n\tGreet(\"world\")\n}\n"
    let fset = token::new_file_set()
    let files: [&ast::File] = [must_parse(fset, "src.go", SRC), must_parse(fset, "src_test.go", TEST)]
    let (p, err) = doc::new_from_files(fset, files, "example.com/p")
    if err != nil {
        panic(err)
    }
    fmt::printf("package %s - %s", p.name, p.doc)
    fmt::printf("func %s - %s", p.funcs[0].name, p.funcs[0].doc)
    fmt::printf(" ⤷ example with suffix %q - %s", p.funcs[0].examples[0].suffix, p.funcs[0].examples[0].doc)
}

export function test_classify_examples(mutable t: &testing::T) {
    const SRC = "\npackage p\n\nconst Const1 = 0\nvar   Var1   = 0\n\ntype (\n\tType1     int\n\tType1_Foo int\n\tType1_foo int\n\ttype2     int\n\n\tEmbed struct { Type1 }\n\tUembed struct { type2 }\n)\n\nfunc Func1()     {}\nfunc Func1_Foo() {}\nfunc Func1_foo() {}\nfunc func2()     {}\n\nfunc (Type1) Func1() {}\nfunc (Type1) Func1_Foo() {}\nfunc (Type1) Func1_foo() {}\nfunc (Type1) func2() {}\n\nfunc (type2) Func1() {}\n\ntype (\n\tConflict          int\n\tConflict_Conflict int\n\tConflict_conflict int\n)\n\nfunc (Conflict) Conflict() {}\n\nfunc GFunc[T any]() {}\n\ntype GType[T any] int\n\nfunc (GType[T]) M() {}\n"
    const TEST = "\npackage p_test\n\nfunc ExampleConst1() {} // invalid - no support for consts and vars\nfunc ExampleVar1()   {} // invalid - no support for consts and vars\n\nfunc Example()               {}\nfunc Example_()              {} // invalid - suffix must start with a lower-case letter\nfunc Example_suffix()        {}\nfunc Example_suffix_xX_X_x() {}\nfunc Example_世界()           {} // invalid - suffix must start with a lower-case letter\nfunc Example_123()           {} // invalid - suffix must start with a lower-case letter\nfunc Example_BadSuffix()     {} // invalid - suffix must start with a lower-case letter\n\nfunc ExampleType1()               {}\nfunc ExampleType1_()              {} // invalid - suffix must start with a lower-case letter\nfunc ExampleType1_suffix()        {}\nfunc ExampleType1_BadSuffix()     {} // invalid - suffix must start with a lower-case letter\nfunc ExampleType1_Foo()           {}\nfunc ExampleType1_Foo_suffix()    {}\nfunc ExampleType1_Foo_BadSuffix() {} // invalid - suffix must start with a lower-case letter\nfunc ExampleType1_foo()           {}\nfunc ExampleType1_foo_suffix()    {}\nfunc ExampleType1_foo_Suffix()    {} // matches Type1, instead of Type1_foo\nfunc Exampletype2()               {} // invalid - cannot match unexported\n\nfunc ExampleFunc1()               {}\nfunc ExampleFunc1_()              {} // invalid - suffix must start with a lower-case letter\nfunc ExampleFunc1_suffix()        {}\nfunc ExampleFunc1_BadSuffix()     {} // invalid - suffix must start with a lower-case letter\nfunc ExampleFunc1_Foo()           {}\nfunc ExampleFunc1_Foo_suffix()    {}\nfunc ExampleFunc1_Foo_BadSuffix() {} // invalid - suffix must start with a lower-case letter\nfunc ExampleFunc1_foo()           {}\nfunc ExampleFunc1_foo_suffix()    {}\nfunc ExampleFunc1_foo_Suffix()    {} // matches Func1, instead of Func1_foo\nfunc Examplefunc1()               {} // invalid - cannot match unexported\nfunc ExampleFunc1_params(a int)   {} // invalid - has parameter\nfunc ExampleFunc1_results() int   {} // invalid - has results\n\nfunc ExampleType1_Func1()               {}\nfunc ExampleType1_Func1_()              {} // invalid - suffix must start with a lower-case letter\nfunc ExampleType1_Func1_suffix()        {}\nfunc ExampleType1_Func1_BadSuffix()     {} // invalid - suffix must start with a lower-case letter\nfunc ExampleType1_Func1_Foo()           {}\nfunc ExampleType1_Func1_Foo_suffix()    {}\nfunc ExampleType1_Func1_Foo_BadSuffix() {} // invalid - suffix must start with a lower-case letter\nfunc ExampleType1_Func1_foo()           {}\nfunc ExampleType1_Func1_foo_suffix()    {}\nfunc ExampleType1_Func1_foo_Suffix()    {} // matches Type1.Func1, instead of Type1.Func1_foo\nfunc ExampleType1_func2()               {} // matches Type1, instead of Type1.func2\n\nfunc ExampleEmbed_Func1()         {} // invalid - no support for forwarded methods from embedding exported type\nfunc ExampleUembed_Func1()        {} // methods from embedding unexported types are OK\nfunc ExampleUembed_Func1_suffix() {}\n\nfunc ExampleConflict_Conflict()        {} // ambiguous with either Conflict or Conflict_Conflict type\nfunc ExampleConflict_conflict()        {} // ambiguous with either Conflict or Conflict_conflict type\nfunc ExampleConflict_Conflict_suffix() {} // ambiguous with either Conflict or Conflict_Conflict type\nfunc ExampleConflict_conflict_suffix() {} // ambiguous with either Conflict or Conflict_conflict type\n\nfunc ExampleGFunc() {}\nfunc ExampleGFunc_suffix() {}\n\nfunc ExampleGType_M() {}\nfunc ExampleGType_M_suffix() {}\n"
    let fset = token::new_file_set()
    let files: [&ast::File] = [must_parse(fset, "src.go", SRC), must_parse(fset, "src_test.go", TEST)]
    let (p, err) = doc::new_from_files(fset, files, "example.com/p")
    if err != nil {
        t.common.fatalf("doc.NewFromFiles: %v", err)
    }
    let mutable got = ({string: [string]})::new()
    got[""] = example_names(p.examples)
    for f in p.funcs {
        got[f.name] = example_names(f.examples)
    }
    for t in p.types {
        got[t.name] = example_names(t.examples)
        for f in t.funcs {
            got[f.name] = example_names(f.examples)
        }
        for m in t.methods {
            got[t.name + "." + m.name] = example_names(m.examples)
        }
    }
    let want = {
        "": ["", "suffix", "suffix_xX_X_x"],
        "Type1": ["", "foo_Suffix", "func2", "suffix"],
        "Type1_Foo": ["", "suffix"],
        "Type1_foo": ["", "suffix"],
        "Func1": ["", "foo_Suffix", "suffix"],
        "Func1_Foo": ["", "suffix"],
        "Func1_foo": ["", "suffix"],
        "Type1.Func1": ["", "foo_Suffix", "suffix"],
        "Type1.Func1_Foo": ["", "suffix"],
        "Type1.Func1_foo": ["", "suffix"],
        "Uembed.Func1": ["", "suffix"],
        "Conflict_Conflict": ["", "suffix"],
        "Conflict_conflict": ["", "suffix"],
        "GFunc": ["", "suffix"],
        "GType.M": ["", "suffix"],
    }
    for id in got.keys() {
        if not reflect::deep_equal(got[id], want[id]) {
            t.common.errorf("classification mismatch for %q:\ngot  %q\nwant %q", id, got[id], want[id])
        }
        want.remove(id)
    }
    if want.length() > 0 {
        t.common.errorf("did not find:\n%q", want)
    }
}

function example_names(exs: [&doc::Example]) -> [string] {
    let mutable out: [string] = nil
    for ex in exs {
        out = out.appending(ex.suffix)
    }
    return out
}

function must_parse(fset: &token::FileSet, filename: string, src: string) -> &ast::File {
    let (f, err) = parser::parse_file(fset, filename, src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        panic(err)
    }
    return f
}
