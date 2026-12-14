// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go mod init

// Translated from go1.27.5 src/cmd/go/internal/modcmd/init.go
module modcmd

import cmd.go.internal.base
import cmd.go.internal.modload
import context

let mutable cmd_init = &base::Command {
    usage_line: "go mod init [module-path]",
    short: "initialize new module in current directory",
    long: "\nInit initializes and writes a new go.mod file in the current directory, in\neffect creating a new module rooted at the current directory. The go.mod file\nmust not already exist.\n\nInit accepts one optional argument, the module path for the new module. If the\nmodule path argument is omitted, init will attempt to infer the module path\nusing import comments in .go files and the current directory (if in GOPATH).\n\nSee https://go.dev/ref/mod#go-mod-init for more about 'go mod init'.\n",
    run: run_init,
}

function init() {
    base::add_chdir_flag(&cmd_init.flag)
    base::add_mod_common_flags(&cmd_init.flag)
}

function run_init(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    if args.length() > 1 {
        base::fatalf("go: 'go mod init' accepts at most one argument")
    }
    let mutable mod_path: string = ""
    if args.length() == 1 {
        mod_path = args[0]
    }
    module_loader.force_use_modules = true
    modload::create_mod_file(module_loader, ctx, mod_path)
}
