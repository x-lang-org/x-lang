// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go work edit

// Translated from go1.27.5 src/cmd/go/internal/workcmd/edit.go
module workcmd

import cmd.go.internal.base
import cmd.go.internal.gover
import cmd.go.internal.modload
import context
import encoding.json
import fmt
import os
import path.filepath
import strings
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/modfile"

let mutable cmd_edit = &base::Command { usage_line: "go work edit [editing flags] [go.work]", short: "edit go.work from tools or scripts", long: "Edit provides a command-line interface for editing go.work,\nfor use primarily by tools or scripts. It only reads go.work;\nit does not look up information about the modules involved.\nIf no file is specified, Edit looks for a go.work file in the current\ndirectory and its parent directories\n\nThe editing flags specify a sequence of editing operations.\n\nThe -fmt flag reformats the go.work file without making other changes.\nThis reformatting is also implied by any other modifications that use or\nrewrite the go.work file. The only time this flag is needed is if no other\nflags are specified, as in 'go work edit -fmt'.\n\nThe -godebug=key=value flag adds a godebug key=value line,\nreplacing any existing godebug lines with the given key.\n\nThe -dropgodebug=key flag drops any existing godebug lines\nwith the given key.\n\nThe -use=path and -dropuse=path flags\nadd and drop a use directive from the go.work file's set of module directories.\n\nThe -replace=old[@v]=new[@v] flag adds a replacement of the given\nmodule path and version pair. If the @v in old@v is omitted, a\nreplacement without a version on the left side is added, which applies\nto all versions of the old module path. If the @v in new@v is omitted,\nthe new path should be a local module root directory, not a module\npath. Note that -replace overrides any redundant replacements for old[@v],\nso omitting @v will drop existing replacements for specific versions.\n\nThe -dropreplace=old[@v] flag drops a replacement of the given\nmodule path and version pair. If the @v is omitted, a replacement without\na version on the left side is dropped.\n\nThe -use, -dropuse, -replace, and -dropreplace,\nediting flags may be repeated, and the changes are applied in the order given.\n\nThe -go=version flag sets the expected Go language version.\nIt takes a version like \"1.26\" or \"1.26.2\".\nUsing \"none\" as the version removes the go directive.\n\nThe -toolchain=name flag sets the Go toolchain to use.\nIt takes a toolchain name like \"go1.26\" or \"go1.26.2\".\nUsing \"none\" as the name removes the toolchain directive.\n\nThe -print flag prints the final go.work in its text format instead of\nwriting it back to go.work.\n\nThe -json flag prints the final go.work file in JSON format instead of\nwriting it back to go.work. The JSON output corresponds to these Go types:\n\n\ttype GoWork struct {\n\t\tGo        string\n\t\tToolchain string\n\t\tGodebug   []Godebug\n\t\tUse       []Use\n\t\tReplace   []Replace\n\t}\n\n\ttype Godebug struct {\n\t\tKey   string\n\t\tValue string\n\t}\n\n\ttype Use struct {\n\t\tDiskPath   string\n\t\tModulePath string\n\t}\n\n\ttype Replace struct {\n\t\tOld Module\n\t\tNew Module\n\t}\n\n\ttype Module struct {\n\t\tPath    string\n\t\tVersion string\n\t}\n\nSee the workspaces reference at https://go.dev/ref/mod#workspaces\nfor more information.\n" }

let edit_fmt = cmd_edit.flag.bool("fmt", false, "")

let edit_go = cmd_edit.flag.string("go", "", "")

let edit_toolchain = cmd_edit.flag.string("toolchain", "", "")

let edit_json = cmd_edit.flag.bool("json", false, "")

let edit_print = cmd_edit.flag.bool("print", false, "")

let mutable workedits: [(&modfile::WorkFile) -> unit] = nil

type FlagFunc = (string) -> unit

export function (f: FlagFunc).string() -> string {
    return ""
}

export function (f: FlagFunc).set(s: string) -> Error {
    f(s)
    return nil
}

function init() {
    cmd_edit.run = run_editwork
    cmd_edit.flag.var(flag_editwork_godebug as FlagFunc, "godebug", "")
    cmd_edit.flag.var(flag_editwork_drop_godebug as FlagFunc, "dropgodebug", "")
    cmd_edit.flag.var(flag_editwork_use as FlagFunc, "use", "")
    cmd_edit.flag.var(flag_editwork_drop_use as FlagFunc, "dropuse", "")
    cmd_edit.flag.var(flag_editwork_replace as FlagFunc, "replace", "")
    cmd_edit.flag.var(flag_editwork_drop_replace as FlagFunc, "dropreplace", "")
    base::add_chdir_flag(&cmd_edit.flag)
}

