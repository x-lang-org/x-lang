// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/text/template/examplefunc_test.x
module template_test

import log
import os
import strings
import text.template

// This example demonstrates a custom function to process template text.
// It installs the strings.Title function and uses it to
// Make Title Text Look Good In Our Template's Output.
export function example_template_func() {
    let func_map: template::FuncMap = { "title": strings::title }
    // A simple template definition to test our function.
    // We print the input text several ways:
    // - the original
    // - title-cased
    // - title-cased and then printed with %q
    // - printed with %q and then title-cased.
    const TEMPLATE_TEXT = "\nInput: {{printf \"%q\" .}}\nOutput 0: {{title .}}\nOutput 1: {{title . | printf \"%q\"}}\nOutput 2: {{printf \"%q\" . | title}}\n"
    let (mutable tmpl, mutable err) = template::new("titleTest").funcs(func_map).parse(TEMPLATE_TEXT)
    if err != nil {
        log::fatalf("parsing: %s", err)
    }
    err = tmpl.execute(os::stdout, "the go programming language")
    if err != nil {
        log::fatalf("execution: %s", err)
    }
}

// This example demonstrates registering two custom template functions
// and how to overwrite one of the functions after the template has been
// parsed. Overwriting can be used, for example, to alter the operation
// of cloned templates.
export function example_template_funcs() {
    // Define a simple template to test the functions.
    const TMPL = "{{ . | lower | repeat }}"
    let func_map: template::FuncMap = { "lower": strings::to_lower, "repeat": function(s: string) -> string {
        return strings::repeat(s, 2)
    } }
    let (mutable parsed_tmpl, err) = template::new("t").funcs(func_map).parse(TMPL)
    if err != nil {
        log::fatal(err)
    }
    {
        let err = parsed_tmpl.execute(os::stdout, "ABC\n")
        if err != nil {
            log::fatal(err)
        }
    }
    parsed_tmpl.funcs({ "repeat": function(s: string) -> string {
        return strings::repeat(s, 3)
    } })
    {
        let err = parsed_tmpl.execute(os::stdout, "DEF\n")
        if err != nil {
            log::fatal(err)
        }
    }
}

// This example demonstrates how to use "if".
export function example_template_if() {
    struct Book {
        export stars: float32,
        export name: string,
    }
    let (mutable tpl, mutable err) = template::new("book").parse("{{ if (gt .stars 4.0) }}\"{{.name }}\" is a great book.{{ else }}\"{{.name}}\" is not a great book.{{ end }}")
    if err != nil {
        log::fatalf("failed to parse template: %s", err)
    }
    let b = &Book { stars: 4.9, name: "Good Night, Gopher" }
    err = tpl.execute(os::stdout, b)
    if err != nil {
        log::fatalf("failed to execute template: %s", err)
    }
}
