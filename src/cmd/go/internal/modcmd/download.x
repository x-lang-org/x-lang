// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/modcmd/download.x
module modcmd

import context
import encoding.json
import errors
import os
import runtime
import sync
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.modfetch
import cmd.go.internal.modfetch.codehost
import cmd.go.internal.modload
import cmd.go.internal.toolchain
import "golang.org/x/mod/module" as module_val

let mutable cmd_download = &base::Command { usage_line: "x mod download [-x] [-json] [-reuse=old.json] [modules]", short: "download modules to local cache", long: "\nDownload downloads the named modules, which can be module patterns selecting\ndependencies of the main module or module queries of the form path@version.\n\nWith no arguments, download applies to the modules needed to build and test\nthe packages in the main module: the modules explicitly required by the main\nmodule if it is at 'go 1.17' or higher, or all transitively-required modules\nif at 'go 1.16' or lower.\n\nThe go command will automatically download modules as needed during ordinary\nexecution. The \"go mod download\" command is useful mainly for pre-filling\nthe local cache or to compute the answers for a Go module proxy.\n\nBy default, download writes nothing to standard output. It may print progress\nmessages and errors to standard error.\n\nThe -json flag causes download to print a sequence of JSON objects\nto standard output, describing each downloaded module (or failure),\ncorresponding to this Go struct:\n\n    type Module struct {\n        Path     string // module path\n        Query    string // version query corresponding to this version\n        Version  string // module version\n        Error    string // error loading module\n        Info     string // absolute path to cached .info file\n        GoMod    string // absolute path to cached .mod file\n        Zip      string // absolute path to cached .zip file\n        Dir      string // absolute path to cached source root directory\n        Sum      string // checksum for path, version (as in go.sum)\n        GoModSum string // checksum for go.mod (as in go.sum)\n        Origin   any    // provenance of module\n        Reuse    bool   // reuse of old module info is safe\n    }\n\nThe -reuse flag accepts the name of file containing the JSON output of a\nprevious 'go mod download -json' invocation. The go command may use this\nfile to determine that a module is unchanged since the previous invocation\nand avoid redownloading it. Modules that are not redownloaded will be marked\nin the new output by setting the Reuse field to true. Normally the module\ncache provides this kind of reuse automatically; the -reuse flag can be\nuseful on systems that do not preserve the module cache.\n\nThe -x flag causes download to print the commands download executes.\n\nSee https://go.dev/ref/mod#go-mod-download for more about 'go mod download'.\n\nSee https://go.dev/ref/mod#version-queries for more about version queries.\n\t" }

let download_json = cmd_download.flag.bool("json", false, "")

let download_reuse = cmd_download.flag.string("reuse", "", "")

function init() {
    cmd_download.run = run_download
    cmd_download.flag.bool_var(&cfg::build_x, "x", false, "")
    base::add_chdir_flag(&cmd_download.flag)
    base::add_mod_common_flags(&cmd_download.flag)
}

// A ModuleJSON describes the result of go mod download.
export struct ModuleJSON {
    export path: string `json:",omitempty"`,
    export version: string `json:",omitempty"`,
    export query: string `json:",omitempty"`,
    export error: string `json:",omitempty"`,
    export info: string `json:",omitempty"`,
    export go_mod: string `json:",omitempty"`,
    export zip: string `json:",omitempty"`,
    export dir: string `json:",omitempty"`,
    export sum: string `json:",omitempty"`,
    export go_mod_sum: string `json:",omitempty"`,
    export origin: &codehost::Origin `json:",omitempty"`,
    export reuse: boolean `json:",omitempty"`,
}

