// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/examplefiles_test.go
module template_test

import io
import log
import os
import path.filepath
import text.template

// TemplateFile defines the contents of a template to be stored in a file, for testing.
struct TemplateFile {
    name: string,
    contents: string,
}

function create_test_dir(files: [TemplateFile]) -> string {
    let (dir, err) = os::mkdir_temp("", "template")
    if err != nil {
        log::fatal(err)
    }
    for file in files {
        let (mutable f, mutable err) = os::create(filepath::join(dir, file.name))
        if err != nil {
            log::fatal(err)
        }
        defer f.close()
        (_, err) = io::write_string(f, file.contents)
        if err != nil {
            log::fatal(err)
        }
    }
    return dir
}

// Here we demonstrate loading a set of templates from a directory.
export function example_template_glob() {
    let dir = create_test_dir([TemplateFile { name: "T0.tmpl", contents: "T0 invokes T1: ({{template \"T1\"}})" }, TemplateFile { name: "T1.tmpl", contents: "{{define \"T1\"}}T1 invokes T2: ({{template \"T2\"}}){{end}}" }, TemplateFile { name: "T2.tmpl", contents: "{{define \"T2\"}}This is T2{{end}}" }])
    defer os::remove_all(dir)
    let pattern = filepath::join(dir, "*.tmpl")
    let mutable tmpl = template::must(template::parse_glob(pattern))
    let err = tmpl.execute(os::stdout, nil)
    if err != nil {
        log::fatalf("template execution: %s", err)
    }
}

// Here we demonstrate loading a set of templates from files in different directories
export function example_template_parsefiles() {
    let dir1 = create_test_dir([TemplateFile { name: "T1.tmpl", contents: "T1 invokes T2: ({{template \"T2\"}})" }])
    let dir2 = create_test_dir([TemplateFile { name: "T2.tmpl", contents: "{{define \"T2\"}}This is T2{{end}}" }])
    defer function(dirs: [string]...) {
        for dir in dirs {
            os::remove_all(dir)
        }
    }(dir1, dir2)
    let paths = [filepath::join(dir1, "T1.tmpl"), filepath::join(dir2, "T2.tmpl")]
    let mutable tmpl = template::must(template::parse_files(paths...))
    let err = tmpl.execute(os::stdout, nil)
    if err != nil {
        log::fatalf("template execution: %s", err)
    }
}

// This example demonstrates one way to share some templates
// and use them in different contexts. In this variant we add multiple driver
// templates by hand to an existing bundle of templates.
export function example_template_helpers() {
    let dir = create_test_dir([TemplateFile { name: "T1.tmpl", contents: "{{define \"T1\"}}T1 invokes T2: ({{template \"T2\"}}){{end}}" }, TemplateFile { name: "T2.tmpl", contents: "{{define \"T2\"}}This is T2{{end}}" }])
    defer os::remove_all(dir)
    let pattern = filepath::join(dir, "*.tmpl")
    let mutable templates = template::must(template::parse_glob(pattern))
    let (_, mutable err) = templates.parse("{{define `driver1`}}Driver 1 calls T1: ({{template `T1`}})\n{{end}}")
    if err != nil {
        log::fatal("parsing driver1: ", err)
    }
    (_, err) = templates.parse("{{define `driver2`}}Driver 2 calls T2: ({{template `T2`}})\n{{end}}")
    if err != nil {
        log::fatal("parsing driver2: ", err)
    }
    err = templates.execute_template(os::stdout, "driver1", nil)
    if err != nil {
        log::fatalf("driver1 execution: %s", err)
    }
    err = templates.execute_template(os::stdout, "driver2", nil)
    if err != nil {
        log::fatalf("driver2 execution: %s", err)
    }
}

// This example demonstrates how to use one group of driver
// templates with distinct sets of helper templates.
export function example_template_share() {
    let dir = create_test_dir([TemplateFile { name: "T0.tmpl", contents: "T0 ({{.}} version) invokes T1: ({{template `T1`}})\n" }, TemplateFile { name: "T1.tmpl", contents: "{{define \"T1\"}}T1 invokes T2: ({{template \"T2\"}}){{end}}" }])
    defer os::remove_all(dir)
    let pattern = filepath::join(dir, "*.tmpl")
    let mutable drivers = template::must(template::parse_glob(pattern))
    let (mutable first, mutable err) = drivers.clone()
    if err != nil {
        log::fatal("cloning helpers: ", err)
    }
    (_, err) = first.parse("{{define `T2`}}T2, version A{{end}}")
    if err != nil {
        log::fatal("parsing T2: ", err)
    }
    let mutable second: &template::Template = nil
    (second, err) = drivers.clone()
    if err != nil {
        log::fatal("cloning drivers: ", err)
    }
    (_, err) = second.parse("{{define `T2`}}T2, version B{{end}}")
    if err != nil {
        log::fatal("parsing T2: ", err)
    }
    err = second.execute_template(os::stdout, "T0.tmpl", "second")
    if err != nil {
        log::fatalf("second execution: %s", err)
    }
    err = first.execute_template(os::stdout, "T0.tmpl", "first")
    if err != nil {
        log::fatalf("first: execution: %s", err)
    }
}
