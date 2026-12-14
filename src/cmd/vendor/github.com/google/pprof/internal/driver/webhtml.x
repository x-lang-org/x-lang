// Copyright 2017 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/webhtml.go
module driver

import embed
import fmt
import html.template
import os
import sync
import "github.com/google/pprof/internal/report"

let mutable html_templates: &template::Template = nil

let mutable html_template_init = sync::Once {}

// get_html_templates returns the set of HTML templates used by pprof,
// initializing them if necessary.
function get_html_templates() -> &template::Template {
    html_template_init.do(function() {
        html_templates = template::new("templategroup")
        add_templates(html_templates)
        report::add_source_templates(html_templates)
    })
    return html_templates
}

//go:embed html
let mutable embedded_files = embed::FS {}

// add_templates adds a set of template definitions to templates.
function add_templates(mutable templates: &template::Template) {
    let load_file = function(fname: string) -> string {
        let (data, err) = embedded_files.read_file(fname)
        if err != nil {
            fmt::fprintf(os::stderr, "internal/driver: embedded file %q not found\n", fname)
            os::exit(1)
        }
        return data as string
    }
    let load_css = function(fname: string) -> string {
        return "<style type=\"text/css\">" + "\n" + load_file(fname) + "</style>" + "\n"
    }
    let load_js = function(fname: string) -> string {
        return "<script>" + "\n" + load_file(fname) + "</script>" + "\n"
    }
    let def = function(name: string, contents: string) {
        let mutable sub = template::new(name)
        template::must(sub.parse(contents))
        template::must(templates.add_parse_tree(name, sub.tree))
    }
    def("css", load_css("html/common.css"))
    def("header", load_file("html/header.html"))
    def("graph", load_file("html/graph.html"))
    def("graph_css", load_css("html/graph.css"))
    def("script", load_js("html/common.js"))
    def("top", load_file("html/top.html"))
    def("sourcelisting", load_file("html/source.html"))
    def("plaintext", load_file("html/plaintext.html"))
    def("stacks", load_file("html/stacks.html"))
    def("stacks_css", load_css("html/stacks.css"))
    def("stacks_js", load_js("html/stacks.js"))
}
