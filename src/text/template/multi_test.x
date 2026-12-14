// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/multi_test.go
module template

import fmt
import os
import strings
import testing
import text.template.parse

const NO_ERROR = true

const HAS_ERROR = false

struct MultiParseTest {
    name: string,
    input: string,
    ok: boolean,
    names: [string],
    results: [string],
}

let multi_parse_tests: [MultiParseTest] = [MultiParseTest { name: "empty", input: "", ok: NO_ERROR, names: nil, results: nil }, MultiParseTest {
    name: "one",
    input: "{{define \"foo\"}} FOO {{end}}",
    ok: NO_ERROR,
    names: ["foo"],
    results: [" FOO "],
}, MultiParseTest {
    name: "two",
    input: "{{define \"foo\"}} FOO {{end}}{{define \"bar\"}} BAR {{end}}",
    ok: NO_ERROR,
    names: ["foo", "bar"],
    results: [" FOO ", " BAR "],
}, MultiParseTest { name: "missing end", input: "{{define \"foo\"}} FOO ", ok: HAS_ERROR, names: nil, results: nil }, MultiParseTest { name: "malformed name", input: "{{define \"foo}} FOO ", ok: HAS_ERROR, names: nil, results: nil }]

export function test_multi_parse(mutable t: &testing::T) {
    for test in multi_parse_tests {
        let (template, err) = new("root").parse(test.input)
        when {
            err == nil and not test.ok => {
                t.common.errorf("%q: expected error; got none", test.name)
                continue
            }
            err != nil and test.ok => {
                t.common.errorf("%q: unexpected error: %v", test.name, err)
                continue
            }
            err != nil and not test.ok => {
                if *debug {
                    fmt::printf("%s: %s\n\t%s\n", test.name, test.input, err)
                }
                continue
            }
        }
        if template == nil {
            continue
        }
        if template.common.tmpl.length() != test.names.length() + 1 {
            t.common.errorf("%s: wrong number of templates; wanted %d got %d", test.name, test.names.length(), template.common.tmpl.length())
            continue
        }
        for (i, name) in test.names {
            let (mutable tmpl, ok) = template.common.tmpl[name]
            if not ok {
                t.common.errorf("%s: can't find template %q", test.name, name)
                continue
            }
            let result = tmpl.tree.root.string()
            if result != test.results[i] {
                t.common.errorf("%s=(%q): got\n\t%v\nexpected\n\t%v", test.name, test.input, result, test.results[i])
            }
        }
    }
}

let multi_exec_tests: [ExecTest] = [ExecTest { name: "empty", input: "", output: "", data: nil, ok: true }, ExecTest { name: "text", input: "some text", output: "some text", data: nil, ok: true }, ExecTest { name: "invoke x", input: "{{template \"x\" .SI}}", output: "TEXT", data: t_val, ok: true }, ExecTest { name: "invoke x no args", input: "{{template \"x\"}}", output: "TEXT", data: t_val, ok: true }, ExecTest { name: "invoke dot int", input: "{{template \"dot\" .I}}", output: "17", data: t_val, ok: true }, ExecTest { name: "invoke dot []int", input: "{{template \"dot\" .SI}}", output: "[3 4 5]", data: t_val, ok: true }, ExecTest { name: "invoke dotV", input: "{{template \"dotV\" .U}}", output: "v", data: t_val, ok: true }, ExecTest { name: "invoke nested int", input: "{{template \"nested\" .I}}", output: "17", data: t_val, ok: true }, ExecTest {
    name: "variable declared by template",
    input: "{{template \"nested\" $x:=.SI}},{{index $x 1}}",
    output: "[3 4 5],4",
    data: t_val,
    ok: true,
}, ExecTest { name: "testFunc literal", input: "{{oneArg \"joe\"}}", output: "oneArg=joe", data: t_val, ok: true }, ExecTest { name: "testFunc .", input: "{{oneArg .}}", output: "oneArg=joe", data: "joe", ok: true }]

// These strings are also in testdata/*.
const MULTI_TEXT1 = "\n\t{{define \"x\"}}TEXT{{end}}\n\t{{define \"dotV\"}}{{.V}}{{end}}\n"

