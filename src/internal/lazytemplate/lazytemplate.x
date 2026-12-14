// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package lazytemplate is a thin wrapper over text/template, allowing the use
// of global template variables without forcing them to be parsed at init.

// Translated from go1.27.5 src/internal/lazytemplate/lazytemplate.go
module lazytemplate

import io
import os
import strings
import sync
import text.template

// Template is a wrapper around text/template.Template, where the underlying
// template will be parsed the first time it is needed.
export struct Template {
    name: string,
    text: string,
    once: sync::Once,
    tmpl: &template::Template,
}

function (mutable r: &Template).tp() -> &template::Template {
    r.once.do(r.build)
    return r.tmpl
}

function (mutable r: &Template).build() {
    r.tmpl = template::must(template::new(r.name).parse(r.text))
    (r.name, r.text) = ("", "")
}

export function (mutable r: &Template).execute(w: io::Writer, data: any) -> Error {
    return r.tp().execute(w, data)
}

let in_test = os::args.length() > 0 and strings::has_suffix(strings::trim_suffix(os::args[0], ".exe"), ".test")

// new creates a new lazy template, delaying the parsing work until it is first
// needed. If the code is being run as part of tests, the template parsing will
// happen immediately.
export function new(name: string, text: string) -> &Template {
    let mutable lt = &Template { name: name, text: text }
    if in_test {
        lt.tp()
    }
    return lt
}
