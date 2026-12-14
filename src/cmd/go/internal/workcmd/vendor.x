// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/workcmd/vendor.go
module workcmd

import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.modcmd
import cmd.go.internal.modload
import context

let mutable cmd_vendor = &base::Command {
    usage_line: "go work vendor [-e] [-v] [-o outdir]",
    short: "make vendored copy of dependencies",
    long: "\nVendor resets the workspace's vendor directory to include all packages\nneeded to build and test all the workspace's packages.\nIt does not include test code for vendored packages.\n\nThe -v flag causes vendor to print the names of vendored\nmodules and packages to standard error.\n\nThe -e flag causes vendor to attempt to proceed despite errors\nencountered while loading packages.\n\nThe -o flag causes vendor to create the vendor directory at the given\npath instead of \"vendor\". The go command can only use a vendor directory\nnamed \"vendor\" within the module root directory, so this flag is\nprimarily useful for other tools.",
    run: run_vendor,
}

let mutable vendor_e: boolean = false

let mutable vendor_o: string = ""

function init() {
    cmd_vendor.flag.bool_var(&cfg::build_v, "v", false, "")
    cmd_vendor.flag.bool_var(&vendor_e, "e", false, "")
    cmd_vendor.flag.string_var(&vendor_o, "o", "", "")
    base::add_chdir_flag(&cmd_vendor.flag)
    base::add_mod_common_flags(&cmd_vendor.flag)
}

function run_vendor(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if modload::work_file_path(module_loader) == "" {
        base::fatalf("go: no go.work file found\n\t(run 'go work init' first or specify path using GOWORK environment variable)")
    }
    modcmd::run_vendor(module_loader, ctx, vendor_e, vendor_o, args)
}
