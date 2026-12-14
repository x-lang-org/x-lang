// run
//x:build !nacl && !js && !wasip1 && !android && !gccgo
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16037_run.x
module main

import bytes
import fmt
import html.template
import io.ioutil
import log
import os
import os.exec
import path.filepath

let tmpl = template::must(template::new("main").parse("\npackage main\n\ntype T struct {\n    {{range .Names}}\n\t{{.Name}} *string\n\t{{end}}\n}\n\n{{range .Names}}\nfunc (t *T) Get{{.Name}}() string {\n\tif t.{{.Name}} == nil {\n\t\treturn \"\"\n\t}\n\treturn *t.{{.Name}}\n}\n{{end}}\n\nfunc main() {}\n"))

function main() {
    const N = 5000
    struct Name {
        export name: string,
    }
    let mutable t = struct { export names: [Name] } {}
    {
        let mutable i = 0
        while i < N {
            t.names = t.names.appending(Name { name: fmt::sprintf("H%06X", i) })
            i += 1
        }
    }
    let mutable buf = &bytes::Buffer {}
    {
        let err = tmpl.execute(buf, t)
        if err != nil {
            log::fatal(err)
        }
    }
    let (dir, mutable err) = ioutil::temp_dir("", "issue16037-")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(dir)
    let path = filepath::join(dir, "ridiculous_number_of_fields.go")
    {
        let err = ioutil::write_file(path, buf.bytes(), 0o664)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable out: [byte] = nil
    (out, err) = exec::command("go", "build", "-o=" + filepath::join(dir, "out"), path).combined_output()
    if err != nil {
        log::fatalf("build failed: %v\n%s", err, out)
    }
}
