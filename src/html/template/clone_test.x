// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/clone_test.go
module template

import errors
import fmt
import io
import strings
import sync
import testing
import text.template.parse

export function test_add_parse_tree_html(mutable t: &testing::T) {
    let mutable root = must(new("root").parse("{{define \"a\"}} {{.}} {{template \"b\"}} {{.}} \"></a>{{end}}"))
    let (tree, mutable err) = parse::parse("t", "{{define \"b\"}}<a href=\"{{end}}", "", "", nil, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable added = must(root.add_parse_tree("b", tree["b"]))
    let mutable b = &strings::Builder {}
    err = added.execute_template(b, "a", "1>0")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = b.string()
        let want = " 1&gt;0 <a href=\" 1%3e0 \"></a>"
        if got != want {
            t.common.errorf("got %q want %q", got, want)
        }
    }
}

export function test_clone(mutable t: &testing::T) {
    // The {{.}} will be executed with data "<i>*/" in different contexts.
    // In the t0 template, it will be in a text context.
    // In the t1 template, it will be in a URL context.
    // In the t2 template, it will be in a JavaScript context.
    // In the t3 template, it will be in a CSS context.
    const TMPL = "{{define \"a\"}}{{template \"lhs\"}}{{.}}{{template \"rhs\"}}{{end}}"
    let mutable b = &strings::Builder {}
    let mutable t0 = must(new("t0").parse(TMPL))
    let mutable t1 = must(t0.clone())
    must(t1.parse("{{define \"lhs\"}} <a href=\" {{end}}"))
    must(t1.parse("{{define \"rhs\"}} \"></a> {{end}}"))
    b.reset()
    {
        let err = t1.execute_template(b, "a", "<i>*/")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = b.string()
        let want = " <a href=\" %3ci%3e*/ \"></a> "
        if got != want {
            t.common.errorf("t1: got %q want %q", got, want)
        }
    }
    let mutable t2 = must(t0.clone())
    must(t2.parse("{{define \"lhs\"}} <p onclick=\"javascript: {{end}}"))
    must(t2.parse("{{define \"rhs\"}} \"></p> {{end}}"))
    b.reset()
    {
        let err = t2.execute_template(b, "a", "<i>*/")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = b.string()
        let want = " <p onclick=\"javascript: &#34;\\u003ci\\u003e*/&#34; \"></p> "
        if got != want {
            t.common.errorf("t2: got %q want %q", got, want)
        }
    }
    let mutable t3 = must(t0.clone())
    must(t3.parse("{{define \"lhs\"}} <style> {{end}}"))
    must(t3.parse("{{define \"rhs\"}} </style> {{end}}"))
    must(t0.parse("{{define \"lhs\"}} ( {{end}}"))
    must(t0.parse("{{define \"rhs\"}} ) {{end}}"))
    let mutable t4 = must(t0.clone())
    {
        let (_, err) = t4.parse("{{define \"lhs\"}} OK {{end}}")
        if err != nil {
            t.common.errorf("redefine \"lhs\": got err %v want nil", err)
        }
    }
    {
        let (_, err) = t1.clone()
        if err == nil {
            t.common.error("cloning t1: got nil err want non-nil")
        }
    }
    {
        let (_, err) = t1.parse("{{define \"lhs\"}} OK {{end}}")
        if err == nil {
            t.common.error("redefine \"lhs\": got nil err want non-nil")
        }
    }
    b.reset()
    {
        let err = t0.execute_template(b, "a", "<i>*/")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = b.string()
        let want = " ( &lt;i&gt;*/ ) "
        if got != want {
            t.common.errorf("t0: got %q want %q", got, want)
        }
    }
    {
        let (_, err) = t0.clone()
        if err == nil {
            t.common.error("t0.Clone(): got nil err want non-nil")
        }
    }
    {
        let (_, err) = t0.lookup("a").clone()
        if err == nil {
            t.common.error("t0.Lookup(\"a\").Clone(): got nil err want non-nil")
        }
    }
    {
        let (_, err) = t0.lookup("lhs").clone()
        if err == nil {
            t.common.error("t0.Lookup(\"lhs\").Clone(): got nil err want non-nil")
        }
    }
    b.reset()
    {
        let err = t3.execute_template(b, "a", "<i>*/")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = b.string()
        let want = " <style> ZgotmplZ </style> "
        if got != want {
            t.common.errorf("t3: got %q want %q", got, want)
        }
    }
}

export function test_templates(mutable t: &testing::T) {
    let names = ["t0", "a", "lhs", "rhs"]
    // Some template definitions borrowed from TestClone.
    const TMPL = "\n\t\t{{define \"a\"}}{{template \"lhs\"}}{{.}}{{template \"rhs\"}}{{end}}\n\t\t{{define \"lhs\"}} <a href=\" {{end}}\n\t\t{{define \"rhs\"}} \"></a> {{end}}"
    let mutable t0 = must(new("t0").parse(TMPL))
    let templates = t0.templates()
    if templates.length() != names.length() {
        t.common.errorf("expected %d templates; got %d", names.length(), templates.length())
    }
    for name in names {
        let mutable found = false
        for tmpl in templates {
            if name == tmpl.text.name() {
                found = true
                break
            }
        }
        if not found {
            t.common.error("could not find template", name)
        }
    }
}

