// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests for multiple-template execution, copied from text/template.

// Translated from go1.27.5 src/html/template/multi_test.go
module template

import archive.zip
import os
import strings
import testing
import text.template.parse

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

export function test_parse_zip_fs(mutable t: &testing::T) {
    let (z, mutable err) = zip::open_reader("testdata/fs.zip")
    if err != nil {
        t.common.fatalf("error parsing zip: %v", err)
    }
    let mutable template: &Template = nil
    (template, err) = new("root").parse_fs(z, "tmpl*.tmpl")
    if err != nil {
        t.common.fatalf("error parsing files: %v", err)
    }
    test_execute_inner(template_file_exec_tests, template, t)
}

const CLONE_TEXT1 = "{{define \"a\"}}{{template \"b\"}}{{template \"c\"}}{{end}}"

const CLONE_TEXT2 = "{{define \"b\"}}b{{end}}"

const CLONE_TEXT3 = "{{define \"c\"}}root{{end}}"

const CLONE_TEXT4 = "{{define \"c\"}}clone{{end}}"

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
    t.common.skip("broken on html/template")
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
        struct { defn: [string], in: string, want: string } { defn: ["{{.}}", ""], in: "twice", want: "twice" }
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
