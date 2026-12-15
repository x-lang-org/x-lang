// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tool implements the “go tool” command.

// X 0.0.1 — src/cmd/go/internal/tool/tool.x
module tool

import cmd.internal.telemetry.counter
import context
import encoding.json
import errors
import flag
import fmt
import go.build
import internal.platform
import maps
import os
import os.exec
import os.signal
import path
import slices
import sort
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modindex
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.work

export let mutable cmd_tool = &base::Command {
    run: run_tool,
    usage_line: "x tool [-n] command [args...]",
    short: "run specified X tool",
    long: "\nTool runs the go tool command identified by the arguments.\n\nGo ships with a number of builtin tools, and additional tools\nmay be defined in the go.mod of the current module. 'go get -tool'\ncan be used to define additional tools in the current module's\ngo.mod file. See 'go help get' for more information.\n\nThe command can be specified using the full package path to the tool declared with\na tool directive. The default binary name of the tool, which is the last component of\nthe package path, excluding the major version suffix, can also be used if it is unique\namong declared tools.\n\nWith no arguments it prints the list of known tools.\n\nThe -n flag causes tool to print the command that would be\nexecuted but not execute it.\n\nThe -modfile=file.mod build flag causes tool to use an alternate file\ninstead of the go.mod in the module root directory.\n\nTool also provides the -C, -overlay, and -modcacherw build flags.\n\nThe go command places $GOROOT/bin at the beginning of $PATH in the\nenvironment of commands run via tool directives, so that they use the\nsame 'go' as the parent 'go tool'.\n\nFor more about build flags, see 'go help build'.\n\nFor more about each builtin tool command, see 'go doc cmd/<command>'.\n",
}

let mutable tool_n: boolean

// Return whether tool can be expected in the gccgo tool directory.
// Other binaries could be in the same directory so don't
// show those with the 'go tool' command.
function is_gccgo_tool(tool: string) -> boolean {
    when tool is {
        "cgo" | "fix" | "cover" | "godoc" | "vet" => {
            return true
        }
    }
    return false
}

function init() {
    base::add_chdir_flag(&cmd_tool.flag)
    base::add_mod_common_flags(&cmd_tool.flag)
    cmd_tool.flag.bool_var(&tool_n, "n", false, "")
}

function run_tool(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let module_loader = modload::new_loader()
    if args.length() == 0 {
        counter::inc("go/subcommand:tool")
        list_tools(module_loader, ctx)
        return
    }
    let tool_name = args[0]
    let (tool_path, err) = base::tool_path(tool_name)
    if err != nil {
        if tool_name == "dist" and args.length() > 1 and args[1] == "list" {
            if impersonate_dist_list(args[2..]) {
                counter::inc("go/subcommand:tool-dist")
                return
            }
        }
        {
            let tool = load_builtin_tool(tool_name)
            if tool != "" {
                counter::inc("go/subcommand:tool-" + tool_name)
                build_and_run_builtin_tool(module_loader, ctx, tool_name, tool, args[1..])
                return
            }
        }
        let tool = load_mod_tool(module_loader, ctx, tool_name)
        if tool != "" {
            build_and_run_modtool(module_loader, ctx, tool_name, tool, args[1..])
            return
        }
        counter::inc("go/subcommand:tool-unknown")
        _ = base::tool(tool_name)
    } else {
        counter::inc("go/subcommand:tool-" + tool_name)
    }
    run_built_tool(tool_name, nil, ([string]) { tool_path }.extend(args[1..]))
}

// list_tools prints a list of the available tools in the tools directory.
function list_tools(mutable ld: &modload::Loader, ctx: context::Context) {
    let (mutable f, mutable err) = os::open(build::tool_dir)
    if err != nil {
        fmt::fprintf(os::stderr, "go: no tool directory: %s\n", err)
        base::set_exit_status(2)
        return
    }
    defer f.close()
    let (names, _re_0_1) = f.readdirnames(-1)
    err = _re_0_1
    if err != nil {
        fmt::fprintf(os::stderr, "go: can't read tool directory: %s\n", err)
        base::set_exit_status(2)
        return
    }
    let mutable ambiguous = ({string: boolean})::new()
    sort::strings(names)
    for name in names {
        ambiguous[name] = true
        name = strings::trim_suffix(strings::to_lower(name), cfg::tool_exe_suffix())
        if cfg::build_toolchain_name == "gccgo" and not is_gccgo_tool(name) {
            continue
        }
        fmt::println(name)
    }
    ld.init_workfile()
    modload::load_mod_file(ld, ctx)
    let mod_tools = slices::sorted(maps::keys(ld.main_modules.tools()))
    let mutable seen = ({string: boolean})::new()
    for tool in mod_tools {
        let alias = default_exec_name(tool)
        when {
            ambiguous[alias] => {
                continue
            }
            seen[alias] => {
                ambiguous[alias] = true
            }
            _ => {
                seen[alias] = true
            }
        }
    }
    for tool in mod_tools {
        {
            let alias = default_exec_name(tool)
            if not ambiguous[alias] {
                fmt::printf("%s (%s)\n", alias, tool)
                continue
            }
        }
        fmt::println(tool)
    }
}

