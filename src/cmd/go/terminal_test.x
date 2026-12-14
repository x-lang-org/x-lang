// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/terminal_test.go
module main_test

import errors
import internal.testenv
import internal.testpty
import io
import os
import testing
import "golang.org/x/term"

export function test_terminal_passthrough(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    t.run("pipe", function(mutable t: &testing::T) {
        t.parallel()
        let (mutable r, mutable w, err) = os::pipe()
        if err != nil {
            t.common.fatalf("pipe failed: %s", err)
        }
        defer r.close()
        defer w.close()
        let (stdout, stderr) = run_terminal_passthrough(t, r, w)
        if stdout {
            t.common.errorf("stdout is unexpectedly a terminal")
        }
        if stderr {
            t.common.errorf("stderr is unexpectedly a terminal")
        }
    })
    t.run("pty", function(mutable t: &testing::T) {
        t.parallel()
        let (mutable r, process_tty, mutable err) = testpty::open()
        if errors::is(err, testpty::err_not_supported) {
            t.common.skipf("%s", err)
        } else if err != nil {
            t.common.fatalf("failed to open test PTY: %s", err)
        }
        defer r.close()
        let mutable w: &os::File = nil
        (w, err) = os::open_file(process_tty, os::O_RDWR, 0)
        if err != nil {
            t.common.fatal(err)
        }
        defer w.close()
        let (stdout, stderr) = run_terminal_passthrough(t, r, w)
        if not stdout {
            t.common.errorf("stdout is not a terminal")
        }
        if not stderr {
            t.common.errorf("stderr is not a terminal")
        }
    })
}

function run_terminal_passthrough(mutable t: &testing::T, r: &os::File, mutable w: &os::File) -> (boolean, boolean) {
    let mutable cmd = testenv::command(t, test_go, "test", "-run=^$")
    cmd.env = cmd.environ().appending("GO_TEST_TERMINAL_PASSTHROUGH=1")
    cmd.stdout = w
    cmd.stderr = w
    let (stdin, mutable err) = cmd.stdin_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("running %s", cmd)
    err = cmd.start()
    if err != nil {
        t.common.fatalf("starting subprocess: %s", err)
    }
    w.close()
    t.common.cleanup(function() {
        stdin.close()
        {
            let err = cmd.wait()
            if err != nil {
                t.common.errorf("suprocess failed with: %s", err)
            }
        }
    })
    let buf = ([byte])::with_length(2)
    let mutable n: integer = 0
    (n, err) = io::read_full(r, buf)
    if err != nil or not (buf[0] == '1' or buf[0] == 'X') or not (buf[1] == '2' or buf[1] == 'X') {
        t.common.logf("read error: %v", err)
        t.common.fatalf("expected 2 bytes matching `[1X][2X]`; got %q", buf[..<n])
    }
    return (buf[0] == '1', buf[1] == '2')
}

function init() {
    if os::getenv("GO_TEST_TERMINAL_PASSTHROUGH") == "" {
        return
    }
    if term::is_terminal(1) {
        os::stdout.write_string("1")
    } else {
        os::stdout.write_string("X")
    }
    if term::is_terminal(2) {
        os::stdout.write_string("2")
    } else {
        os::stdout.write_string("X")
    }
    io::copy(io::discard, os::stdin)
    os::exit(0)
}
