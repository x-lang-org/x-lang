// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/toolchain.go
module modfetch

import context
import fmt
import io
import sort
import strings
import cmd.go.internal.gover
import cmd.go.internal.modfetch.codehost

// A toolchainRepo is a synthesized repository reporting Go toolchain versions.
// It has path "go" or "toolchain". The "go" repo reports versions like "1.2".
// The "toolchain" repo reports versions like "go1.2".
// Note that the repo ONLY reports versions. It does not actually support
// downloading of the actual toolchains. Instead, that is done using
// the regular repo code with "golang.org/toolchain".
// The naming conflict is unfortunate: "golang.org/toolchain"
// should perhaps have been "go.dev/dl", but it's too late.
// For clarity, this file refers to golang.org/toolchain as the "DL" repo,
// the one you can actually download.
struct ToolchainRepo {
    path: string,
    repo: Repo,
}

export function (r: &ToolchainRepo).module_path() -> string {
    return r.path
}

export function (r: &ToolchainRepo).versions(ctx: context::Context, prefix: string) -> (&Versions, Error) {
    let (mutable versions, err) = r.repo.versions(ctx, "")
    if err != nil {
        return (nil, err)
    }
    versions.origin = nil
    let mutable list: [string] = nil
    let mutable have = ({string: boolean})::new()
    let mutable go_prefix = ""
    if r.path == "toolchain" {
        go_prefix = "go"
    }
    for v in versions.list {
        let (v, ok) = dl_to_go(v)
        if not ok {
            continue
        }
        if not have[v] {
            have[v] = true
            list = list.appending(go_prefix + v)
        }
    }
    {
        let v = gover::local()
        if not have[v] {
            list = list.appending(go_prefix + v)
        }
    }
    if r.path == "go" {
        sort::slice(list, function(i: integer, j: integer) -> boolean {
            return gover::compare(list[i], list[j]) < 0
        })
    } else {
        sort::slice(list, function(i: integer, j: integer) -> boolean {
            return gover::compare(gover::from_toolchain(list[i]), gover::from_toolchain(list[j])) < 0
        })
    }
    versions.list = list
    return (versions, nil)
}

export function (r: &ToolchainRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    let mutable prefix = ""
    let mutable v = rev
    v = strings::trim_prefix(v, "go")
    if r.path == "toolchain" {
        prefix = "go"
    }
    if not gover::is_valid(v) {
        return (nil, fmt::errorf("invalid %s version %s", r.path, rev))
    }
    if r.path == "go" and gover::compare(v, gover::local()) <= 0 {
        return (&RevInfo { version: prefix + v }, nil)
    }
    if r.path == "toolchain" and v == gover::local() {
        return (&RevInfo { version: prefix + v }, nil)
    }
    if gover::is_lang(v) {
        return (nil, fmt::errorf("go language version %s is not a toolchain version", rev))
    }
    let (info, err) = r.repo.stat(ctx, go_to_dl(v, "linux", "amd64"))
    if err != nil {
        return (nil, err)
    }
    return (&RevInfo { version: prefix + v, time: info.time }, nil)
}

export function (mutable r: &ToolchainRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    let (versions, err) = r.versions(ctx, "")
    if err != nil {
        return (nil, err)
    }
    let mutable max: string = ""
    for v in versions.list {
        if max == "" or gover::mod_compare(r.path, v, max) > 0 {
            max = v
        }
    }
    return r.stat(ctx, max)
}

export function (r: &ToolchainRepo).go_mod(ctx: context::Context, version: string) -> ([byte], Error) {
    return (("module " + r.path + "\n") as [byte], nil)
}

export function (r: &ToolchainRepo).zip(ctx: context::Context, dst: io::Writer, version: string) -> Error {
    return fmt::errorf("invalid use of toolchainRepo: Zip")
}

export function (r: &ToolchainRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return fmt::errorf("invalid use of toolchainRepo: CheckReuse")
}

// go_to_dl converts a Go version like "1.2" to a DL module version like "v0.0.1-go1.2.linux-amd64".
function go_to_dl(v: string, goos: string, goarch: string) -> string {
    return "v0.0.1-go" + v + ".linux-amd64"
}

// dl_to_go converts a DL module version like "v0.0.1-go1.2.linux-amd64" to a Go version like "1.2".
function dl_to_go(mutable v: string) -> (string, boolean) {
    let mutable ok: boolean = false
    (_, v, ok) = strings::cut(v, "-")
    if not ok {
        return ("", false)
    }
    let i = strings::last_index(v, ".")
    if i < 0 or not strings::contains(v[i + 1..], "-") {
        return ("", false)
    }
    return (strings::trim_prefix(v[..<i], "go"), true)
}