function impersonate_dist_list(args: [string]) -> boolean {
    let mutable fs = flag::new_flag_set("go tool dist list", flag::CONTINUE_ON_ERROR)
    let json_flag = fs.bool("json", false, "produce JSON output")
    let broken_flag = fs.bool("broken", false, "include broken ports")
    _ = fs.bool("v", false, "emit extra information")
    {
        let err = fs.parse(args)
        if err != nil or fs.args().length() > 0 {
            return false
        }
    }
    if not (*json_flag) {
        for p in platform::list {
            if not (*broken_flag) and platform::broken(p.goos, p.goarch) {
                continue
            }
            fmt::println(p)
        }
        return true
    }
    struct JsonResult {
        export goos: string,
        export goarch: string,
        export cgo_supported: boolean,
        export first_class: boolean,
        export broken: boolean `json:",omitempty"`,
    }
    let mutable results: [JsonResult] = nil
    for p in platform::list {
        let broken = platform::broken(p.goos, p.goarch)
        if broken and not (*broken_flag) {
            continue
        }
        if *json_flag {
            results = results.appending(JsonResult {
                goos: p.goos,
                goarch: p.goarch,
                cgo_supported: platform::cgo_supported(p.goos, p.goarch),
                first_class: platform::first_class(p.goos, p.goarch),
                broken: broken,
            })
        }
    }
    let (out, err) = json::marshal_indent(results, "", "\t")
    if err != nil {
        return false
    }
    os::stdout.write(out)
    return true
}

function default_exec_name(import_path: string) -> string {
    let mutable p = load::Package {}
    p.package_public.import_path = import_path
    return p.default_exec_name()
}

function load_builtin_tool(tool_name: string) -> string {
    if not base::valid_tool_name(tool_name) {
        return ""
    }
    let cmd_tool = path::join("cmd", tool_name)
    if not modindex::is_standard_package(cfg::goroot, cfg::build_context.compiler, cmd_tool) {
        return ""
    }
    let p = &load::Package { package_public: load::PackagePublic { name: "main", import_path: cmd_tool, goroot: true } }
    if load::install_target_dir(p) != load::TO_TOOL {
        return ""
    }
    return cmd_tool
}

function load_mod_tool(mutable ld: &modload::Loader, ctx: context::Context, name: string) -> string {
    ld.init_workfile()
    modload::load_mod_file(ld, ctx)
    let mutable matches = ([string])::with_length(0)
    for tool in ld.main_modules.tools().keys() {
        if tool == name or default_exec_name(tool) == name {
            matches = matches.appending(tool)
        }
    }
    if matches.length() == 1 {
        return matches[0]
    }
    if matches.length() > 1 {
        let mutable message = fmt::sprintf("tool %q is ambiguous; choose one of:\n\t", name)
        for tool in matches {
            message += tool + "\n\t"
        }
        base::fatal(errors::new(message))
    }
    return ""
}

function built_tool(run_action: &work::Action) -> string {
    let mutable link_action = run_action.deps[0]
    if tool_n {
        {
            let cached = link_action.cached_executable()
            if cached != "" {
                return cached
            }
        }
    }
    return link_action.built_target()
}

function build_and_run_builtin_tool(mutable ld: &modload::Loader, ctx: context::Context, tool_name: string, tool: string, args: [string]) {
    cfg::force_host()
    ld.root_mode = modload::NO_ROOT
    let run_func = function(b: &work::Builder, ctx: context::Context, a: &work::Action) -> Error {
        let cmdline = str::string_list(built_tool(a), a.args)
        return run_built_tool(tool_name, nil, cmdline)
    }
    build_and_run_tool(ld, ctx, tool, args, run_func)
}

function build_and_run_modtool(ld: &modload::Loader, ctx: context::Context, tool_name: string, tool: string, args: [string]) {
    let run_func = function(b: &work::Builder, ctx: context::Context, a: &work::Action) -> Error {
        let cmdline = str::string_list(work::find_exec_cmd(), built_tool(a), a.args)
        let mutable env = slices::clip(cfg::orig_env)
        env = base::append_path(env)
        return run_built_tool(tool_name, env, cmdline)
    }
    build_and_run_tool(ld, ctx, tool, args, run_func)
}

function build_and_run_tool(ld: &modload::Loader, ctx: context::Context, tool: string, args: [string], run_tool: work::ActorFunc) {
    work::build_init(ld)
    let mutable b = work::new_builder("", ld.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let pkg_opts = load::PackageOpts { main_only: true }
    let mutable p = load::packages_and_errors(ld, ctx, pkg_opts, [tool])[0]
    p.internal.omit_debug = true
    p.internal.exe_name = p.default_exec_name()
    let mutable a1 = b.link_action(ld, work::MODE_BUILD, work::MODE_BUILD, p)
    a1.cache_executable = true
    let a = &work::Action { mode: "go tool", actor: run_tool, args: args, deps: [a1] }
    b.do(ctx, a)
}

function run_built_tool(tool_name: string, env: [string], cmdline: [string]) -> Error {
    if tool_n {
        fmt::println(strings::join(cmdline, " "))
        return nil
    }
    let mutable tool_cmd = &exec::Cmd { path: cmdline[0], args: cmdline, stdin: os::stdin, stdout: os::stdout, stderr: os::stderr, env: env }
    let mutable err = tool_cmd.start()
    if err == nil {
        let c = Channel<os::Signal>::new(100)
        signal::notify(c, signals_to_forward...)
        concurrently { function() {
            for sig in c {
                tool_cmd.process.signal(sig)
            }
        }() }
        err = tool_cmd.wait()
        signal::stop(c)
        c.close()
    }
    if err != nil {
        let (mutable e, ok) = try_as<&exec::ExitError>(err)
        if not ok or not e.process_state.exited() or cfg::build_x {
            fmt::fprintf(os::stderr, "go tool %s: %s\n", tool_name, err)
        }
        if ok {
            let mutable n = e.process_state.exit_code()
            if n == -1 {
                n = 1
            }
            base::set_exit_status(n)
        } else {
            base::set_exit_status(1)
        }
    }
    return nil
}
