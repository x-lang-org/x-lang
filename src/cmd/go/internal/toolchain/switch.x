// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/toolchain/switch.go
module toolchain

import context
import fmt
import os
import path.filepath
import sort
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.modfetch
import cmd.go.internal.modload
import cmd.internal.telemetry.counter

// A Switcher collects errors to be reported and then decides
// between reporting the errors or switching to a new toolchain
// to resolve them.
// The client calls `Switcher.error` repeatedly with errors encountered
// and then calls `Switcher.switch`. If the errors included any
// *gover.TooNewErrors (potentially wrapped) and switching is
// permitted by GOTOOLCHAIN, Switch switches to a new toolchain.
// Otherwise Switch prints all the errors using base.Error.
// See https://go.dev/doc/toolchain#switch.
export struct Switcher {
    export too_new: &gover::TooNewError,
    export errors: [Error],
    ld: &modload::Loader,
}

export function new_switcher(s: &modload::Loader) -> &Switcher {
    let mutable sw = &Switcher {}
    sw.ld = s
    return sw
}

// Switcher.error reports the error to the Switcher,
// which saves it for processing during Switch.
export function (mutable s: &Switcher).error(err: Error) {
    s.errors = s.errors.appending(err)
    s.add_too_new(err)
}

// Switcher.add_too_new adds any TooNew errors that can be found in err.
function (mutable s: &Switcher).add_too_new(err: Error) {
    when err is {
        interface { function unwrap() -> [Error] } as err => {
            for e in err.unwrap() {
                s.add_too_new(e)
            }
        }
        interface { function unwrap() -> Error } as err => {
            s.add_too_new(err.unwrap())
        }
        &gover::TooNewError as err => {
            if s.too_new == nil or gover::compare(err.go_version, s.too_new.go_version) > 0 or (gover::compare(err.go_version, s.too_new.go_version) == 0 and err.what < s.too_new.what) {
                s.too_new = err
            }
        }
    }
}

// Switcher.need_switch reports whether Switch would attempt to switch toolchains.
export function (s: &Switcher).need_switch() -> boolean {
    return s.too_new != nil and (has_auto() or has_path())
}

// Switcher.switch decides whether to switch to a newer toolchain
// to resolve any of the saved errors.
// It switches if toolchain switches are permitted and there is at least one TooNewError.
// If Switch decides not to switch toolchains, it prints the errors using base.Error and returns.
// If Switch decides to switch toolchains but cannot identify a toolchain to use.
// it prints the errors along with one more about not being able to find the toolchain
// and returns.
// Otherwise, Switch prints an informational message giving a reason for the
// switch and the toolchain being invoked and then switches toolchains.
// This operation never returns.
export function (mutable s: &Switcher).switch(ctx: context::Context) {
    if not s.need_switch() {
        for err in s.errors {
            base::error_val(err)
        }
        return
    }
    let (tv, err) = newer_toolchain(ctx, s.ld.fetcher(), s.too_new.go_version)
    if err != nil {
        for err in s.errors {
            base::error_val(err)
        }
        base::error_val(fmt::errorf("switching to go >= %v: %w", s.too_new.go_version, err))
        return
    }
    fmt::fprintf(os::stderr, "go: %v requires go >= %v; switching to %v\n", s.too_new.what, s.too_new.go_version, tv)
    counter_switch_exec.inc()
    exec(s.ld, tv)
    panic("unreachable")
}

let mutable counter_switch_exec = counter::new("go/toolchain/switch-exec")

// switch_or_fatal attempts a toolchain switch based on the information in err
// and otherwise falls back to base.Fatal(err).
export function switch_or_fatal(ld: &modload::Loader, ctx: context::Context, err: Error) {
    let mutable s = new_switcher(ld)
    s.error(err)
    s.switch(ctx)
    base::exit()
}

// newer_toolchain returns the name of the toolchain to use when we need
// to switch to a newer toolchain that must support at least the given Go version.
// See https://go.dev/doc/toolchain#switch.
// If the latest major release is 1.N.0, we use the latest patch release of 1.(N-1) if that's >= version.
// Otherwise we use the latest 1.N if that's allowed.
// Otherwise we use the latest release.
export function newer_toolchain(ctx: context::Context, f: &modfetch::Fetcher, version: string) -> (string, Error) {
    let mutable fetch = function(ctx: context::Context) -> ([string], Error) {
        return auto_toolchains(ctx, f)
    }
    if not has_auto() {
        fetch = path_toolchains
    }
    let (list, err) = fetch(ctx)
    if err != nil {
        return ("", err)
    }
    return newer_toolchain_inner(version, list)
}

// auto_toolchains returns the list of toolchain versions available to GOTOOLCHAIN=auto or =min+auto mode.
function auto_toolchains(ctx: context::Context, mutable f: &modfetch::Fetcher) -> ([string], Error) {
    let mutable versions: &modfetch::Versions = nil
    let err = modfetch::try_proxies(function(proxy: string) -> Error {
        let (v, err) = f.lookup(ctx, proxy, "go").versions(ctx, "")
        if err != nil {
            return err
        }
        versions = v
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    return (versions.list, nil)
}

// path_toolchains returns the list of toolchain versions available to GOTOOLCHAIN=path or =min+path mode.
function path_toolchains(ctx: context::Context) -> ([string], Error) {
    let mutable have = ({string: boolean})::new()
    let mutable list: [string] = nil
    for dir in path_dirs() {
        if dir == "" or not filepath::is_abs(dir) {
            continue
        }
        let (entries, err) = os::read_dir(dir)
        if err != nil {
            continue
        }
        for de in entries {
            if de.is_dir() or not strings::has_prefix(de.name(), "go1.") {
                continue
            }
            let (info, err) = de.info()
            if err != nil {
                continue
            }
            let (v, ok) = path_version(dir, de, info)
            if not ok or not strings::has_prefix(v, "1.") or have[v] {
                continue
            }
            have[v] = true
            list = list.appending(v)
        }
    }
    sort::slice(list, function(i: integer, j: integer) -> boolean {
        return gover::compare(list[i], list[j]) < 0
    })
    return (list, nil)
}

// newer_toolchain_inner implements NewerToolchain where the list of choices is known.
// It is separated out for easier testing of this logic.
function newer_toolchain_inner(need: string, list: [string]) -> (string, Error) {
    let mutable latest = ""
    {
        let mutable i = list.length() - 1
        while i >= 0 {
            let v = list[i]
            if gover::compare(v, need) < 0 {
                break
            }
            if gover::lang(latest) == gover::lang(v) {
                i -= 1
                continue
            }
            let newer = latest
            latest = v
            if newer != "" and not gover::is_prerelease(newer) {
                break
            }
            i -= 1
        }
    }
    if latest == "" {
        return ("", fmt::errorf("no releases found for go >= %v", need))
    }
    return ("go" + latest, nil)
}

// has_auto reports whether the GOTOOLCHAIN setting allows "auto" upgrades.
export function has_auto() -> boolean {
    let env = cfg::getenv("GOTOOLCHAIN")
    return env == "auto" or strings::has_suffix(env, "+auto")
}

// has_path reports whether the GOTOOLCHAIN setting allows "path" upgrades.
export function has_path() -> boolean {
    let env = cfg::getenv("GOTOOLCHAIN")
    return env == "path" or strings::has_suffix(env, "+path")
}
