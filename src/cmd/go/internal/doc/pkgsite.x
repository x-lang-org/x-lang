// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap

// Translated from go1.27.5 src/cmd/go/internal/doc/pkgsite.go
module doc

import context
import errors
import fmt
import net
import net.url
import os
import os.exec
import path.filepath
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.work

// PKGSITE_CMD_INTERNAL_DOC_VERSION controls the version of the golang.org/x/pkgsite/cmd/internal/doc
// module to build in buildPkgsite.
// This version is maintained, like other golang.org/x dependencies, via the go.dev/issue/36905 process.
// To make that process easier, the exact name and file location of this constant are known
// to the [golang.org/x/build/cmd/updatestd] command. If this constant needs to be renamed
// or moved to another .go file, update that code too.
const PKGSITE_CMD_INTERNAL_DOC_VERSION = "v0.0.0-20260722200430-7c7eca789259"

// pick_unused_port finds an unused port by trying to listen on port 0
// and letting the OS pick a port, then closing that connection and
// returning that port number.
// This is inherently racy.
function pick_unused_port() -> (integer, Error) {
    let (l, err) = net::listen("tcp", "localhost:0")
    if err != nil {
        return (0, err)
    }
    let port = (assert_as<&net::TCPAddr>(l.addr())).port
    {
        let err = l.close()
        if err != nil {
            return (0, err)
        }
    }
    return (port, nil)
}

// build_pkgsite builds a pkgsite binary whose build may be cached.
function build_pkgsite(ctx: context::Context) -> string {
    load::clear_package_cache()
    let mutable loader = modload::new_loader()
    loader.force_use_modules = true
    loader.root_mode = modload::NO_ROOT
    loader.allow_missing_module_imports()
    modload::init(loader)
    work::build_init(loader)
    let mutable b = work::new_builder("", loader.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let mutable version = PKGSITE_CMD_INTERNAL_DOC_VERSION
    if os::getenv("TEST_GODOC_BUILD_ONLY") != "" {
        version = "v0.1.0"
    }
    let pkg_vers = "golang.org/x/pkgsite/cmd/internal/doc@" + version
    let pkg_opts = load::PackageOpts { main_only: true }
    let (pkgs, err) = load::packages_and_errors_outside_module(loader, ctx, pkg_opts, [pkg_vers])
    if err != nil {
        base::fatal(err)
    }
    if pkgs.length() == 0 {
        base::fatalf("go: internal error: no packages loaded for %s", pkg_vers)
    }
    if pkgs.length() > 1 {
        base::fatalf("go: internal error: pattern %s matches multiple packages", pkg_vers)
    }
    let mutable p = pkgs[0]
    p.internal.omit_debug = true
    p.internal.exe_name = p.default_exec_name()
    load::check_package_errors([p])
    let mutable a = b.link_action(loader, work::MODE_BUILD, work::MODE_BUILD, p)
    a.cache_executable = true
    b.do(ctx, a)
    {
        let cached = a.cached_executable()
        if cached != "" {
            return cached
        }
    }
    return a.built_target()
}

function do_pkgsite(ctx: context::Context, url_path: string, fragment: string) -> Error {
    let (port, mutable err) = pick_unused_port()
    if err != nil {
        return fmt::errorf("failed to find port for documentation server: %v", err)
    }
    let addr = fmt::sprintf("localhost:%d", port)
    let mutable path: string = ""
    (path, err) = url::join_path("http://" + addr, url_path)
    if err != nil {
        return fmt::errorf("internal error: failed to construct url: %v", err)
    }
    if fragment != "" {
        path += "#" + fragment
    }
    {
        let file = os::getenv("TEST_GODOC_URL_FILE")
        if file != "" {
            return os::write_file(file, (path + "\n") as [byte], 0o666)
        }
    }
    base::start_sig_handlers()
    let mutable env = os::environ()
    let mutable vars: string = ""
    (vars, err) = run_cmd(env, go_cmd(), "env", "GOPROXY", "GOMODCACHE")
    let fields = strings::fields(vars)
    if err == nil and fields.length() == 2 {
        let goproxy = fields[0]
        let mutable gomodcache = fields[1]
        gomodcache = filepath::join(gomodcache, "cache", "download")
        if strings::has_prefix(gomodcache, "/") {
            gomodcache = "file://" + gomodcache
        } else {
            gomodcache = "file:///" + filepath::to_slash(gomodcache)
        }
        env = env.appending("GOPROXY=" + gomodcache + "," + goproxy)
    }
    let pkgsite = build_pkgsite(ctx)
    if os::getenv("TEST_GODOC_BUILD_ONLY") != "" {
        {
            let (_, err) = os::stat(pkgsite)
            if err != nil {
                return fmt::errorf("built pkgsite binary does not exist: %w", err)
            }
        }
        return nil
    }
    let mutable cmd = exec::command(pkgsite, "-gorepo", cfg::goroot, "-http", addr, "-open", path)
    cmd.env = env
    cmd.stdout = os::stderr
    cmd.stderr = os::stderr
    {
        let err = cmd.run()
        if err != nil {
            {
                let (mutable ee, ok) = errors::as_type<&exec::ExitError>(err)
                if ok {
                    os::exit(ee.process_state.exit_code())
                }
            }
            return err
        }
    }
    return nil
}
