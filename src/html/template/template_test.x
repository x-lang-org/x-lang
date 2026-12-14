// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/template_test.go
module template_test

import bytes
import encoding.json
import html.template as .
import strings
import testing
import text.template.parse

export function test_template_clone(mutable t: &testing::T) {
    let mutable orig = new("name")
    let (mutable clone, mutable err) = orig.clone()
    if err != nil {
        t.common.fatal(err)
    }
    if clone.templates().length() != orig.templates().length() {
        t.common.fatalf("Invalid length of t.Clone().Templates()")
    }
    const WANT = "stuff"
    let mutable parsed = must(clone.parse(WANT))
    let mutable buf = strings::Builder {}
    err = parsed.execute(&buf, nil)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = buf.string()
        if got != WANT {
            t.common.fatalf("got %q; want %q", got, WANT)
        }
    }
}

export function test_redefine_non_empty_after_execution(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "foo")
    c.must_execute(c.root, nil, "foo")
    c.must_not_parse(c.root, "bar")
}

export function test_redefine_empty_after_execution(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "")
    c.must_execute(c.root, nil, "")
    c.must_not_parse(c.root, "foo")
    c.must_execute(c.root, nil, "")
}

export function test_redefine_after_non_execution(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "{{if .}}<{{template \"X\"}}>{{end}}{{define \"X\"}}foo{{end}}")
    c.must_execute(c.root, 0, "")
    c.must_not_parse(c.root, "{{define \"X\"}}bar{{end}}")
    c.must_execute(c.root, 1, "&lt;foo>")
}

export function test_redefine_after_named_execution(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "<{{template \"X\" .}}>{{define \"X\"}}foo{{end}}")
    c.must_execute(c.root, nil, "&lt;foo>")
    c.must_not_parse(c.root, "{{define \"X\"}}bar{{end}}")
    c.must_execute(c.root, nil, "&lt;foo>")
}

export function test_redefine_nested_by_name_after_execution(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "{{define \"X\"}}foo{{end}}")
    c.must_execute(c.lookup("X"), nil, "foo")
    c.must_not_parse(c.root, "{{define \"X\"}}bar{{end}}")
    c.must_execute(c.lookup("X"), nil, "foo")
}

export function test_redefine_nested_by_template_after_execution(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "{{define \"X\"}}foo{{end}}")
    c.must_execute(c.lookup("X"), nil, "foo")
    c.must_not_parse(c.lookup("X"), "bar")
    c.must_execute(c.lookup("X"), nil, "foo")
}

export function test_redefine_safety(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "<html><a href=\"{{template \"X\"}}\">{{define \"X\"}}{{end}}")
    c.must_execute(c.root, nil, "<html><a href=\"\">")
    c.must_not_parse(c.root, "{{define \"X\"}}\" bar=\"baz{{end}}")
    c.must_execute(c.root, nil, "<html><a href=\"\">")
}

export function test_redefine_top_use(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "{{template \"X\"}}{{.}}{{define \"X\"}}{{end}}")
    c.must_execute(c.root, 42, "42")
    c.must_not_parse(c.root, "{{define \"X\"}}<script>{{end}}")
    c.must_execute(c.root, 42, "42")
}

export function test_redefine_other_parsers(mutable t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "")
    c.must_execute(c.root, nil, "")
    {
        let (_, err) = c.root.parse_files("no.template")
        if err == nil or not strings::contains(err.error(), "Execute") {
            t.common.errorf("ParseFiles: %v\nwanted error about already having Executed", err)
        }
    }
    {
        let (_, err) = c.root.parse_glob("*.no.template")
        if err == nil or not strings::contains(err.error(), "Execute") {
            t.common.errorf("ParseGlob: %v\nwanted error about already having Executed", err)
        }
    }
    {
        let (_, err) = c.root.add_parse_tree("t1", c.root.tree)
        if err == nil or not strings::contains(err.error(), "Execute") {
            t.common.errorf("AddParseTree: %v\nwanted error about already having Executed", err)
        }
    }
}

