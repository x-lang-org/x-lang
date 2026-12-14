// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modcmd/verify.go
module modcmd

import bytes
import context
import errors
import fmt
import io.fs
import os
import runtime
import cmd.go.internal.base
import cmd.go.internal.gover
import cmd.go.internal.modfetch
import cmd.go.internal.modload
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/sumdb/dirhash"

let mutable cmd_verify = &base::Command {
    usage_line: "go mod verify",
    short: "verify dependencies have expected content",
    long: "\nVerify checks that the dependencies of the current module,\nwhich are stored in a local downloaded source cache, have not been\nmodified since being downloaded. If all the modules are unmodified,\nverify prints \"all modules verified.\" Otherwise it reports which\nmodules have been changed and causes 'go mod' to exit with a\nnon-zero status.\n\nSee https://go.dev/ref/mod#go-mod-verify for more about 'go mod verify'.\n\t",
    run: run_verify,
}

function init() {
    base::add_chdir_flag(&cmd_verify.flag)
    base::add_mod_common_flags(&cmd_verify.flag)
}

function run_verify(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if args.length() != 0 {
        base::fatalf("go: verify takes no arguments")
    }
    module_loader.force_use_modules = true
    module_loader.root_mode = modload::NEED_ROOT
    // Only verify up to GOMAXPROCS zips at once.
    struct Token {}
    let sem = Channel<Token>::new(runtime::gomaxprocs(0))
    let (mutable mg, err) = modload::load_mod_graph(module_loader, ctx, "")
    if err != nil {
        base::fatal(err)
    }
    let mods = mg.build_list()
    let mutable errs_chans = ([Channel<[Error]>])::with_length(mods.length())
    for (i, mod) in mods {
        sem.send(Token {})
        let errsc = Channel<[Error]>::new(1)
        errs_chans[i] = errsc
        let mod = mod
        concurrently { function() {
            errsc.send(verify_mod(module_loader, ctx, mod))
            sem.receive()
        }() }
    }
    let mutable ok = true
    for errsc in errs_chans {
        let errs = errsc.receive()
        for err in errs {
            base::errorf("%s", err)
            ok = false
        }
    }
    if ok {
        fmt::printf("all modules verified\n")
    }
}

function verify_mod(mutable ld: &modload::Loader, ctx: context::Context, mod: module_val::Version) -> [Error] {
    if gover::is_toolchain(mod.path) {
        return nil
    }
    if ld.main_modules.contains(mod.path) {
        return nil
    }
    let mutable errs: [Error] = nil
    let (zip, mutable zip_err) = modfetch::cache_path(ctx, mod, "zip")
    if zip_err == nil {
        (_, zip_err) = os::stat(zip)
    }
    let (dir, dir_err) = modfetch::download_dir(ctx, mod)
    let (data, err) = os::read_file(zip + "hash")
    if err != nil {
        if zip_err != nil and errors::is(zip_err, fs::err_not_exist) and dir_err != nil and errors::is(dir_err, fs::err_not_exist) {
            return nil
        }
        errs = errs.appending(fmt::errorf("%s %s: missing ziphash: %v", mod.path, mod.version, err))
        return errs
    }
    let h = bytes::trim_space(data) as string
    if zip_err != nil and errors::is(zip_err, fs::err_not_exist) {
    } else {
        let (h_z, err) = dirhash::hash_zip(zip, dirhash::default_hash)
        if err != nil {
            errs = errs.appending(fmt::errorf("%s %s: %v", mod.path, mod.version, err))
            return errs
        } else if h_z != h {
            errs = errs.appending(fmt::errorf("%s %s: zip has been modified (%v)", mod.path, mod.version, zip))
        }
    }
    if dir_err != nil and errors::is(dir_err, fs::err_not_exist) {
    } else {
        let (h_d, err) = dirhash::hash_dir(dir, mod.path + "@" + mod.version, dirhash::default_hash)
        if err != nil {
            errs = errs.appending(fmt::errorf("%s %s: %v", mod.path, mod.version, err))
            return errs
        }
        if h_d != h {
            errs = errs.appending(fmt::errorf("%s %s: dir has been modified (%v)", mod.path, mod.version, dir))
        }
    }
    return errs
}
