// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go work init

// Translated from go1.27.5 src/cmd/go/internal/workcmd/init.go
module workcmd

import context
import path.filepath
import cmd.go.internal.base
import cmd.go.internal.fsys
import cmd.go.internal.gover
import cmd.go.internal.modload
import "golang.org/x/mod/modfile"

let mutable cmd_init = &base::Command {
    usage_line: "go work init [moddirs]",
    short: "initialize workspace file",
    long: "Init initializes and writes a new go.work file in the\ncurrent directory, in effect creating a new workspace at the current\ndirectory.\n\ngo work init optionally accepts paths to the workspace modules as\narguments. If the argument is omitted, an empty workspace with no\nmodules will be created.\n\nEach argument path is added to a use directive in the go.work file. The\ncurrent go version will also be listed in the go.work file.\n\nSee the workspaces reference at https://go.dev/ref/mod#workspaces\nfor more information.\n",
    run: run_init,
}

function init() {
    base::add_chdir_flag(&cmd_init.flag)
    base::add_mod_common_flags(&cmd_init.flag)
}

function run_init(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    module_loader.force_use_modules = true
    let mutable gowork = modload::work_file_path(module_loader)
    if gowork == "" {
        gowork = filepath::join(base::cwd(), "go.work")
    }
    {
        let (_, err) = fsys::stat(gowork)
        if err == nil {
            base::fatalf("go: %s already exists", gowork)
        }
    }
    let go_v = gover::local()
    let mutable wf = &modfile::WorkFile {}
    wf.syntax = &modfile::FileSyntax {}
    wf.add_go_stmt(go_v)
    work_use(ctx, module_loader, gowork, wf, args)
    modload::write_work_file(gowork, wf)
}
