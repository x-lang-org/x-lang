// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/html/template/example_test.x
module template_test

import fmt
import html.template
import log
import os
import strings

export function example() {
    const TPL = "\n<!DOCTYPE html>\n<html>\n\t<head>\n\t\t<meta charset=\"UTF-8\">\n\t\t<title>{{.title}}</title>\n\t</head>\n\t<body>\n\t\t{{range .items}}<div>{{ . }}</div>{{else}}<div><strong>no rows</strong></div>{{end}}\n\t</body>\n</html>"
    let check = function(err: Error) {
        if err != nil {
            log::fatal(err)
        }
    }
    let (mutable t, mutable err) = template::new("webpage").parse(TPL)
    check(err)
    let data = struct { export title: string, export items: [string] } { title: "My page", items: ["My photos", "My blog"] }
    err = t.execute(os::stdout, data)
    check(err)
    let no_items = struct { export title: string, export items: [string] } { title: "My another page", items: ([string])::with_length(0) }
    err = t.execute(os::stdout, no_items)
    check(err)
}

export function example_autoescaping() {
    let check = function(err: Error) {
        if err != nil {
            log::fatal(err)
        }
    }
    let (mutable t, mutable err) = template::new("foo").parse("{{define \"T\"}}Hello, {{.}}!{{end}}")
    check(err)
    err = t.execute_template(os::stdout, "T", "<script>alert('you have been pwned')</script>")
    check(err)
}

export function example_escape() {
    const S = "\"Fran & Freddie's Diner\" <tasty@example.com>"
    let v: [any] = ["\"Fran & Freddie's Diner\"", ' ', "<tasty@example.com>"]
    fmt::println(template::html_escape_string(S))
    template::html_escape(os::stdout, S as [byte])
    fmt::fprintln(os::stdout, "")
    fmt::println(template::html_escaper(v...))
    fmt::println(template::js_escape_string(S))
    template::js_escape(os::stdout, S as [byte])
    fmt::fprintln(os::stdout, "")
    fmt::println(template::js_escaper(v...))
    fmt::println(template::url_query_escaper(v...))
}

export function example_template_delims() {
    const TEXT = "<<.greeting>> {{.name}}"
    let data = struct { export greeting: string, export name: string } { greeting: "Hello", name: "Joe" }
    let mutable t = template::must(template::new("tpl").delims("<<", ">>").parse(TEXT))
    let err = t.execute(os::stdout, data)
    if err != nil {
        log::fatal(err)
    }
}

export function example_template_block() {
    const MASTER = "Names:{{block \"list\" .}}{{\"\\n\"}}{{range .}}{{println \"-\" .}}{{end}}{{end}}"
    const OVERLAY = "{{define \"list\"}} {{join . \", \"}}{{end}} "
    let funcs: template::FuncMap = { "join": strings::join }
    let guardians = ["Gamora", "Groot", "Nebula", "Rocket", "Star-Lord"]
    let (mutable master_tmpl, mutable err) = template::new("master").funcs(funcs).parse(MASTER)
    if err != nil {
        log::fatal(err)
    }
    let (mutable overlay_tmpl, _re_0_1) = template::must(master_tmpl.clone()).parse(OVERLAY)
    err = _re_0_1
    if err != nil {
        log::fatal(err)
    }
    {
        let err = master_tmpl.execute(os::stdout, guardians)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = overlay_tmpl.execute(os::stdout, guardians)
        if err != nil {
            log::fatal(err)
        }
    }
}
