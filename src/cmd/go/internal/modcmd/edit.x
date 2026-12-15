// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go mod edit

// X 0.0.1 — src/cmd/go/internal/modcmd/edit.x
module modcmd

import bytes
import context
import encoding.json
import errors
import fmt
import os
import strings
import cmd.go.internal.base
import cmd.go.internal.gover
import cmd.go.internal.lockedfile
import cmd.go.internal.modfetch
import cmd.go.internal.modload
import "golang.org/x/mod/modfile"
import "golang.org/x/mod/module" as module_val

let mutable cmd_edit = &base::Command { usage_line: "x mod edit [editing flags] [-fmt|-print|-json] [go.mod]", short: "edit X.mod from tools or scripts", long: "\nEdit provides a command-line interface for editing go.mod,\nfor use primarily by tools or scripts. It reads only go.mod;\nit does not look up information about the modules involved.\nBy default, edit reads and writes the go.mod file of the main module,\nbut a different target file can be specified after the editing flags.\n\nThe editing flags specify a sequence of editing operations.\n\nThe -fmt flag reformats the go.mod file without making other changes.\nThis reformatting is also implied by any other modifications that use or\nrewrite the go.mod file. The only time this flag is needed is if no other\nflags are specified, as in 'go mod edit -fmt'.\n\nThe -module flag changes the module's path (the go.mod file's module line).\n\nThe -godebug=key=value flag adds a godebug key=value line,\nreplacing any existing godebug lines with the given key.\n\nThe -dropgodebug=key flag drops any existing godebug lines\nwith the given key.\n\nThe -require=path@version and -droprequire=path flags\nadd and drop a requirement on the given module path and version.\nNote that -require overrides any existing requirements on path.\nThese flags are mainly for tools that understand the module graph.\nUsers should prefer 'go get path@version' or 'go get path@none',\nwhich make other go.mod adjustments as needed to satisfy\nconstraints imposed by other modules.\n\nThe -go=version flag sets the expected Go language version.\nThis flag is mainly for tools that understand Go version dependencies.\nIt takes a version like \"1.26\" or \"1.26.2\".\nUsing the version \"none\" removes the go directive.\nUsers should prefer 'go get go@version'.\n\nThe -toolchain=name flag sets the Go toolchain to use.\nThis flag is mainly for tools that understand Go version dependencies.\nIt takes a toolchain name like \"go1.26\" or \"go1.26.2\".\nUsing the name \"none\" removes the toolchain directive.\nUsers should prefer 'go get toolchain@version'.\n\nThe -exclude=path@version and -dropexclude=path@version flags\nadd and drop an exclusion for the given module path and version.\nNote that -exclude=path@version is a no-op if that exclusion already exists.\n\nThe -replace=old[@v]=new[@v] flag adds a replacement of the given\nmodule path and version pair. If the @v in old@v is omitted, a\nreplacement without a version on the left side is added, which applies\nto all versions of the old module path. If the @v in new@v is omitted,\nthe new path should be a local module root directory, not a module\npath. Note that -replace overrides any redundant replacements for old[@v],\nso omitting @v will drop existing replacements for specific versions.\n\nThe -dropreplace=old[@v] flag drops a replacement of the given\nmodule path and version pair. If the @v is omitted, a replacement without\na version on the left side is dropped.\n\nThe -retract=version and -dropretract=version flags add and drop a\nretraction on the given version. The version may be a single version\nlike \"v1.2.3\" or a closed interval like \"[v1.1.0,v1.1.9]\". Note that\n-retract=version is a no-op if that retraction already exists.\n\nThe -tool=path and -droptool=path flags add and drop a tool declaration\nfor the given path.\n\nThe -ignore=path and -dropignore=path flags add and drop a ignore declaration\nfor the given path.\n\nThe -godebug, -dropgodebug, -require, -droprequire, -exclude, -dropexclude,\n-replace, -dropreplace, -retract, -dropretract, -tool, -droptool, -ignore,\nand -dropignore editing flags may be repeated, and the changes are applied\nin the order given.\n\nThe -print flag prints the final go.mod in its text format instead of\nwriting it back to go.mod.\n\nThe -json flag prints the final go.mod file in JSON format instead of\nwriting it back to go.mod. The JSON output corresponds to these Go types:\n\n\ttype GoMod struct {\n\t\tModule    ModPath\n\t\tGo        string\n\t\tToolchain string\n\t\tGodebug   []Godebug\n\t\tRequire   []Require\n\t\tExclude   []Module\n\t\tReplace   []Replace\n\t\tRetract   []Retract\n\t\tTool      []Tool\n\t\tIgnore    []Ignore\n\t}\n\n\ttype Module struct {\n\t\tPath    string\n\t\tVersion string\n\t}\n\n\ttype ModPath struct {\n\t\tPath       string\n\t\tDeprecated string\n\t}\n\n\ttype Godebug struct {\n\t\tKey   string\n\t\tValue string\n\t}\n\n\ttype Require struct {\n\t\tPath     string\n\t\tVersion  string\n\t\tIndirect bool\n\t}\n\n\ttype Replace struct {\n\t\tOld Module\n\t\tNew Module\n\t}\n\n\ttype Retract struct {\n\t\tLow       string\n\t\tHigh      string\n\t\tRationale string\n\t}\n\n\ttype Tool struct {\n\t\tPath string\n\t}\n\n\ttype Ignore struct {\n\t\tPath string\n\t}\n\nRetract entries representing a single version (not an interval) will have\nthe \"Low\" and \"High\" fields set to the same value.\n\nNote that this only describes the go.mod file itself, not other modules\nreferred to indirectly. For the full set of modules available to a build,\nuse 'go list -m -json all'.\n\nEdit also provides the -C, -n, and -x build flags.\n\nSee https://go.dev/ref/mod#go-mod-edit for more about 'go mod edit'.\n\t" }

