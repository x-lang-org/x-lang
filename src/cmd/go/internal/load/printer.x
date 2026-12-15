// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/load/printer.x
module load

import cmd.go.internal.base
import cmd.go.internal.cfg
import encoding.json
import fmt
import io
import os
import strings
import sync

// A Printer reports output about a Package.
export interface Printer {
    function printf(pkg: &Package, format: string, args: [any]...)
    function errorf(pkg: &Package, format: string, args: [any]...)
}

// default_printer returns the default Printer.
export function default_printer() -> Printer {
    return default_printer_inner()
}

let default_printer_inner = sync::once_value(function() -> Printer {
    if cfg::build_json {
        return new_json_printer(os::stdout)
    }
    return &TextPrinter { writer: os::stderr }
})

function ensure_newline(s: string) -> string {
    if s == "" {
        return ""
    }
    if strings::has_suffix(s, "\n") {
        return s
    }
    return s + "\n"
}

// A TextPrinter emits text format output to Writer.
export struct TextPrinter {
    export writer: io::Writer,
}

export function (p: &TextPrinter).printf(_: &Package, format: string, args: [any]...) {
    fmt::fprintf(p.writer, format, args...)
}

export function (p: &TextPrinter).errorf(_: &Package, format: string, args: [any]...) {
    fmt::fprint(p.writer, ensure_newline(fmt::sprintf(format, args...)))
    base::set_exit_status(1)
}

// A JSONPrinter emits output about a build in JSON format.
export struct JSONPrinter {
    enc: &json::Encoder,
}

export function new_json_printer(w: io::Writer) -> &JSONPrinter {
    return &JSONPrinter { enc: json::new_encoder(w) }
}

struct JsonBuildEvent {
    export import_path: string,
    export action: string,
    export output: string `json:",omitempty"`,
}

export function (mutable p: &JSONPrinter).printf(mutable pkg: &Package, format: string, args: [any]...) {
    let mutable ev = &JsonBuildEvent { action: "build-output", output: fmt::sprintf(format, args...) }
    if ev.output == "" {
        return
    }
    if pkg != nil {
        ev.import_path = pkg.desc()
    }
    p.enc.encode(ev)
}

export function (mutable p: &JSONPrinter).errorf(mutable pkg: &Package, format: string, args: [any]...) {
    let mutable s = ensure_newline(fmt::sprintf(format, args...))
    while s.length() > 0 {
        let i = strings::index_byte(s, '\n')
        p.printf(pkg, "%s", s[..<i + 1])
        s = s[i + 1..]
    }
    let mutable ev = &JsonBuildEvent { action: "build-fail" }
    if pkg != nil {
        ev.import_path = pkg.desc()
    }
    p.enc.encode(ev)
    base::set_exit_status(1)
}
