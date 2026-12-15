// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/go/internal/doc/mod.x
module doc

import context
import debug.buildinfo
import fmt
import os.exec
import cmd.x.internal.load
import cmd.x.internal.modload

// load_versioned loads a package at a specific version.
function load_versioned(ctx: context::Context, loader: &modload::Loader, pkg_path: string, version: string) -> (&load::Package, Error) {
    let opts = load::PackageOpts {}
    let args = [fmt::sprintf("%s@%s", pkg_path, version)]
    let (pkgs, err) = load::packages_and_errors_outside_module(loader, ctx, opts, args)
    if err != nil {
        return (nil, err)
    }
    if pkgs.length() != 1 {
        return (nil, fmt::errorf("incorrect number of packages: want 1, got %d", pkgs.length()))
    }
    return (pkgs[0], nil)
}

// infer_version checks if the argument matches a command on $PATH and returns its module path and version.
function infer_version(arg: string) -> (string, string, boolean) {
    let (path, mutable err) = exec::look_path(arg)
    if err != nil {
        return ("", "", false)
    }
    let mutable bi: &buildinfo::BuildInfo = nil
    (bi, err) = buildinfo::read_file(path)
    if err != nil {
        return ("", "", false)
    }
    if bi.main.path == "" or bi.main.version == "" {
        return ("", "", false)
    }
    return (bi.path, bi.main.version, true)
}