let edit_fmt = cmd_edit.flag.bool("fmt", false, "")

let edit_go = cmd_edit.flag.string("go", "", "")

let edit_toolchain = cmd_edit.flag.string("toolchain", "", "")

let edit_json = cmd_edit.flag.bool("json", false, "")

let edit_print = cmd_edit.flag.bool("print", false, "")

let edit_module = cmd_edit.flag.string("module", "", "")

let mutable edits: [(&modfile::File) -> unit]

type FlagFunc = (string) -> unit

export function (f: FlagFunc).string() -> string {
    return ""
}

export function (f: FlagFunc).set(s: string) -> Error {
    f(s)
    return nil
}

function init() {
    cmd_edit.run = run_edit
    cmd_edit.flag.var(flag_godebug as FlagFunc, "godebug", "")
    cmd_edit.flag.var(flag_drop_godebug as FlagFunc, "dropgodebug", "")
    cmd_edit.flag.var(flag_require as FlagFunc, "require", "")
    cmd_edit.flag.var(flag_drop_require as FlagFunc, "droprequire", "")
    cmd_edit.flag.var(flag_exclude as FlagFunc, "exclude", "")
    cmd_edit.flag.var(flag_drop_exclude as FlagFunc, "dropexclude", "")
    cmd_edit.flag.var(flag_replace as FlagFunc, "replace", "")
    cmd_edit.flag.var(flag_drop_replace as FlagFunc, "dropreplace", "")
    cmd_edit.flag.var(flag_retract as FlagFunc, "retract", "")
    cmd_edit.flag.var(flag_drop_retract as FlagFunc, "dropretract", "")
    cmd_edit.flag.var(flag_tool as FlagFunc, "tool", "")
    cmd_edit.flag.var(flag_drop_tool as FlagFunc, "droptool", "")
    cmd_edit.flag.var(flag_ignore as FlagFunc, "ignore", "")
    cmd_edit.flag.var(flag_drop_ignore as FlagFunc, "dropignore", "")
    base::add_build_flags_nx(&cmd_edit.flag)
    base::add_chdir_flag(&cmd_edit.flag)
    base::add_mod_common_flags(&cmd_edit.flag)
}