function run_download(ctx: context::Context, cmd: &base::Command, mutable args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    module_loader.force_use_modules = true
    modload::explicit_write_go_mod = true
    let have_explicit_args = args.length() > 0
    if module_loader.has_mod_root() or modload::work_file_path(module_loader) != "" {
        modload::load_mod_file(module_loader, ctx)
        if have_explicit_args {
            for main_module in module_loader.main_modules.versions() {
                let target_at_upgrade = main_module.path + "@upgrade"
                let target_at_patch = main_module.path + "@patch"
                for arg in args {
                    when arg is {
                        main_module.path | target_at_upgrade | target_at_patch => {
                            os::stderr.write_string("go: skipping download of " + arg + " that resolves to the main module\n")
                        }
                    }
                }
            }
        } else if modload::work_file_path(module_loader) != "" {
            args = ["all"]
        } else {
            let main_module = module_loader.main_modules.versions()[0]
            let mod_file = module_loader.main_modules.mod_file(main_module)
            if mod_file.go == nil or gover::compare(mod_file.go.version, gover::EXPLICIT_INDIRECT_VERSION) < 0 {
                if mod_file.require.length() > 0 {
                    args = ["all"]
                }
            } else {
                let (_, err) = modload::load_mod_graph(module_loader, ctx, "")
                if err != nil {
                    toolchain::switch_or_fatal(module_loader, ctx, err)
                }
                for m in mod_file.require {
                    args = args.appending(m.mod.path)
                }
            }
        }
    }
    if args.length() == 0 {
        if module_loader.has_mod_root() {
            os::stderr.write_string("go: no module dependencies to download\n")
        } else {
            base::errorf("go: no modules specified (see 'go help mod download')")
        }
        base::exit()
    }
    if *download_reuse != "" and module_loader.has_mod_root() {
        base::fatalf("go mod download -reuse cannot be used inside a module")
    }
    let mutable mods: [&ModuleJSON] = nil
    struct Token {}
    let sem = Channel<Token>::new(runtime::gomaxprocs(0))
    let (infos, infos_err) = modload::list_modules(module_loader, ctx, args, 0, *download_reuse)
    if infos_err != nil {
        let mutable sw = toolchain::new_switcher(module_loader)
        sw.error(infos_err)
        if sw.need_switch() {
            sw.switch(ctx)
        }
    }
    if not have_explicit_args and modload::work_file_path(module_loader) == "" {
        {
            let err = modload::write_go_mod(module_loader, ctx, modload::WriteOpts {})
            if err != nil {
                base::fatal(err)
            }
        }
    }
    let mutable download_errs = sync::Map {}
    for info in infos {
        if info.replace != nil {
            info = info.replace
        }
        if info.version == "" and info.error == nil {
            continue
        }
        let mutable m = &ModuleJSON { path: info.path, version: info.version, query: info.query, reuse: info.reuse, origin: info.origin }
        mods = mods.appending(m)
        if info.error != nil {
            m.error = info.error.err
            continue
        }
        if m.reuse {
            continue
        }
        sem.send(Token {})
        concurrently { function() {
            let err = download_module(ctx, module_loader.fetcher(), m)
            if err != nil {
                download_errs.store(m, err)
                m.error = err.error()
            }
            sem.receive()
        }() }
    }
    {
        let mutable n = sem.capacity()
        while n > 0 {
            sem.send(Token {})
            n -= 1
        }
    }
    if have_explicit_args or modload::work_file_path(module_loader) != "" {
        let mutable sw = toolchain::new_switcher(module_loader)
        for m in mods {
            {
                let (erri, ok) = download_errs.load(m)
                if ok {
                    sw.error(assert_as<Error>(erri))
                }
            }
        }
        if sw.need_switch() {
            sw.switch(ctx)
        }
    }
    if *download_json {
        for m in mods {
            let (b, err) = json::marshal_indent(m, "", "\t")
            if err != nil {
                base::fatal(err)
            }
            os::stdout.write(b.appending('\n'))
            if m.error != "" {
                base::set_exit_status(1)
            }
        }
    } else {
        for m in mods {
            if m.error != "" {
                base::error_val(errors::new(m.error))
            }
        }
        base::exit_if_errors()
    }
    if have_explicit_args or modload::work_file_path(module_loader) != "" {
        {
            let err = modload::write_go_mod(module_loader, ctx, modload::WriteOpts {})
            if err != nil {
                base::error_val(err)
            }
        }
    }
    if infos_err != nil {
        base::error_val(infos_err)
    }
}

// download_module runs 'go mod download' for m.Path@m.Version,
// leaving the results (including any error) in m itself.
export function download_module(ctx: context::Context, mutable f: &modfetch::Fetcher, mutable m: &ModuleJSON) -> Error {
    let mutable err: Error = nil
    let (_, file, _re_0_2) = f.info_file(ctx, m.path, m.version)
    err = _re_0_2
    if err != nil {
        return err
    }
    m.info = file
    (m.go_mod, err) = f.go_mod_file(ctx, m.path, m.version)
    if err != nil {
        return err
    }
    (m.go_mod_sum, err) = f.go_mod_sum(ctx, m.path, m.version)
    if err != nil {
        return err
    }
    let mod = module_val::Version { path: m.path, version: m.version }
    (m.zip, err) = f.download_zip(ctx, mod)
    if err != nil {
        return err
    }
    m.sum = modfetch::sum(ctx, mod)
    (m.dir, err) = f.download(ctx, mod)
    return err
}
