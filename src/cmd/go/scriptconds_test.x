// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/scriptconds_test.x
module main_test

import cmd.go.internal.cfg
import cmd.internal.script
import cmd.internal.script.scripttest
import errors
import fmt
import internal.buildcfg
import os
import os.exec
import path.filepath
import regexp
import runtime
import runtime.debug
import testing
import "golang.org/x/mod/semver"

function script_conditions(t: &testing::T) -> {string: script::Cond} {
    let mutable conds = scripttest::default_conds()
    scripttest::add_tool_chain_script_conditions(t, conds, go_host_os, go_host_arch)
    let add = function(name: string, cond: script::Cond) {
        {
            let (_, ok) = conds[name]
            if ok {
                panic(fmt::sprintf("condition %q is already registered", name))
            }
        }
        conds[name] = cond
    }
    let lazy_bool = function(summary: string, f: () -> boolean) -> script::Cond {
        return script::once_condition(summary, function() -> (boolean, Error) {
            return (f(), nil)
        })
    }
    add("abscc", script::condition("default $CC path is absolute and exists", default_cc_is_absolute))
    add("case-sensitive", script::once_condition("$WORK filesystem is case-sensitive", is_case_sensitive))
    add("cc", script::prefix_condition("go env CC = <suffix> (ignoring the go/env file)", cc_is))
    add("git", lazy_bool("the 'git' executable exists and provides the standard CLI", has_working_git))
    add("git-sha256", script::once_condition("the local 'git' version is recent enough to support sha256 object/commit hashes", git_supports_sha256))
    add("trimpath", script::once_condition("test binary was built with -trimpath", is_trimpath))
    add("default-cgo", lazy_bool("when CGO_ENABLED=1|0 was set in make.bash", default_cgo))
    return conds
}

function default_cc_is_absolute(mutable s: &script::State) -> (boolean, Error) {
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    let default_cc = cfg::default_cc(goos, goarch)
    if filepath::is_abs(default_cc) {
        {
            let (_, err) = exec::look_path(default_cc)
            if err == nil {
                return (true, nil)
            }
        }
    }
    return (false, nil)
}

function cc_is(mutable s: &script::State, want: string) -> (boolean, Error) {
    let (cc, _) = s.lookup_env("CC")
    if cc != "" {
        return (cc == want, nil)
    }
    let (goos, _) = s.lookup_env("GOOS")
    let (goarch, _) = s.lookup_env("GOARCH")
    return (cfg::default_cc(goos, goarch) == want, nil)
}

function is_case_sensitive() -> (boolean, Error) {
    let (tmpdir, mutable err) = os::mkdir_temp(test_tmp_dir, "case-sensitive")
    if err != nil {
        return (false, fmt::errorf("failed to create directory to determine case-sensitivity: %w", err))
    }
    defer os::remove_all(tmpdir)
    let fcap = filepath::join(tmpdir, "FILE")
    {
        let err = os::write_file(fcap, ([byte])::with_length(0), 0o644)
        if err != nil {
            return (false, fmt::errorf("error writing file to determine case-sensitivity: %w", err))
        }
    }
    let flow = filepath::join(tmpdir, "file")
    (_, err) = os::read_file(flow)
    when {
        err == nil => {
            return (false, nil)
        }
        os::is_not_exist(err) => {
            return (true, nil)
        }
        _ => {
            return (false, fmt::errorf("unexpected error reading file when determining case-sensitivity: %w", err))
        }
    }
}

function is_trimpath() -> (boolean, Error) {
    let (info, _) = debug::read_build_info()
    if info == nil {
        return (false, errors::new("missing build info"))
    }
    for s in info.settings {
        if s.key == "-trimpath" and s.value == "true" {
            return (true, nil)
        }
    }
    return (false, nil)
}

function has_working_git() -> boolean {
    if runtime::GOOS == "plan9" {
        return false
    }
    let (_, err) = exec::look_path("git")
    return err == nil
}

// Capture the major, minor and (optionally) patch version, but ignore anything later
let mutable git_vers_line_extract = regexp::must_compile("git version\\s+(\\d+\\.\\d+(?:\\.\\d+)?)")

function git_version() -> (string, Error) {
    let (git_out, run_err) = exec::command("git", "version").combined_output()
    if run_err != nil {
        return ("v0", fmt::errorf("failed to execute git version: %w", run_err))
    }
    let matches = git_vers_line_extract.find_submatch(git_out)
    if matches.length() < 2 {
        return ("v0", fmt::errorf("git version extraction regexp did not match version line: %q", git_out))
    }
    return ("v" + (matches[1] as string), nil)
}

function has_at_least_git_version(min_vers: string) -> (boolean, Error) {
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        return (false, git_vers_err)
    }
    return (semver::compare(min_vers, git_vers) <= 0, nil)
}

function git_supports_sha256() -> (boolean, Error) {
    return has_at_least_git_version("v2.29")
}

function default_cgo() -> boolean {
    return buildcfg::DEFAULT_CGO_ENABLED == "1" or buildcfg::DEFAULT_CGO_ENABLED == "0"
}