function run_edit(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    let any_flags = *edit_module != "" or *edit_go != "" or *edit_toolchain != "" or *edit_json or *edit_print or *edit_fmt or edits.length() > 0
    if not any_flags {
        base::fatalf("go: no flags specified (see 'go help mod edit').")
    }
    if *edit_json and *edit_print {
        base::fatalf("go: cannot use both -json and -print")
    }
    if args.length() > 1 {
        base::fatalf("go: too many arguments")
    }
    let mutable gomod: string = ""
    if args.length() == 1 {
        gomod = args[0]
    } else {
        gomod = module_loader.mod_file_path()
    }
    if *edit_module != "" {
        let mutable err = module_val::check_import_path(*edit_module)
        if err == nil {
            err = modload::check_reserved_module_path(*edit_module)
        }
        if err != nil {
            base::fatalf("go: invalid -module: %v", err)
        }
    }
    if *edit_go != "" and *edit_go != "none" {
        if not modfile::go_version_re.match_string(*edit_go) {
            base::fatalf("go mod: invalid -go option; expecting something like \"-go %s\"", gover::local())
        }
    }
    if *edit_toolchain != "" and *edit_toolchain != "none" {
        if not modfile::toolchain_re.match_string(*edit_toolchain) {
            base::fatalf("go mod: invalid -toolchain option; expecting something like \"-toolchain go%s\"", gover::local())
        }
    }
    let (data, mutable err) = lockedfile::read(gomod)
    if err != nil {
        base::fatal(err)
    }
    let (mutable mod_file, _re_0_1) = modfile::parse(gomod, data, nil)
    err = _re_0_1
    if err != nil {
        base::fatalf("go: errors parsing %s:\n%s", base::short_path(gomod), err)
    }
    if *edit_module != "" {
        mod_file.add_module_stmt(*edit_module)
    }
    if *edit_go == "none" {
        mod_file.drop_go_stmt()
    } else if *edit_go != "" {
        {
            let err = mod_file.add_go_stmt(*edit_go)
            if err != nil {
                base::fatalf("go: internal error: %v", err)
            }
        }
    }
    if *edit_toolchain == "none" {
        mod_file.drop_toolchain_stmt()
    } else if *edit_toolchain != "" {
        {
            let err = mod_file.add_toolchain_stmt(*edit_toolchain)
            if err != nil {
                base::fatalf("go: internal error: %v", err)
            }
        }
    }
    if edits.length() > 0 {
        for edit in edits {
            edit(mod_file)
        }
    }
    mod_file.sort_blocks()
    mod_file.cleanup()
    if *edit_json {
        edit_print_json(mod_file)
        return
    }
    let (out, _re_1_1) = mod_file.format()
    err = _re_1_1
    if err != nil {
        base::fatal(err)
    }
    if *edit_print {
        os::stdout.write(out)
        return
    }
    {
        let (unlock, err) = modfetch::side_lock(ctx)
        if err == nil {
            defer unlock()
        }
    }
    err = lockedfile::transform(gomod, function(locked_data: [byte]) -> ([byte], Error) {
        if not bytes::equal(locked_data, data) {
            return (nil, errors::new("go.mod changed during editing; not overwriting"))
        }
        return (out, nil)
    })
    if err != nil {
        base::fatal(err)
    }
}

// parse_path_version parses -flag=arg expecting arg to be path@version.
function parse_path_version(flag: string, arg: string) -> (string, string) {
    let mutable path: string = ""
    let mutable version: string = ""
    let (before, after, found, err) = modload::parse_path_version(arg)
    if err != nil {
        base::fatalf("go: -%s=%s: %v", flag, arg, err)
    }
    if not found {
        base::fatalf("go: -%s=%s: need path@version", flag, arg)
    }
    (path, version) = (strings::trim_space(before), strings::trim_space(after))
    {
        let err = module_val::check_import_path(path)
        if err != nil {
            base::fatalf("go: -%s=%s: invalid path: %v", flag, arg, err)
        }
    }
    if not allowed_version_arg(version) {
        base::fatalf("go: -%s=%s: invalid version %q", flag, arg, version)
    }
    return (path, version)
}

// parse_path parses -flag=arg expecting arg to be path (not path@version).
function parse_path(flag: string, arg: string) -> string {
    let mutable path: string = ""
    if strings::contains(arg, "@") {
        base::fatalf("go: -%s=%s: need just path, not path@version", flag, arg)
    }
    path = arg
    {
        let err = module_val::check_import_path(path)
        if err != nil {
            base::fatalf("go: -%s=%s: invalid path: %v", flag, arg, err)
        }
    }
    return path
}

// parse_path_version_optional parses path[@version], using adj to
// describe any errors.
function parse_path_version_optional(adj: string, arg: string, allow_dir_path: boolean) -> (string, string, Error) {
    let mutable path: string = ""
    let mutable version: string = ""
    let mutable err: Error = nil
    if allow_dir_path and modfile::is_directory_path(arg) {
        return (arg, "", nil)
    }
    let (before, after, found, _re_2_3) = modload::parse_path_version(arg)
    err = _re_2_3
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
            return (path, version, fmt::errorf("invalid %s path: %v", adj, err))
        }
    }
    if path != arg and not allowed_version_arg(version) {
        return (path, version, fmt::errorf("invalid %s version: %q", adj, version))
    }
    return (path, version, nil)
}