function run_editwork(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    if *edit_json and *edit_print {
        base::fatalf("go: cannot use both -json and -print")
    }
    if args.length() > 1 {
        base::fatalf("go: 'go help work edit' accepts at most one argument")
    }
    let mutable gowork: string = ""
    if args.length() == 1 {
        gowork = args[0]
    } else {
        module_loader.init_workfile()
        gowork = modload::work_file_path(module_loader)
    }
    if gowork == "" {
        base::fatalf("go: no go.work file found\n\t(run 'go work init' first or specify path using GOWORK environment variable)")
    }
    if *edit_go != "" and *edit_go != "none" {
        if not modfile::go_version_re.match_string(*edit_go) {
            base::fatalf("go work: invalid -go option; expecting something like \"-go %s\"", gover::local())
        }
    }
    if *edit_toolchain != "" and *edit_toolchain != "none" {
        if not modfile::toolchain_re.match_string(*edit_toolchain) {
            base::fatalf("go work: invalid -toolchain option; expecting something like \"-toolchain go%s\"", gover::local())
        }
    }
    let any_flags = *edit_go != "" or *edit_toolchain != "" or *edit_json or *edit_print or *edit_fmt or workedits.length() > 0
    if not any_flags {
        base::fatalf("go: no flags specified (see 'go help work edit').")
    }
    let (mutable work_file, err) = modload::read_work_file(gowork)
    if err != nil {
        base::fatalf("go: errors parsing %s:\n%s", base::short_path(gowork), err)
    }
    if *edit_go == "none" {
        work_file.drop_go_stmt()
    } else if *edit_go != "" {
        {
            let err = work_file.add_go_stmt(*edit_go)
            if err != nil {
                base::fatalf("go: internal error: %v", err)
            }
        }
    }
    if *edit_toolchain == "none" {
        work_file.drop_toolchain_stmt()
    } else if *edit_toolchain != "" {
        {
            let err = work_file.add_toolchain_stmt(*edit_toolchain)
            if err != nil {
                base::fatalf("go: internal error: %v", err)
            }
        }
    }
    if workedits.length() > 0 {
        for edit in workedits {
            edit(work_file)
        }
    }
    work_file.sort_blocks()
    work_file.cleanup()
    if *edit_json {
        edit_print_json(work_file)
        return
    }
    if *edit_print {
        os::stdout.write(modfile::format(work_file.syntax))
        return
    }
    modload::write_work_file(gowork, work_file)
}

// flag_editwork_godebug implements the -godebug flag.
function flag_editwork_godebug(arg: string) {
    let (key, value, ok) = strings::cut(arg, "=")
    if not ok or strings::contains_any(arg, "\"`',") {
        base::fatalf("go: -godebug=%s: need key=value", arg)
    }
    workedits = workedits.appending(function(mutable f: &modfile::WorkFile) {
        {
            let err = f.add_godebug(key, value)
            if err != nil {
                base::fatalf("go: -godebug=%s: %v", arg, err)
            }
        }
    })
}

// flag_editwork_drop_godebug implements the -dropgodebug flag.
function flag_editwork_drop_godebug(arg: string) {
    workedits = workedits.appending(function(mutable f: &modfile::WorkFile) {
        {
            let err = f.drop_godebug(arg)
            if err != nil {
                base::fatalf("go: -dropgodebug=%s: %v", arg, err)
            }
        }
    })
}

// flag_editwork_use implements the -use flag.
function flag_editwork_use(arg: string) {
    workedits = workedits.appending(function(mutable f: &modfile::WorkFile) {
        let (_, mf, err) = modload::read_mod_file(filepath::join(arg, "go.mod"), nil)
        let mutable module_path = ""
        if err == nil {
            module_path = mf.module.mod.path
        }
        f.add_use(modload::to_directory_path(arg), module_path)
        {
            let err = f.add_use(modload::to_directory_path(arg), "")
            if err != nil {
                base::fatalf("go: -use=%s: %v", arg, err)
            }
        }
    })
}

// flag_editwork_drop_use implements the -dropuse flag.
function flag_editwork_drop_use(arg: string) {
    workedits = workedits.appending(function(mutable f: &modfile::WorkFile) {
        {
            let err = f.drop_use(modload::to_directory_path(arg))
            if err != nil {
                base::fatalf("go: -dropuse=%s: %v", arg, err)
            }
        }
    })
}

