// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package run implements the “go run” command.

// Translated from go1.27.5 src/cmd/go/internal/run/run.go
module run

import context
import go.build
import path.filepath
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.work

export let mutable cmd_run = &base::Command { usage_line: "go run [build flags] [-exec xprog] package [arguments...]", short: "compile and run Go program", long: "\nRun compiles and runs the named main Go package.\nTypically the package is specified as a list of .go source files from a single\ndirectory, but it may also be an import path, file system path, or pattern\nmatching a single known package, as in 'go run .' or 'go run my/cmd'.\n\nIf the package argument has a version suffix (like @latest or @v1.0.0),\n\"go run\" builds the program in module-aware mode, ignoring the go.mod file in\nthe current directory or any parent directory, if there is one. This is useful\nfor running programs without affecting the dependencies of the main module.\n\nIf the package argument doesn't have a version suffix, \"go run\" may run in\nmodule-aware mode or GOPATH mode, depending on the GO111MODULE environment\nvariable and the presence of a go.mod file. See 'go help modules' for details.\nIf module-aware mode is enabled, \"go run\" runs in the context of the main\nmodule.\n\nBy default, 'go run' runs the compiled binary directly: 'a.out arguments...'.\nIf the -exec flag is given, 'go run' invokes the binary using xprog:\n\t'xprog a.out arguments...'.\nIf the -exec flag is not given, GOOS or GOARCH is different from the system\ndefault, and a program named go_$GOOS_$GOARCH_exec can be found\non the current search path, 'go run' invokes the binary using that program,\nfor example 'go_js_wasm_exec a.out arguments...'. This allows execution of\ncross-compiled programs when a simulator or other execution method is\navailable.\n\nBy default, 'go run' compiles the binary without generating the information\nused by debuggers, to reduce build time. To include debugger information in\nthe binary, use 'go build'.\n\nThe go command places $GOROOT/bin at the beginning of $PATH in the\nsubprocess environment, so that subprocesses that execute 'go' commands\nuse the same 'go' as their parent.\n\nThe exit status of Run is not the exit status of the compiled binary.\n\nFor more about build flags, see 'go help build'.\nFor more about specifying packages, see 'go help packages'.\n\nSee also: go build.\n\t" }

function init() {
    cmd_run.run = run_run
    work::add_build_flags(cmd_run, work::DEFAULT_BUILD_FLAGS)
    work::add_cover_flags(cmd_run, nil)
    cmd_run.flag.var((&work::exec_cmd) as &base::StringsFlag, "exec", "")
}

function run_run(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    if should_use_outside_module_mode(args) {
        module_loader.force_use_modules = true
        module_loader.root_mode = modload::NO_ROOT
        module_loader.allow_missing_module_imports()
        modload::init(module_loader)
    } else {
        module_loader.init_workfile()
    }
    work::build_init(module_loader)
    let mutable b = work::new_builder("", module_loader.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let mutable i = 0
    while i < args.length() and strings::has_suffix(args[i], ".go") {
        i += 1
    }
    let pkg_opts = load::PackageOpts { main_only: true }
    let mutable p: &load::Package = nil
    if i > 0 {
        let files = args[..<i]
        for file in files {
            if strings::has_suffix(file, "_test.go") {
                base::fatalf("go: cannot run *_test.go files (%s)", file)
            }
        }
        p = load::go_files_package(module_loader, ctx, pkg_opts, files)
    } else if args.length() > 0 and not strings::has_prefix(args[0], "-") {
        let arg = args[0]
        let mutable pkgs: [&load::Package] = nil
        if strings::contains(arg, "@") and not build::is_local_import(arg) and not filepath::is_abs(arg) {
            let mutable err: Error = nil
            (pkgs, err) = load::packages_and_errors_outside_module(module_loader, ctx, pkg_opts, args[..<1])
            if err != nil {
                base::fatal(err)
            }
        } else {
            pkgs = load::packages_and_errors(module_loader, ctx, pkg_opts, args[..<1])
        }
        if pkgs.length() == 0 {
            base::fatalf("go: no packages loaded from %s", arg)
        }
        if pkgs.length() > 1 {
            let mutable names = ([string])::with_capacity(pkgs.length())
            for p in pkgs {
                names = names.appending(p.package_public.import_path)
            }
            base::fatalf("go: pattern %s matches multiple packages:\n\t%s", arg, strings::join(names, "\n\t"))
        }
        p = pkgs[0]
        i += 1
    } else {
        base::fatalf("go: no go files listed")
    }
    let cmd_args = args[i..]
    load::check_package_errors([p])
    if cfg::build_cover {
        load::prepare_for_coverage_build(module_loader, [p])
    }
    p.internal.omit_debug = true
    p.package_public.target = ""
    if p.internal.cmdline_files {
        let mutable src: string = ""
        if p.package_public.go_files.length() > 0 {
            src = p.package_public.go_files[0]
        } else if p.package_public.cgo_files.length() > 0 {
            src = p.package_public.cgo_files[0]
        } else {
            let mutable hint = ""
            if not cfg::build_context.cgo_enabled {
                hint = " (cgo is disabled)"
            }
            base::fatalf("go: no suitable source files%s", hint)
        }
        p.internal.exe_name = src[..<src.length() - ".go".length()]
    } else {
        p.internal.exe_name = p.default_exec_name()
    }
    let mutable a1 = b.link_action(module_loader, work::MODE_BUILD, work::MODE_BUILD, p)
    a1.cache_executable = true
    let a = &work::Action { mode: "go run", actor: build_run_program as work::ActorFunc, args: cmd_args, deps: [a1] }
    b.do(ctx, a)
}

// should_use_outside_module_mode returns whether 'go run' will load packages in
// module-aware mode, ignoring the go.mod file in the current directory. It
// returns true if the first argument contains "@", does not begin with "-"
// (resembling a flag) or end with ".go" (a file). The argument must not be a
// local or absolute file path.
// These rules are slightly different than other commands. Whether or not
// 'go run' uses this mode, it interprets arguments ending with ".go" as files
// and uses arguments up to the last ".go" argument to comprise the package.
// If there are no ".go" arguments, only the first argument is interpreted
// as a package path, since there can be only one package.
function should_use_outside_module_mode(args: [string]) -> boolean {
    return args.length() > 0 and not strings::has_suffix(args[0], ".go") and not strings::has_prefix(args[0], "-") and strings::contains(args[0], "@") and not build::is_local_import(args[0]) and not filepath::is_abs(args[0])
}

// build_run_program is the action for running a binary that has already
// been compiled. We ignore exit status.
function build_run_program(mutable b: &work::Builder, ctx: context::Context, mutable a: &work::Action) -> Error {
    let cmdline = str::string_list(work::find_exec_cmd(), a.deps[0].built_target(), a.args)
    if cfg::build_n or cfg::build_x {
        b.shell(a).show_cmd("", "%s", strings::join(cmdline, " "))
        if cfg::build_n {
            return nil
        }
    }
    base::run_stdin(cmdline)
    return nil
}