// parse_version_interval parses a single version like "v1.2.3" or a closed
// interval like "[v1.2.3,v1.4.5]". Note that a single version has the same
// representation as an interval with equal upper and lower bounds: both
// Low and High are set.
function parse_version_interval(arg: string) -> (modfile::VersionInterval, Error) {
    if not strings::has_prefix(arg, "[") {
        if not allowed_version_arg(arg) {
            return (modfile::VersionInterval {}, fmt::errorf("invalid version: %q", arg))
        }
        return (modfile::VersionInterval { low: arg, high: arg }, nil)
    }
    if not strings::has_suffix(arg, "]") {
        return (modfile::VersionInterval {}, fmt::errorf("invalid version interval: %q", arg))
    }
    let s = arg[1..<arg.length() - 1]
    let (before, after, found) = strings::cut(s, ",")
    if not found {
        return (modfile::VersionInterval {}, fmt::errorf("invalid version interval: %q", arg))
    }
    let low = strings::trim_space(before)
    let high = strings::trim_space(after)
    if not allowed_version_arg(low) or not allowed_version_arg(high) {
        return (modfile::VersionInterval {}, fmt::errorf("invalid version interval: %q", arg))
    }
    return (modfile::VersionInterval { low: low, high: high }, nil)
}

// allowed_version_arg returns whether a token may be used as a version in go.mod.
// We don't call modfile.CheckPathVersion, because that insists on versions
// being in semver form, but here we want to allow versions like "master" or
// "1234abcdef", which the go command will resolve the next time it runs (or
// during -fix).  Even so, we need to make sure the version is a valid token.
function allowed_version_arg(arg: string) -> boolean {
    return not modfile::must_quote(arg)
}

// flag_godebug implements the -godebug flag.
function flag_godebug(arg: string) {
    let (key, value, ok) = strings::cut(arg, "=")
    if not ok or strings::contains_any(arg, "\"`',") {
        base::fatalf("go: -godebug=%s: need key=value", arg)
    }
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_godebug(key, value)
            if err != nil {
                base::fatalf("go: -godebug=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_godebug implements the -dropgodebug flag.
function flag_drop_godebug(arg: string) {
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_godebug(arg)
            if err != nil {
                base::fatalf("go: -dropgodebug=%s: %v", arg, err)
            }
        }
    })
}

// flag_require implements the -require flag.
function flag_require(arg: string) {
    let (path, version) = parse_path_version("require", arg)
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_require(path, version)
            if err != nil {
                base::fatalf("go: -require=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_require implements the -droprequire flag.
function flag_drop_require(arg: string) {
    let path = parse_path("droprequire", arg)
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_require(path)
            if err != nil {
                base::fatalf("go: -droprequire=%s: %v", arg, err)
            }
        }
    })
}

// flag_exclude implements the -exclude flag.
function flag_exclude(arg: string) {
    let (path, version) = parse_path_version("exclude", arg)
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_exclude(path, version)
            if err != nil {
                base::fatalf("go: -exclude=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_exclude implements the -dropexclude flag.
function flag_drop_exclude(arg: string) {
    let (path, version) = parse_path_version("dropexclude", arg)
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_exclude(path, version)
            if err != nil {
                base::fatalf("go: -dropexclude=%s: %v", arg, err)
            }
        }
    })
}

// flag_replace implements the -replace flag.
function flag_replace(arg: string) {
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
    let (new_path, new_version, _re_3_2) = parse_path_version_optional("new", new, true)
    err = _re_3_2
    if err != nil {
        base::fatalf("go: -replace=%s: %v", arg, err)
    }
    if new_path == new and not modfile::is_directory_path(new) {
        base::fatalf("go: -replace=%s: unversioned new path must be local directory", arg)
    }
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_replace(old_path, old_version, new_path, new_version)
            if err != nil {
                base::fatalf("go: -replace=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_replace implements the -dropreplace flag.
function flag_drop_replace(arg: string) {
    let (path, version, err) = parse_path_version_optional("old", arg, true)
    if err != nil {
        base::fatalf("go: -dropreplace=%s: %v", arg, err)
    }
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_replace(path, version)
            if err != nil {
                base::fatalf("go: -dropreplace=%s: %v", arg, err)
            }
        }
    })
}

