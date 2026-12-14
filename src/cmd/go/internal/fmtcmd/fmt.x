// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fmtcmd implements the “go fmt” command.

// Translated from go1.27.5 src/cmd/go/internal/fmtcmd/fmt.go
module fmtcmd

import context
import errors
import fmt
import os
import path.filepath
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.internal.sys

function init() {
    base::add_build_flags_nx(&cmd_fmt.flag)
    base::add_chdir_flag(&cmd_fmt.flag)
    base::add_mod_flag(&cmd_fmt.flag)
    base::add_mod_common_flags(&cmd_fmt.flag)
}

export let mutable cmd_fmt = &base::Command {
    run: run_fmt,
    usage_line: "go fmt [-n] [-x] [packages]",
    short: "gofmt (reformat) package sources",
    long: "\nFmt runs the command 'gofmt -l -w' on the packages named\nby the import paths. It prints the names of the files that are modified.\n\nFor more about gofmt, see 'go doc cmd/gofmt'.\nFor more about specifying packages, see 'go help packages'.\n\nThe -n flag prints commands that would be executed.\nThe -x flag prints commands as they are executed.\n\nThe -mod flag's value sets which module download mode\nto use: readonly or vendor. See 'go help modules' for more.\n\nTo run gofmt with specific options, run gofmt itself.\n\nSee also: go fix, go vet.\n\t",
}

function run_fmt(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    let mutable printed = false
    let gofmt = gofmt_path()
    let mutable gofmt_args = [gofmt, "-l", "-w"]
    let mutable gofmt_arg_len = gofmt.length() + " -l -w".length()
    let base_gofmt_args = gofmt_args.length()
    let base_gofmt_arg_len = gofmt_arg_len
    for pkg in load::packages_and_errors(module_loader, ctx, load::PackageOpts {}, args) {
        if module_loader.enabled() and pkg.package_public.module != nil and not pkg.package_public.module.main {
            if not printed {
                fmt::fprintf(os::stderr, "go: not formatting packages in dependency modules\n")
                printed = true
            }
            continue
        }
        if pkg.package_public.error != nil {
            {
                let (_, ok) = errors::as_type<&load::NoGoError>(pkg.package_public.error)
                if ok {
                } else {
                    {
                        let (_, ok) = errors::as_type<&load::EmbedError>(pkg.package_public.error)
                        if ok and pkg.internal_all_go_files().length() > 0 {
                        } else {
                            base::errorf("%v", pkg.package_public.error)
                            continue
                        }
                    }
                }
            }
        }
        let files = base::rel_paths(pkg.internal_all_go_files())
        for file in files {
            gofmt_args = gofmt_args.appending(file)
            gofmt_arg_len += 1 + file.length()
            if gofmt_arg_len >= sys::EXEC_ARG_LENGTH_LIMIT {
                base::run(gofmt_args)
                gofmt_args = gofmt_args[..<base_gofmt_args]
                gofmt_arg_len = base_gofmt_arg_len
            }
        }
    }
    if gofmt_args.length() > base_gofmt_args {
        base::run(gofmt_args)
    }
}

function gofmt_path() -> string {
    let gofmt = "gofmt" + cfg::tool_exe_suffix()
    let mutable gofmt_path = filepath::join(cfg::gobin, gofmt)
    {
        let (_, err) = os::stat(gofmt_path)
        if err == nil {
            return gofmt_path
        }
    }
    gofmt_path = filepath::join(cfg::goroot, "bin", gofmt)
    {
        let (_, err) = os::stat(gofmt_path)
        if err == nil {
            return gofmt_path
        }
    }
    return "gofmt"
}
