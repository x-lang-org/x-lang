// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go mod graph

// Translated from go1.27.5 src/cmd/go/internal/modcmd/graph.go
module modcmd

import bufio
import context
import os
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.modload
import cmd.go.internal.toolchain
import "golang.org/x/mod/module" as module_val

let mutable cmd_graph = &base::Command {
    usage_line: "go mod graph [-go=version] [-x]",
    short: "print module requirement graph",
    long: "\nGraph prints the module requirement graph (with replacements applied)\nin text form. Each line in the output has two space-separated fields: a module\nand one of its requirements. Each module is identified as a string of the form\npath@version, except for the main module, which has no @version suffix.\n\nThe -go flag causes graph to report the module graph as loaded by the\ngiven Go version, instead of the version indicated by the 'go' directive\nin the go.mod file.\n\nThe -x flag causes graph to print the commands graph executes.\n\nSee https://go.dev/ref/mod#go-mod-graph for more about 'go mod graph'.\n\t",
    run: run_graph,
}

let mutable graph_go = GoVersionFlag {}

function init() {
    cmd_graph.flag.var(&graph_go, "go", "")
    cmd_graph.flag.bool_var(&cfg::build_x, "x", false, "")
    base::add_chdir_flag(&cmd_graph.flag)
    base::add_mod_common_flags(&cmd_graph.flag)
}

function run_graph(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if args.length() > 0 {
        base::fatalf("go: 'go mod graph' accepts no arguments")
    }
    module_loader.force_use_modules = true
    module_loader.root_mode = modload::NEED_ROOT
    let go_version = graph_go.string()
    if go_version != "" and gover::compare(gover::local(), go_version) < 0 {
        toolchain::switch_or_fatal(module_loader, ctx, &gover::TooNewError { what: "-go flag", go_version: go_version })
    }
    let (mutable mg, err) = modload::load_mod_graph(module_loader, ctx, go_version)
    if err != nil {
        base::fatal(err)
    }
    let mutable w = bufio::new_writer(os::stdout)
    defer w.flush()
    let format = function(m: module_val::Version) {
        w.write_string(m.path)
        if m.version != "" {
            w.write_string("@")
            w.write_string(m.version)
        }
    }
    mg.walk_breadth_first(function(m: module_val::Version) {
        let (reqs, _) = mg.required_by(m)
        for r in reqs {
            format(m)
            w.write_byte(' ')
            format(r)
            w.write_byte('\n')
        }
    })
}
