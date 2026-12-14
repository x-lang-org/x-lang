// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modcmd/why.go
module modcmd

import context
import fmt
import strings
import cmd.go.internal.base
import cmd.go.internal.imports
import cmd.go.internal.modload

let mutable cmd_why = &base::Command { usage_line: "go mod why [-m] [-vendor] packages...", short: "explain why packages or modules are needed", long: "\nWhy shows a shortest path in the import graph from the main module to\neach of the listed packages. If the -m flag is given, why treats the\narguments as a list of modules and finds a path to any package in each\nof the modules.\n\nBy default, why queries the graph of packages matched by \"go list all\",\nwhich includes tests for reachable packages. The -vendor flag causes why\nto exclude tests of dependencies.\n\nThe output is a sequence of stanzas, one for each package or module\nname on the command line, separated by blank lines. Each stanza begins\nwith a comment line \"# package\" or \"# module\" giving the target\npackage or module. Subsequent lines give a path through the import\ngraph, one package per line. If the package or module is not\nreferenced from the main module, the stanza will display a single\nparenthesized note indicating that fact.\n\nFor example:\n\n\t$ go mod why golang.org/x/text/language golang.org/x/text/encoding\n\t# golang.org/x/text/language\n\trsc.io/quote\n\trsc.io/sampler\n\tgolang.org/x/text/language\n\n\t# golang.org/x/text/encoding\n\t(main module does not need package golang.org/x/text/encoding)\n\t$\n\nSee https://go.dev/ref/mod#go-mod-why for more about 'go mod why'.\n\t" }

let why_m = cmd_why.flag.bool("m", false, "")

let why_vendor = cmd_why.flag.bool("vendor", false, "")

function init() {
    cmd_why.run = run_why
    base::add_chdir_flag(&cmd_why.flag)
    base::add_mod_common_flags(&cmd_why.flag)
}

function run_why(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    module_loader.force_use_modules = true
    module_loader.root_mode = modload::NEED_ROOT
    modload::explicit_write_go_mod = true
    let load_opts = modload::PackageOpts {
        tags: imports::any_tags(),
        vendor_modules_in_goroot_src: true,
        load_tests: not (*why_vendor),
        silence_package_errors: true,
        use_vendor_all: *why_vendor,
    }
    if *why_m {
        for arg in args {
            if strings::contains(arg, "@") {
                base::fatalf("go: %s: 'go mod why' requires a module path, not a version query", arg)
            }
        }
        let (mods, err) = modload::list_modules(module_loader, ctx, args, 0, "")
        if err != nil {
            base::fatal(err)
        }
        let mutable by_module = ({string: [string]})::new()
        let (_, pkgs) = modload::load_packages(module_loader, ctx, load_opts, "all")
        for path in pkgs {
            let m = module_loader.package_module(path)
            if m.path != "" {
                by_module[m.path] = by_module[m.path].appending(path)
            }
        }
        let mutable sep = ""
        for m in mods {
            let mutable best = ""
            let mutable best_depth = 1000000000
            for path in by_module[m.path] {
                let d = module_loader.why_depth(path)
                if d > 0 and d < best_depth {
                    best = path
                    best_depth = d
                }
            }
            let mutable why = module_loader.why(best)
            if why == "" {
                let mutable vendoring = ""
                if *why_vendor {
                    vendoring = " to vendor"
                }
                why = "(main module does not need" + vendoring + " module " + m.path + ")\n"
            }
            fmt::printf("%s# %s\n%s", sep, m.path, why)
            sep = "\n"
        }
    } else {
        let (matches, _) = modload::load_packages(module_loader, ctx, load_opts, args...)
        modload::load_packages(module_loader, ctx, load_opts, "all")
        let mutable sep = ""
        for m in matches {
            for path in m.pkgs {
                let mutable why = module_loader.why(path)
                if why == "" {
                    let mutable vendoring = ""
                    if *why_vendor {
                        vendoring = " to vendor"
                    }
                    why = "(main module does not need" + vendoring + " package " + path + ")\n"
                }
                fmt::printf("%s# %s\n%s", sep, path, why)
                sep = "\n"
            }
        }
    }
}