// This used to crash; https://golang.org/issue/3281
export function test_clone_crash(t: &testing::T) {
    let mutable t1 = new("all")
    must(t1.new("t1").parse("{{define \"foo\"}}foo{{end}}"))
    t1.clone()
}

// Ensure that this guarantee from the docs is upheld:
// "Further calls to Parse in the copy will add templates
// to the copy but not to the original."
export function test_clone_then_parse(mutable t: &testing::T) {
    let mutable t0 = must(new("t0").parse("{{define \"a\"}}{{template \"embedded\"}}{{end}}"))
    let mutable t1 = must(t0.clone())
    must(t1.parse("{{define \"embedded\"}}t1{{end}}"))
    if t0.templates().length() + 1 != t1.templates().length() {
        t.common.error("adding a template to a clone added it to the original")
    }
    let err = t0.execute_template(io::discard, "a", nil)
    if err == nil {
        t.common.error("expected 'no such template' error")
    }
}

// https://golang.org/issue/5980
export function test_func_map_works_after_clone(mutable t: &testing::T) {
    let funcs = { "customFunc": function() -> (string, Error) {
        return ("", errors::new("issue5980"))
    } }
    let mutable uncloned = must(new("").funcs(funcs).parse("{{customFunc}}"))
    let want_err = uncloned.execute(io::discard, nil)
    let mutable to_clone = must(new("").funcs(funcs).parse("{{customFunc}}"))
    let mutable cloned = must(to_clone.clone())
    let got_err = cloned.execute(io::discard, nil)
    if want_err.error() != got_err.error() {
        t.common.errorf("clone error message mismatch want %q got %q", want_err, got_err)
    }
}

// https://golang.org/issue/16101
export function test_template_clone_execute_race(t: &testing::T) {
    const INPUT = "<title>{{block \"a\" .}}a{{end}}</title><body>{{block \"b\" .}}b{{end}}<body>"
    const OVERLAY = "{{define \"b\"}}A{{end}}"
    let mutable outer = must(new("outer").parse(INPUT))
    let mutable tmpl = must(must(outer.clone()).parse(OVERLAY))
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 10 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                {
                    let mutable i = 0
                    while i < 100 {
                        {
                            let err = tmpl.execute(io::discard, "data")
                            if err != nil {
                                panic(err)
                            }
                        }
                        i += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_template_clone_lookup(mutable t: &testing::T) {
    let mutable tmpl = must(new("x").parse("a"))
    tmpl = must(tmpl.clone())
    if tmpl.lookup(tmpl.name()) != tmpl {
        t.common.error("after Clone, tmpl.Lookup(tmpl.Name()) != tmpl")
    }
}

export function test_clone_growth(mutable t: &testing::T) {
    let mutable tmpl = must(new("root").parse("<title>{{block \"B\". }}Arg{{end}}</title>"))
    tmpl = must(tmpl.clone())
    must(tmpl.parse("{{define \"B\"}}Text{{end}}"))
    {
        let mutable i = 0
        while i < 10 {
            tmpl.execute(io::discard, nil)
            i += 1
        }
    }
    if tmpl.defined_templates().length() > 200 {
        t.common.fatalf("too many templates: %v", tmpl.defined_templates().length())
    }
}

// https://golang.org/issue/17735
export function test_clone_redefined_name(mutable t: &testing::T) {
    const BASE = "\n{{ define \"a\" -}}<title>{{ template \"b\" . -}}</title>{{ end -}}\n{{ define \"b\" }}{{ end -}}\n"
    const PAGE = "{{ template \"a\" . }}"
    let mutable t1 = must(new("a").parse(BASE))
    {
        let mutable i = 0
        while i < 2 {
            let mutable t2 = must(t1.clone())
            t2 = must(t2.new(fmt::sprintf("%d", i)).parse(PAGE))
            let err = t2.execute(io::discard, nil)
            if err != nil {
                t.common.fatal(err)
            }
            i += 1
        }
    }
}

// Issue 24791.
export function test_clone_pipe(mutable t: &testing::T) {
    let mutable a = must(new("a").parse("{{define \"a\"}}{{range $v := .A}}{{$v}}{{end}}{{end}}"))
    let mutable data = struct { export a: [string] } { a: ["hi"] }
    let mutable b = must(a.clone())
    let mutable buf = strings::Builder {}
    {
        let err = b.execute(&buf, &data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = buf.string()
        let want = "hi"
        if got != want {
            t.common.errorf("got %q want %q", got, want)
        }
    }
}
