// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go work sync

// Translated from go1.27.5 src/cmd/go/internal/workcmd/sync.go
module workcmd

import cmd.go.internal.base
import cmd.go.internal.gover
import cmd.go.internal.imports
import cmd.go.internal.modload
import cmd.go.internal.toolchain
import context
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/modfile"

let mutable cmd_sync = &base::Command {
    usage_line: "go work sync",
    short: "sync workspace build list to modules",
    long: "Sync syncs the workspace's build list back to the\nworkspace's modules\n\nThe workspace's build list is the set of versions of all the\n(transitive) dependency modules used to do builds in the workspace. go\nwork sync generates that build list using the Minimal Version Selection\nalgorithm, and then syncs those versions back to each of modules\nspecified in the workspace (with use directives).\n\nThe syncing is done by sequentially upgrading each of the dependency\nmodules specified in a workspace module to the version in the build list\nif the dependency module's version is not already the same as the build\nlist's version. Note that Minimal Version Selection guarantees that the\nbuild list's version of each module is always the same or higher than\nthat in each workspace module.\n\nSee the workspaces reference at https://go.dev/ref/mod#workspaces\nfor more information.\n",
    run: run_sync,
}

function init() {
    base::add_chdir_flag(&cmd_sync.flag)
    base::add_mod_common_flags(&cmd_sync.flag)
}

function run_sync(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.force_use_modules = true
    module_loader.init_workfile()
    if modload::work_file_path(module_loader) == "" {
        base::fatalf("go: no go.work file found\n\t(run 'go work init' first or specify path using GOWORK environment variable)")
    }
    let (_, mutable err) = modload::load_mod_graph(module_loader, ctx, "")
    if err != nil {
        toolchain::switch_or_fatal(module_loader, ctx, err)
    }
    let mutable add_for = ({module_val::Version: [module_val::Version]})::new()
    let mutable mms = module_loader.main_modules
    let mutable opts = modload::PackageOpts {
        tags: imports::any_tags(),
        vendor_modules_in_goroot_src: true,
        resolve_missing_imports: false,
        load_tests: true,
        allow_errors: true,
        silence_package_errors: true,
        silence_unmatched_warnings: true,
    }
    for m in mms.versions() {
        opts.main_module = m
        let (_, pkgs) = modload::load_packages(module_loader, ctx, opts, "all")
        opts.main_module = module_val::Version {}
        let mutable add_req: [module_val::Version] = nil
        let mutable in_add_req = ({module_val::Version: boolean})::new()
        for pkg in pkgs {
            {
                let r = module_loader.package_module(pkg)
                if r.version != "" and not in_add_req[r] {
                    add_req = add_req.appending(r)
                    in_add_req[r] = true
                }
            }
        }
        gover::mod_sort(add_req)
        add_for[m] = add_req
    }
    let work_file_path = modload::work_file_path(module_loader)
    let mutable loaders: [&modload::Loader] = nil
    let mutable go_v: string = ""
    for m in mms.versions() {
        if mms.mod_root(m) == "" and m.path == "command-line-arguments" {
            continue
        }
        let mutable loader = modload::new_loader()
        modload::enter_module(loader, ctx, mms.mod_root(m))
        let (changed, err) = modload::edit_build_list(loader, ctx, add_for[m], nil)
        if err != nil {
            base::fatal(err)
        }
        if changed {
            modload::load_packages(loader, ctx, modload::PackageOpts {
                tags: imports::any_tags(),
                tidy: true,
                vendor_modules_in_goroot_src: true,
                resolve_missing_imports: false,
                load_tests: true,
                allow_errors: true,
                silence_missing_std_imports: true,
                silence_package_errors: true,
            }, "all")
            {
                let (_, _, _, err) = modload::update_go_mod_from_reqs(loader, ctx, modload::WriteOpts {})
                if err != nil {
                    base::fatal(err)
                }
            }
            loaders = loaders.appending(loader)
        }
        go_v = gover::max(go_v, loader.main_modules.go_version(loader))
    }
    base::exit_if_errors()
    for loader in loaders {
        modload::write_go_mod(loader, ctx, modload::WriteOpts {})
    }
    let mutable wf: &modfile::WorkFile = nil
    (wf, err) = modload::read_work_file(work_file_path)
    if err != nil {
        base::fatal(err)
    }
    modload::update_work_go_version(wf, go_v)
    modload::update_work_file(wf)
    {
        let err = modload::write_work_file(work_file_path, wf)
        if err != nil {
            base::fatal(err)
        }
    }
}