// allowed_version_arg returns whether a token may be used as a version in go.mod.
// We don't call modfile.CheckPathVersion, because that insists on versions
// being in semver form, but here we want to allow versions like "master" or
// "1234abcdef", which the go command will resolve the next time it runs (or
// during -fix).  Even so, we need to make sure the version is a valid token.
function allowed_version_arg(arg: string) -> boolean {
    return not modfile::must_quote(arg)
}

// parse_path_version_optional parses path[@version], using adj to
// describe any errors.
function parse_path_version_optional(adj: string, arg: string, allow_dir_path: boolean) -> (string, string, Error) {
    let mutable path: string = ""
    let mutable version: string = ""
    let mutable err: Error = nil
    let mutable before: string = ""
    let mutable after: string = ""
    let mutable found: boolean = false
    (before, after, found, err) = modload::parse_path_version(arg)
    if err != nil {
        return ("", "", err)
    }
    if not found {
        path = arg
    } else {
        (path, version) = (strings::trim_space(before), strings::trim_space(after))
    }
    {
        let err = module_val::check_import_path(path)
        if err != nil {
            if not allow_dir_path or not modfile::is_directory_path(path) {
                return (path, version, fmt::errorf("invalid %s path: %v", adj, err))
            }
        }
    }
    if path != arg and not allowed_version_arg(version) {
        return (path, version, fmt::errorf("invalid %s version: %q", adj, version))
    }
    return (path, version, nil)
}

// flag_editwork_replace implements the -replace flag.
function flag_editwork_replace(arg: string) {
    let (before, after, found) = strings::cut(arg, "=")
    if not found {
        base::fatalf("go: -replace=%s: need old[@v]=new[@w] (missing =)", arg)
    }
    let old = strings::trim_space(before)
    let new = strings::trim_space(after)
    if strings::has_prefix(new, ">") {
        base::fatalf("go: -replace=%s: separator between old and new is =, not =>", arg)
    }
    let (old_path, old_version, mutable err) = parse_path_version_optional("old", old, false)
    if err != nil {
        base::fatalf("go: -replace=%s: %v", arg, err)
    }
    let mutable new_path: string = ""
    let mutable new_version: string = ""
    (new_path, new_version, err) = parse_path_version_optional("new", new, true)
    if err != nil {
        base::fatalf("go: -replace=%s: %v", arg, err)
    }
    if new_path == new and not modfile::is_directory_path(new) {
        base::fatalf("go: -replace=%s: unversioned new path must be local directory", arg)
    }
    workedits = workedits.appending(function(mutable f: &modfile::WorkFile) {
        {
            let err = f.add_replace(old_path, old_version, new_path, new_version)
            if err != nil {
                base::fatalf("go: -replace=%s: %v", arg, err)
            }
        }
    })
}

// flag_editwork_drop_replace implements the -dropreplace flag.
function flag_editwork_drop_replace(arg: string) {
    let (path, version, err) = parse_path_version_optional("old", arg, true)
    if err != nil {
        base::fatalf("go: -dropreplace=%s: %v", arg, err)
    }
    workedits = workedits.appending(function(mutable f: &modfile::WorkFile) {
        {
            let err = f.drop_replace(path, version)
            if err != nil {
                base::fatalf("go: -dropreplace=%s: %v", arg, err)
            }
        }
    })
}

// edit_print_json prints the -json output.
function edit_print_json(work_file: &modfile::WorkFile) {
    let mutable f = WorkfileJSON {}
    if work_file.go != nil {
        f.go = work_file.go.version
    }
    if work_file.toolchain != nil {
        f.toolchain = work_file.toolchain.name
    }
    for d in work_file.godebug {
        f.godebug = f.godebug.appending(GodebugJSON { key: d.key, value: d.value })
    }
    for d in work_file.use {
        f.use = f.use.appending(UseJSON { disk_path: d.path, mod_path: d.module_path })
    }
    for r in work_file.replace {
        f.replace = f.replace.appending(ReplaceJSON { old: r.old, new: r.new })
    }
    let (mutable data, err) = json::marshal_indent(&f, "", "\t")
    if err != nil {
        base::fatalf("go: internal error: %v", err)
    }
    data = data.appending('\n')
    os::stdout.write(data)
}

// WorkfileJSON is the -json output data structure.
struct WorkfileJSON {
    export go: string,
    export toolchain: string,
    export godebug: [GodebugJSON],
    export use: [UseJSON],
    export replace: [ReplaceJSON],
}

struct GodebugJSON {
    export key: string,
    export value: string,
}

struct UseJSON {
    export disk_path: string,
    export mod_path: string,
}

struct ReplaceJSON {
    export old: module_val::Version,
    export new: module_val::Version,
}
