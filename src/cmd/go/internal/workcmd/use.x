// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go work use

// Translated from go1.27.5 src/cmd/go/internal/workcmd/use.go
module workcmd

import context
import fmt
import io.fs
import os
import path.filepath
import cmd.go.internal.base
import cmd.go.internal.fsys
import cmd.go.internal.gover
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.toolchain
import "golang.org/x/mod/modfile"

let mutable cmd_use = &base::Command { usage_line: "go work use [-r] [moddirs]", short: "add modules to workspace file", long: "Use provides a command-line interface for adding\ndirectories, optionally recursively, to a go.work file.\n\nA use directive will be added to the go.work file for each argument\ndirectory listed on the command line go.work file, if it exists,\nor removed from the go.work file if it does not exist.\nUse fails if any remaining use directives refer to modules that\ndo not exist.\n\nUse updates the go line in go.work to specify a version at least as\nnew as all the go lines in the used modules, both preexisting ones\nand newly added ones. With no arguments, this update is the only\nthing that go work use does.\n\nThe -r flag searches recursively for modules in the argument\ndirectories, and the use command operates as if each of the directories\nwere specified as arguments. When -r is used, symlinks to directories\nwithin the argument tree are ignored.\n\nThe go command matches use paths to module directories without resolving\nsymbolic links. A use directive that names a symlink to a directory is\nnot interchangeable with one that names the symlink's target.\n\nSee the workspaces reference at https://go.dev/ref/mod#workspaces\nfor more information.\n" }

let use_r = cmd_use.flag.bool("r", false, "")

function init() {
    cmd_use.run = run_use
    base::add_chdir_flag(&cmd_use.flag)
    base::add_mod_common_flags(&cmd_use.flag)
}

function run_use(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.force_use_modules = true
    module_loader.init_workfile()
    let gowork = modload::work_file_path(module_loader)
    if gowork == "" {
        base::fatalf("go: no go.work file found\n\t(run 'go work init' first or specify path using GOWORK environment variable)")
    }
    let (wf, err) = modload::read_work_file(gowork)
    if err != nil {
        base::fatal(err)
    }
    work_use(ctx, module_loader, gowork, wf, args)
    modload::write_work_file(gowork, wf)
}

function work_use(ctx: context::Context, s: &modload::Loader, gowork: string, mutable wf: &modfile::WorkFile, args: [string]) {
    let work_dir = filepath::dir(gowork)
    let mutable have_dirs = ({string: [string]})::new()
    for use in wf.use {
        let mutable abs: string = ""
        if filepath::is_abs(use.path) {
            abs = filepath::clean(use.path)
        } else {
            abs = filepath::join(work_dir, use.path)
        }
        have_dirs[abs] = have_dirs[abs].appending(use.path)
    }
    let mutable keep_dirs = ({string: string})::new()
    let mutable sw = toolchain::new_switcher(s)
    let look_dir = function(mutable dir: string) {
        let mutable abs_dir: string = ""
        (abs_dir, dir) = path_rel(work_dir, dir)
        let file = filepath::join(abs_dir, "go.mod")
        let (fi, err) = fsys::stat(file)
        if err != nil {
            if os::is_not_exist(err) {
                keep_dirs[abs_dir] = ""
            } else {
                sw.error(err)
            }
            return
        }
        if not fi.mode().is_regular() {
            sw.error(fmt::errorf("%v is not a regular file", base::short_path(file)))
            return
        }
        {
            let dup = keep_dirs[abs_dir]
            if dup != "" and dup != dir {
                base::errorf("go: already added \"%s\" as \"%s\"", dir, dup)
            }
        }
        keep_dirs[abs_dir] = dir
    }
    for use_dir in args {
        let (abs_arg, _) = path_rel(work_dir, use_dir)
        let (info, mutable err) = fsys::stat(abs_arg)
        if err != nil {
            if os::is_not_exist(err) {
                err = fmt::errorf("directory %v does not exist", base::short_path(abs_arg))
            }
            sw.error(err)
            continue
        } else if not info.is_dir() {
            sw.error(fmt::errorf("%s is not a directory", base::short_path(abs_arg)))
            continue
        }
        if not (*use_r) {
            look_dir(use_dir)
            continue
        }
        fsys::walk_dir(str::with_file_path_separator(use_dir), function(path: string, d: fs::DirEntry, err: Error) -> Error {
            if err != nil {
                return err
            }
            if not d.is_dir() {
                if d.type() & fs::MODE_SYMLINK != 0 {
                    {
                        let (target, err) = fsys::stat(path)
                        if err == nil and target.is_dir() {
                            fmt::fprintf(os::stderr, "warning: ignoring symlink %s\n", base::short_path(path))
                        }
                    }
                }
                return nil
            }
            if d.name() == "vendor" {
                return filepath::skip_dir
            }
            look_dir(path)
            return nil
        })
        for abs_dir in have_dirs.keys() {
            if str::has_file_path_prefix(abs_dir, abs_arg) {
                {
                    let (_, ok) = keep_dirs[abs_dir]
                    if not ok {
                        keep_dirs[abs_dir] = ""
                    }
                }
            }
        }
    }
    for (abs_dir, keep_dir) in keep_dirs {
        let mutable n_kept = 0
        for dir in have_dirs[abs_dir] {
            if dir == keep_dir {
                n_kept += 1
            } else {
                wf.drop_use(dir)
            }
        }
        if keep_dir != "" and n_kept != 1 {
            if n_kept > 1 {
                wf.drop_use(keep_dir)
            }
            wf.add_use(keep_dir, "")
        }
    }
    let mutable go_v = gover::from_go_work(wf)
    for use in wf.use {
        if use.path == "" {
            continue
        }
        let mutable abs: string = ""
        if filepath::is_abs(use.path) {
            abs = filepath::clean(use.path)
        } else {
            abs = filepath::join(work_dir, use.path)
        }
        let (_, mf, err) = modload::read_mod_file(filepath::join(abs, "go.mod"), nil)
        if err != nil {
            sw.error(err)
            continue
        }
        go_v = gover::max(go_v, gover::from_go_mod(mf))
    }
    sw.switch(ctx)
    base::exit_if_errors()
    modload::update_work_go_version(wf, go_v)
    modload::update_work_file(wf)
}

// path_rel returns the absolute and canonical forms of dir for use in a
// go.work file located in directory workDir.
// If dir is relative, it is interpreted relative to base.Cwd()
// and its canonical form is relative to workDir if possible.
// If dir is absolute or cannot be made relative to workDir,
// its canonical form is absolute.
// Canonical absolute paths are clean.
// Canonical relative paths are clean and slash-separated.
function path_rel(work_dir: string, dir: string) -> (string, string) {
    let mutable abs: string = ""
    if filepath::is_abs(dir) {
        abs = filepath::clean(dir)
        return (abs, abs)
    }
    abs = filepath::join(base::cwd(), dir)
    let (rel, err) = filepath::rel(work_dir, abs)
    if err != nil {
        return (abs, abs)
    }
    return (abs, modload::to_directory_path(rel))
}