// flag_retract implements the -retract flag.
function flag_retract(arg: string) {
    let (vi, err) = parse_version_interval(arg)
    if err != nil {
        base::fatalf("go: -retract=%s: %v", arg, err)
    }
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_retract(vi, "")
            if err != nil {
                base::fatalf("go: -retract=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_retract implements the -dropretract flag.
function flag_drop_retract(arg: string) {
    let (vi, err) = parse_version_interval(arg)
    if err != nil {
        base::fatalf("go: -dropretract=%s: %v", arg, err)
    }
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_retract(vi)
            if err != nil {
                base::fatalf("go: -dropretract=%s: %v", arg, err)
            }
        }
    })
}

// flag_tool implements the -tool flag.
function flag_tool(arg: string) {
    let path = parse_path("tool", arg)
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_tool(path)
            if err != nil {
                base::fatalf("go: -tool=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_tool implements the -droptool flag.
function flag_drop_tool(arg: string) {
    let path = parse_path("droptool", arg)
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_tool(path)
            if err != nil {
                base::fatalf("go: -droptool=%s: %v", arg, err)
            }
        }
    })
}

// flag_ignore implements the -ignore flag.
function flag_ignore(arg: string) {
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.add_ignore(arg)
            if err != nil {
                base::fatalf("go: -ignore=%s: %v", arg, err)
            }
        }
    })
}

// flag_drop_ignore implements the -dropignore flag.
function flag_drop_ignore(arg: string) {
    edits = edits.appending(function(mutable f: &modfile::File) {
        {
            let err = f.drop_ignore(arg)
            if err != nil {
                base::fatalf("go: -dropignore=%s: %v", arg, err)
            }
        }
    })
}

// FileJSON is the -json output data structure.
struct FileJSON {
    export module: EditModuleJSON,
    export go: string `json:",omitempty"`,
    export toolchain: string `json:",omitempty"`,
    export go_debug: [DebugJSON] `json:",omitempty"`,
    export require: [RequireJSON] `json:",omitempty"`,
    export exclude: [module_val::Version] `json:",omitempty"`,
    export replace: [ReplaceJSON] `json:",omitempty"`,
    export retract: [RetractJSON] `json:",omitempty"`,
    export tool: [ToolJSON] `json:",omitempty"`,
    export ignore: [IgnoreJSON] `json:",omitempty"`,
}

struct EditModuleJSON {
    export path: string,
    export deprecated: string `json:",omitempty"`,
}

struct DebugJSON {
    export key: string,
    export value: string,
}

struct RequireJSON {
    export path: string,
    export version: string `json:",omitempty"`,
    export indirect: boolean `json:",omitempty"`,
}

struct ReplaceJSON {
    export old: module_val::Version,
    export new: module_val::Version,
}

struct RetractJSON {
    export low: string `json:",omitempty"`,
    export high: string `json:",omitempty"`,
    export rationale: string `json:",omitempty"`,
}

struct ToolJSON {
    export path: string,
}

struct IgnoreJSON {
    export path: string,
}

// edit_print_json prints the -json output.
function edit_print_json(mod_file: &modfile::File) {
    let mutable f = FileJSON {}
    if mod_file.module != nil {
        f.module = EditModuleJSON { path: mod_file.module.mod.path, deprecated: mod_file.module.deprecated }
    }
    if mod_file.go != nil {
        f.go = mod_file.go.version
    }
    if mod_file.toolchain != nil {
        f.toolchain = mod_file.toolchain.name
    }
    for r in mod_file.require {
        f.require = f.require.appending(RequireJSON { path: r.mod.path, version: r.mod.version, indirect: r.indirect })
    }
    for x in mod_file.exclude {
        f.exclude = f.exclude.appending(x.mod)
    }
    for r in mod_file.replace {
        f.replace = f.replace.appending(ReplaceJSON { old: r.old, new: r.new })
    }
    for r in mod_file.retract {
        f.retract = f.retract.appending(RetractJSON { low: r.version_interval.low, high: r.version_interval.high, rationale: r.rationale })
    }
    for t in mod_file.tool {
        f.tool = f.tool.appending(ToolJSON { path: t.path })
    }
    for i in mod_file.ignore {
        f.ignore = f.ignore.appending(IgnoreJSON { path: i.path })
    }
    for d in mod_file.godebug {
        f.go_debug = f.go_debug.appending(DebugJSON { key: d.key, value: d.value })
    }
    let (mutable data, err) = json::marshal_indent(&f, "", "\t")
    if err != nil {
        base::fatalf("go: internal error: %v", err)
    }
    data = data.appending('\n')
    os::stdout.write(data)
}
