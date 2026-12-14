// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/os/exec/exec_windows_test.go
module exec_test

import fmt
import internal.testenv
import io
import os
import os.exec
import strconv
import strings
import syscall
import testing

let quit_signal: os::Signal = nil

let pipe_signal: os::Signal = syscall::SIGPIPE

function init() {
    register_helper_command("pipehandle", cmd_pipe_handle)
}

function cmd_pipe_handle(args: [string]...) {
    let (handle, _) = strconv::parse_uint(args[0], 16, 64)
    let mutable pipe = os::new_file(handle as uintptr, "")
    let (_, err) = fmt::fprint(pipe, args[1])
    if err != nil {
        fmt::fprintf(os::stderr, "writing to pipe failed: %v\n", err)
        os::exit(1)
    }
    pipe.close()
}

export function test_pipe_passing(mutable t: &testing::T) {
    t.parallel()
    let (mutable r, mutable w, mutable err) = os::pipe()
    if err != nil {
        t.common.error(err)
    }
    const MARKER = "arrakis, dune, desert planet"
    let mutable child_proc = helper_command(t, "pipehandle", strconv::format_uint(w.fd() as uint64, 16), MARKER)
    child_proc.sys_proc_attr = &syscall::SysProcAttr { additional_inherited_handles: [w.fd() as syscall::Handle] }
    err = child_proc.start()
    if err != nil {
        t.common.error(err)
    }
    w.close()
    let mutable response: [byte] = nil
    (response, err) = io::read_all(r)
    if err != nil {
        t.common.error(err)
    }
    r.close()
    if response as string != MARKER {
        t.common.errorf("got %q; want %q", response as string, MARKER)
    }
    err = child_proc.wait()
    if err != nil {
        t.common.error(err)
    }
}

export function test_no_inherit_handles(mutable t: &testing::T) {
    t.parallel()
    let mutable cmd = testenv::command(t, "cmd", "/c exit 88")
    cmd.sys_proc_attr = &syscall::SysProcAttr { no_inherit_handles: true }
    let err = cmd.run()
    let (mutable exit_error, ok) = try_as<&exec::ExitError>(err)
    if not ok {
        t.common.fatalf("got error %v; want ExitError", err)
    }
    if exit_error.process_state.exit_code() != 88 {
        t.common.fatalf("got exit code %d; want 88", exit_error.process_state.exit_code())
    }
}

// start a child process without the user code explicitly starting
// with a copy of the parent's SYSTEMROOT.
// (See issue 25210.)
export function test_child_critical_env(mutable t: &testing::T) {
    t.parallel()
    let mutable cmd = helper_command(t, "echoenv", "SYSTEMROOT")
    let mutable env: [string] = nil
    for kv in cmd.environ() {
        let (k, _, ok) = strings::cut(kv, "=")
        if not ok or not strings::equal_fold(k, "SYSTEMROOT") {
            env = env.appending(kv)
        }
    }
    cmd.env = env
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatal(err)
    }
    if strings::trim_space(out as string) == "" {
        t.common.error("no SYSTEMROOT found")
    }
}