const MULTI_TEXT2 = "\n\t{{define \"dot\"}}{{.}}{{end}}\n\t{{define \"nested\"}}{{template \"dot\" .}}{{end}}\n"

export function test_multi_execute(mutable t: &testing::T) {
    let (mutable template, mutable err) = new("root").parse(MULTI_TEXT1)
    if err != nil {
        t.common.fatalf("parse error for 1: %s", err)
    }
    (_, err) = template.parse(MULTI_TEXT2)
    if err != nil {
        t.common.fatalf("parse error for 2: %s", err)
    }
    test_execute_inner(multi_exec_tests, template, t)
}

export function test_parse_files(mutable t: &testing::T) {
    let (_, mutable err) = parse_files("DOES NOT EXIST")
    if err == nil {
        t.common.error("expected error for non-existent file; got none")
    }
    let mutable template = new("root")
    (_, err) = template.parse_files("testdata/file1.tmpl", "testdata/file2.tmpl")
    if err != nil {
        t.common.fatalf("error parsing files: %v", err)
    }
    test_execute_inner(multi_exec_tests, template, t)
}

export function test_parse_glob(mutable t: &testing::T) {
    let (_, mutable err) = parse_glob("DOES NOT EXIST")
    if err == nil {
        t.common.error("expected error for non-existent file; got none")
    }
    (_, err) = new("error").parse_glob("[x")
    if err == nil {
        t.common.error("expected error for bad pattern; got none")
    }
    let mutable template = new("root")
    (_, err) = template.parse_glob("testdata/file*.tmpl")
    if err != nil {
        t.common.fatalf("error parsing files: %v", err)
    }
    test_execute_inner(multi_exec_tests, template, t)
}

export function test_parse_fs(mutable t: &testing::T) {
    let fs = os::dir_fs("testdata")
    {
        let (_, err) = parse_fs(fs, "DOES NOT EXIST")
        if err == nil {
            t.common.error("expected error for non-existent file; got none")
        }
    }
    {
        let mutable template = new("root")
        let (_, err) = template.parse_fs(fs, "file1.tmpl", "file2.tmpl")
        if err != nil {
            t.common.fatalf("error parsing files: %v", err)
        }
        test_execute_inner(multi_exec_tests, template, t)
    }
    {
        let mutable template = new("root")
        let (_, err) = template.parse_fs(fs, "file*.tmpl")
        if err != nil {
            t.common.fatalf("error parsing files: %v", err)
        }
        test_execute_inner(multi_exec_tests, template, t)
    }
}

let template_file_exec_tests: [ExecTest] = [ExecTest {
    name: "test",
    input: "{{template \"tmpl1.tmpl\"}}{{template \"tmpl2.tmpl\"}}",
    output: "template1\n\ny\ntemplate2\n\nx\n",
    data: 0,
    ok: true,
}]

export function test_parse_files_with_data(mutable t: &testing::T) {
    let (template, err) = new("root").parse_files("testdata/tmpl1.tmpl", "testdata/tmpl2.tmpl")
    if err != nil {
        t.common.fatalf("error parsing files: %v", err)
    }
    test_execute_inner(template_file_exec_tests, template, t)
}

export function test_parse_glob_with_data(mutable t: &testing::T) {
    let (template, err) = new("root").parse_glob("testdata/tmpl*.tmpl")
    if err != nil {
        t.common.fatalf("error parsing files: %v", err)
    }
    test_execute_inner(template_file_exec_tests, template, t)
}

const CLONE_TEXT1 = "{{define \"a\"}}{{template \"b\"}}{{template \"c\"}}{{end}}"

const CLONE_TEXT2 = "{{define \"b\"}}b{{end}}"

const CLONE_TEXT3 = "{{define \"c\"}}root{{end}}"

const CLONE_TEXT4 = "{{define \"c\"}}clone{{end}}"

const CLONE_TEXT5 = "{{define \"e\"}}{{.Foo}}{{end}}"

