// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/script/scripttest/conditions.go
module scripttest

import cmd.internal.script
import fmt
import internal.buildcfg
import internal.platform
import internal.testenv
import runtime
import strings
import testing

// add_tool_chain_script_conditions accepts a `script::Cond` map and adds into it a
// set of commonly used conditions for doing toolchains testing,
// including whether the platform supports cgo, a buildmode condition,
// support for GOEXPERIMENT testing, etc. Callers must also pass in
// current GOHOSTOOS/GOHOSTARCH settings, since some of the conditions
// introduced can be influenced by them.
export function add_tool_chain_script_conditions(mutable t: &testing::T, mutable conds: {string: script::Cond}, go_host_os: string, go_host_arch: string) {
    let add = function(name: string, cond: script::Cond) {
        {
            let (_, ok) = conds[name]
            if ok {
                t.common.fatalf("condition %q is already registered", name)
            }
        }
        conds[name] = cond
    }
    let lazy_bool = function(summary: string, f: () -> boolean) -> script::Cond {
        return script::once_condition(summary, function() -> (boolean, Error) {
            return (f(), nil)
        })
    }
    add("asan", sys_condition("-asan", platform::a_san_supported, true, go_host_os, go_host_arch))
    add("buildmode", script::prefix_condition("go supports -buildmode=<suffix>", has_buildmode))
    add("cgo", script::bool_condition("host CGO_ENABLED", testenv::has_cgo()))
    add("cgolinkext", script::condition("platform requires external linking for cgo", cgo_link_ext))
    add("cross", script::bool_condition("cmd/go GOOS/GOARCH != GOHOSTOS/GOHOSTARCH", go_host_os != runtime::GOOS or go_host_arch != runtime::GOARCH))
    add("fuzz", sys_condition("-fuzz", platform::fuzz_supported, false, go_host_os, go_host_arch))
    add("fuzz-instrumented", sys_condition("-fuzz with instrumentation", platform::fuzz_instrumented, false, go_host_os, go_host_arch))
    add("GODEBUG", script::prefix_condition("GODEBUG contains <suffix>", has_godebug))
    add("GOEXPERIMENT", script::prefix_condition("GOEXPERIMENT <suffix> is enabled", has_goexperiment))
    add("go-builder", script::bool_condition("GO_BUILDER_NAME is non-empty", testenv::builder() != ""))
    add("link", lazy_bool("testenv.HasLink()", testenv::has_link))
    add("msan", sys_condition("-msan", platform::m_san_supported, true, go_host_os, go_host_arch))
    add("mustlinkext", script::condition("platform always requires external linking", must_link_ext))
    add("pielinkext", script::condition("platform requires external linking for PIE", pie_link_ext))
    add("race", sys_condition("-race", platform::race_detector_supported, true, go_host_os, go_host_arch))
    add("symlink", lazy_bool("testenv.HasSymlink()", testenv::has_symlink))
}

function sys_condition(flag: string, f: (string, string) -> boolean, needs_cgo: boolean, go_host_os: string, go_host_arch: string) -> script::Cond {
    return script::condition("GOOS/GOARCH supports " + flag, function(mutable s: &script::State) -> (boolean, Error) {
        let (goos, _) = s.lookup_env("GOOS")
        let (goarch, _) = s.lookup_env("GOARCH")
        let cross = go_host_os != goos or go_host_arch != goarch
        return ((not needs_cgo or (testenv::has_cgo() and not cross)) and f(goos, goarch), nil)
    })
}

function has_buildmode(mutable s: &script::State, mode: string) -> (boolean, Error) {
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    return (platform::build_mode_supported(runtime::COMPILER, mode, goos, goarch), nil)
}

function cgo_link_ext(mutable s: &script::State) -> (boolean, Error) {
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    return (platform::must_link_external(goos, goarch, true), nil)
}

function must_link_ext(mutable s: &script::State) -> (boolean, Error) {
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    return (platform::must_link_external(goos, goarch, false), nil)
}

function pie_link_ext(mutable s: &script::State) -> (boolean, Error) {
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    return (not platform::internal_link_pie_supported(goos, goarch), nil)
}

function has_godebug(mutable s: &script::State, value: string) -> (boolean, Error) {
    let (godebug, _) = s.lookup_env("GODEBUG")
    for p in strings::split_seq(godebug, ",") {
        if strings::trim_space(p) == value {
            return (true, nil)
        }
    }
    return (false, nil)
}

function has_goexperiment(mutable s: &script::State, value: string) -> (boolean, Error) {
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    let (goexp, _) = s.lookup_env("GOEXPERIMENT")
    let (mutable flags, err) = buildcfg::parse_goexperiment(goos, goarch, goexp)
    if err != nil {
        return (false, err)
    }
    for exp in flags.all() {
        if value == exp {
            return (true, nil)
        }
        if strings::trim_prefix(value, "no") == strings::trim_prefix(exp, "no") {
            return (false, nil)
        }
    }
    return (false, fmt::errorf("unrecognized GOEXPERIMENT %q", value))
}
