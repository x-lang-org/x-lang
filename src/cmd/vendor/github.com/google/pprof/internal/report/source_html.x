// Copyright 2014 Google Inc. All Rights Reserved.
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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/report/source_html.go
module report

import html.template

// add_source_templates adds templates used by PrintWebList to t.
export function add_source_templates(mutable t: &template::Template) {
    template::must(t.parse("{{define \"weblistcss\"}}" + WEBLIST_PAGE_CSS + "{{end}}"))
    template::must(t.parse("{{define \"weblistjs\"}}" + WEBLIST_PAGE_SCRIPT + "{{end}}"))
}

const WEBLIST_PAGE_CSS = "<style type=\"text/css\">\nbody #content{\nfont-family: sans-serif;\n}\nh1 {\n  font-size: 1.5em;\n}\n.legend {\n  font-size: 1.25em;\n}\n.line, .nop, .unimportant {\n  color: #aaaaaa;\n}\n.inlinesrc {\n  color: #000066;\n}\n.livesrc {\ncursor: pointer;\n}\n.livesrc:hover {\nbackground-color: #eeeeee;\n}\n.asm {\ncolor: #008800;\ndisplay: none;\n}\n</style>"

const WEBLIST_PAGE_SCRIPT = "<script type=\"text/javascript\">\nfunction pprof_toggle_asm(e) {\n  var target;\n  if (!e) e = window.event;\n  if (e.target) target = e.target;\n  else if (e.srcElement) target = e.srcElement;\n\n  if (target) {\n    var asm = target.nextSibling;\n    if (asm && asm.className == \"asm\") {\n      asm.style.display = (asm.style.display == \"block\" ? \"\" : \"block\");\n      e.preventDefault();\n      return false;\n    }\n  }\n}\n</script>"
