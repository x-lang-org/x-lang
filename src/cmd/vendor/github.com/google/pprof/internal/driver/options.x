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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/options.go
module driver

import bufio
import fmt
import io
import os
import strings
import "github.com/google/pprof/internal/binutils"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/internal/symbolizer"
import "github.com/google/pprof/internal/transport"

// set_defaults returns a new plugin.Options with zero fields sets to
// sensible defaults.
function set_defaults(o: &plugin::Options) -> &plugin::Options {
    let mutable d = &plugin::Options {}
    if o != nil {
        *d = *o
    }
    if d.writer == nil {
        d.writer = Oswriter {}
    }
    if d.flagset == nil {
        d.flagset = &GoFlags {}
    }
    if d.obj == nil {
        d.obj = &binutils::Binutils {}
    }
    if d.ui == nil {
        d.ui = &StdUI { r: bufio::new_reader(os::stdin) }
    }
    if d.http_transport == nil {
        d.http_transport = transport::new(d.flagset)
    }
    if d.sym == nil {
        d.sym = &symbolizer::Symbolizer { obj: d.obj, ui: d.ui, transport: d.http_transport }
    }
    return d
}

struct StdUI {
    r: &bufio::Reader,
}

export function (mutable ui: &StdUI).read_line(prompt: string) -> (string, Error) {
    os::stdout.write_string(prompt)
    return ui.r.read_string('\n')
}

export function (mutable ui: &StdUI).print(args: [any]...) {
    ui.fprint(os::stderr, args)
}

export function (mutable ui: &StdUI).print_err(args: [any]...) {
    ui.fprint(os::stderr, args)
}

export function (ui: &StdUI).is_terminal() -> boolean {
    return false
}

export function (ui: &StdUI).want_browser() -> boolean {
    return true
}

export function (ui: &StdUI).set_auto_complete(_: (string) -> string) {
}

function (ui: &StdUI).fprint(mutable f: &os::File, args: [any]) {
    let mutable text = fmt::sprint(args...)
    if not strings::has_suffix(text, "\n") {
        text += "\n"
    }
    f.write_string(text)
}

// Oswriter implements the Writer interface using a regular file.
struct Oswriter {}

export function (Oswriter).open(name: string) -> (io::WriteCloser, Error) {
    let (f, err) = os::create(name)
    return (f, err)
}
