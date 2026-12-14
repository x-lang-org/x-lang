// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/example_test.go
module template_test

import log
import os
import strings
import text.template

export function example_template() {
    // Define a template.
    const LETTER = "\nDear {{.Name}},\n{{if .Attended}}\nIt was a pleasure to see you at the wedding.\n{{- else}}\nIt is a shame you couldn't make it to the wedding.\n{{- end}}\n{{with .Gift -}}\nThank you for the lovely {{.}}.\n{{end}}\nBest wishes,\nJosie\n"
    // Prepare some data to insert into the template.
    struct Recipient {
        export name: string,
        export gift: string,
        export attended: boolean,
    }
    let recipients: [Recipient] = [Recipient { name: "Aunt Mildred", gift: "bone china tea set", attended: true }, Recipient { name: "Uncle John", gift: "moleskin pants", attended: false }, Recipient { name: "Cousin Rodney", gift: "", attended: false }]
    let mutable t = template::must(template::new("letter").parse(LETTER))
    for r in recipients {
        let err = t.execute(os::stdout, r)
        if err != nil {
            log::println("executing template:", err)
        }
    }
}

export function example_template_block() {
    const MASTER = "Names:{{block \"list\" .}}{{\"\\n\"}}{{range .}}{{println \"-\" .}}{{end}}{{end}}"
    const OVERLAY = "{{define \"list\"}} {{join . \", \"}}{{end}} "
    let funcs = { "join": strings::join }
    let guardians = ["Gamora", "Groot", "Nebula", "Rocket", "Star-Lord"]
    let (mutable master_tmpl, mutable err) = template::new("master").funcs(funcs).parse(MASTER)
    if err != nil {
        log::fatal(err)
    }
    let mutable overlay_tmpl: &template::Template = nil
    (overlay_tmpl, err) = template::must(master_tmpl.clone()).parse(OVERLAY)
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