export function test_clone(mutable t: &testing::T) {
    let (mutable root, mutable err) = new("root").parse(CLONE_TEXT1)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = root.parse(CLONE_TEXT2)
    if err != nil {
        t.common.fatal(err)
    }
    root.parse(CLONE_TEXT5)
    root.option("missingkey=error")
    let mutable clone = must(root.clone())
    (_, err) = root.parse(CLONE_TEXT3)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = clone.parse(CLONE_TEXT4)
    if err != nil {
        t.common.fatal(err)
    }
    for (k, v) in clone.common.tmpl {
        if k == clone.name_field and v.common.tmpl[k] != clone {
            t.common.error("clone does not contain root")
        }
        if v != v.common.tmpl[v.name_field] {
            t.common.errorf("clone does not contain self for %q", k)
        }
    }
    let mutable b = strings::Builder {}
    err = root.execute_template(&b, "a", 0)
    if err != nil {
        t.common.fatal(err)
    }
    if b.string() != "broot" {
        t.common.errorf("expected %q got %q", "broot", b.string())
    }
    b.reset()
    err = clone.execute_template(&b, "a", 0)
    if err != nil {
        t.common.fatal(err)
    }
    if b.string() != "bclone" {
        t.common.errorf("expected %q got %q", "bclone", b.string())
    }
    b.reset()
    let root_err = root.execute_template(&b, "e", ({string: any})::new())
    let clone_err = clone.execute_template(&b, "e", ({string: any})::new())
    if clone_err == nil {
        t.common.errorf("expected error from missing key in cloned template")
    } else {
        {
            let got = clone_err.error()
            let want = root_err.error()
            if got != want {
                t.common.errorf("got %q, wan t %q", got, want)
            }
        }
    }
}

export function test_add_parse_tree(mutable t: &testing::T) {
    let (mutable root, mutable err) = new("root").parse(CLONE_TEXT1)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = root.parse(CLONE_TEXT2)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable tree: {string: &parse::Tree} = nil
    (tree, err) = parse::parse("cloneText3", CLONE_TEXT3, "", "", nil, builtins())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable added: &Template = nil
    (added, err) = root.add_parse_tree("c", tree["c"])
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b = strings::Builder {}
    err = added.execute_template(&b, "a", 0)
    if err != nil {
        t.common.fatal(err)
    }
    if b.string() != "broot" {
        t.common.errorf("expected %q got %q", "broot", b.string())
    }
}

// Issue 7032
export function test_add_parse_tree_to_unparsed_template(mutable t: &testing::T) {
    let master = "{{define \"master\"}}{{end}}"
    let mutable tmpl = new("master")
    let (tree, err) = parse::parse("master", master, "", "", nil)
    if err != nil {
        t.common.fatalf("unexpected parse err: %v", err)
    }
    let master_tree = tree["master"]
    tmpl.add_parse_tree("master", master_tree)
}

export function test_redefinition(mutable t: &testing::T) {
    let mutable tmpl: &Template = nil
    let mutable err: Error = nil
    {
        (tmpl, err) = new("tmpl1").parse("{{define \"test\"}}foo{{end}}")
        if err != nil {
            t.common.fatalf("parse 1: %v", err)
        }
    }
    {
        (_, err) = tmpl.parse("{{define \"test\"}}bar{{end}}")
        if err != nil {
            t.common.fatalf("got error %v, expected nil", err)
        }
    }
    {
        (_, err) = tmpl.new("tmpl2").parse("{{define \"test\"}}bar{{end}}")
        if err != nil {
            t.common.fatalf("got error %v, expected nil", err)
        }
    }
}

// Issue 10879
export function test_empty_template_clone_crash(t: &testing::T) {
    let mutable t1 = new("base")
    t1.clone()
}

// Issue 10910, 10926
export function test_template_look_up(mutable t: &testing::T) {
    let mutable t1 = new("foo")
    if t1.lookup("foo") != nil {
        t.common.error("Lookup returned non-nil value for undefined template foo")
    }
    t1.new("bar")
    if t1.lookup("bar") != nil {
        t.common.error("Lookup returned non-nil value for undefined template bar")
    }
    t1.parse("{{define \"foo\"}}test{{end}}")
    if t1.lookup("foo") == nil {
        t.common.error("Lookup returned nil value for defined template")
    }
}