export function test_numbers(t: &testing::T) {
    let mutable c = new_test_case(t)
    c.must_parse(c.root, "{{print 1_2.3_4}} {{print 0x0_1.e_0p+02}}")
    c.must_execute(c.root, nil, "12.34 7.5")
}

export function test_strings_in_scripts_with_json_content_type_are_correctly_escaped(mutable t: &testing::T) {
    let tests: [struct { name: string, in: string }] = [
        struct { name: string, in: string } { name: "empty", in: "" },
        struct { name: string, in: string } { name: "invalid", in: (-1) as character as string },
        struct { name: string, in: string } { name: "null", in: "\u0000" },
        struct { name: string, in: string } { name: "unit separator", in: "\u001F" },
        struct { name: string, in: string } { name: "tab", in: "\t" },
        struct { name: string, in: string } { name: "gt and lt", in: "<>" },
        struct { name: string, in: string } { name: "quotes", in: "'\"" },
        struct { name: string, in: string } { name: "ASCII letters", in: "ASCII letters" },
        struct { name: string, in: string } { name: "Unicode", in: "ʕ⊙ϖ⊙ʔ" },
        struct { name: string, in: string } { name: "Pizza", in: "🍕" }
    ]
    const PREFIX = "<script type=\"application/ld+json\">"
    const SUFFIX = "</script>"
    const TEMPL = PREFIX + "\"{{.}}\"" + SUFFIX
    let mutable tpl = must(new("JS string is JSON string").parse(TEMPL))
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            {
                let err = tpl.execute(&buf, tt.in)
                if err != nil {
                    t.common.fatalf("Cannot render template: %v", err)
                }
            }
            let trimmed = bytes::trim_suffix(bytes::trim_prefix(buf.bytes(), PREFIX as [byte]), SUFFIX as [byte])
            let mutable got: string = ""
            {
                let err = json::unmarshal(trimmed, &got)
                if err != nil {
                    t.common.fatalf("Cannot parse JS string %q as JSON: %v", trimmed[1..<trimmed.length() - 1], err)
                }
            }
            if got != tt.in {
                t.common.errorf("Serialization changed the string value: got %q want %q", got, tt.in)
            }
        })
    }
}

export function test_skip_escape_comments(mutable t: &testing::T) {
    let mutable c = new_test_case(t)
    let mutable tr = parse::new("root")
    tr.mode = parse::PARSE_COMMENTS
    let (new_t, mutable err) = tr.parse("{{/* A comment */}}{{ 1 }}{{/* Another comment */}}", "", "", ({string: &parse::Tree})::new())
    if err != nil {
        t.common.fatalf("Cannot parse template text: %v", err)
    }
    (c.root, err) = c.root.add_parse_tree("root", new_t)
    if err != nil {
        t.common.fatalf("Cannot add parse tree to template: %v", err)
    }
    c.must_execute(c.root, nil, "1")
}

struct TestCase {
    t: &testing::T,
    root: &Template,
}

function new_test_case(t: &testing::T) -> &TestCase {
    return &TestCase { t: t, root: new("root") }
}

function (mutable c: &TestCase).lookup(name: string) -> &Template {
    return c.root.lookup(name)
}

function (mutable c: &TestCase).must_parse(mutable t: &Template, text: string) {
    let (_, err) = t.parse(text)
    if err != nil {
        c.t.common.fatalf("parse: %v", err)
    }
}

function (mutable c: &TestCase).must_not_parse(mutable t: &Template, text: string) {
    let (_, err) = t.parse(text)
    if err == nil {
        c.t.common.fatalf("parse: unexpected success")
    }
}

function (mutable c: &TestCase).must_execute(mutable t: &Template, val: any, want: string) {
    let mutable buf = strings::Builder {}
    let err = t.execute(&buf, val)
    if err != nil {
        c.t.common.fatalf("execute: %v", err)
    }
    if buf.string() != want {
        c.t.common.fatalf("template output:\n%s\nwant:\n%s", buf.string(), want)
    }
}