export function test_new(mutable t: &testing::T) {
    let (mutable t1, _) = new("test").parse("{{define \"test\"}}foo{{end}}")
    let t2 = t1.new("test")
    if t1.common != t2.common {
        t.common.errorf("t1 & t2 didn't share common struct; got %v != %v", t1.common, t2.common)
    }
    if t1.tree == nil {
        t.common.error("defined template got nil Tree")
    }
    if t2.tree != nil {
        t.common.error("undefined template got non-nil Tree")
    }
    let mutable contains_t1 = false
    for tmpl in t1.templates() {
        if tmpl == t2 {
            t.common.error("Templates included undefined template")
        }
        if tmpl == t1 {
            contains_t1 = true
        }
    }
    if not contains_t1 {
        t.common.error("Templates didn't include defined template")
    }
}

export function test_parse(mutable t: &testing::T) {
    let mutable t1 = new("test")
    {
        let (_, err) = t1.parse("{{define \"test\"}}{{end}}")
        if err != nil {
            t.common.fatalf("parsing test: %s", err)
        }
    }
    {
        let (_, err) = t1.parse("{{define \"test\"}}{{/* this is a comment */}}{{end}}")
        if err != nil {
            t.common.fatalf("parsing test: %s", err)
        }
    }
    {
        let (_, err) = t1.parse("{{define \"test\"}}foo{{end}}")
        if err != nil {
            t.common.fatalf("parsing test: %s", err)
        }
    }
}

export function test_empty_template(mutable t: &testing::T) {
    let cases: [struct { defn: [string], in: string, want: string }] = [
        struct { defn: [string], in: string, want: string } { defn: ["x", "y"], in: "", want: "y" },
        struct { defn: [string], in: string, want: string } { defn: [""], in: "once", want: "" },
        struct { defn: [string], in: string, want: string } { defn: ["", ""], in: "twice", want: "" },
        struct { defn: [string], in: string, want: string } { defn: ["{{.}}", "{{.}}"], in: "twice", want: "twice" },
        struct { defn: [string], in: string, want: string } { defn: ["{{/* a comment */}}", "{{/* a comment */}}"], in: "comment", want: "" },
        struct { defn: [string], in: string, want: string } { defn: ["{{.}}", ""], in: "twice", want: "" }
    ]
    for (i, c) in cases {
        let mutable root = new("root")
        let mutable m: &Template = nil
        let mutable err: Error = nil
        for d in c.defn {
            (m, err) = root.new(c.in).parse(d)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable buf = &strings::Builder {}
        {
            let err = m.execute(buf, c.in)
            if err != nil {
                t.common.error(i, err)
                continue
            }
        }
        if buf.string() != c.want {
            t.common.errorf("expected string %q: got %q", c.want, buf.string())
        }
    }
}

// Issue 19249 was a regression in 1.8 caused by the handling of empty
// templates added in that release, which got different answers depending
// on the order templates appeared in the internal map.
export function test_issue19294(mutable t: &testing::T) {
    let inlined = { "stylesheet": "{{define \"stylesheet\"}}stylesheet{{end}}", "xhtml": "{{block \"stylesheet\" .}}{{end}}" }
    let all = ["stylesheet", "xhtml"]
    {
        let mutable i = 0
        while i < 100 {
            let (mutable res, err) = new("title.xhtml").parse("{{template \"xhtml\" .}}")
            if err != nil {
                t.common.fatal(err)
            }
            for name in all {
                let (_, err) = res.new(name).parse(inlined[name])
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable buf = strings::Builder {}
            res.execute(&buf, 0)
            if buf.string() != "stylesheet" {
                t.common.fatalf("iteration %d: got %q; expected %q", i, buf.string(), "stylesheet")
            }
            i += 1
        }
    }
}

// Issue 48436
export function test_add_to_zero_template(mutable t: &testing::T) {
    let (tree, err) = parse::parse("c", CLONE_TEXT3, "", "", nil, builtins())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable tmpl = Template {}
    tmpl.add_parse_tree("x", tree["c"])
}
