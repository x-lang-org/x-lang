// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.3 — src/runtime/security_test.x
module runtime_test

import bytes
import context
import fmt
import internal.testenv
import io
import os
import os.exec
import path.filepath
import runtime
import strings
import testing
import time

function privesc(command: string, args: [string]...) -> Error {
    let (ctx, cancel) = context::with_timeout(context::background(), time::SECOND * 5)
    defer cancel()
    let mutable cmd: &exec::Cmd = nil
    if runtime::GOOS == "darwin" {
        cmd = exec::command_context(ctx, "sudo", ([string]) { "-n", command }.extend(args)...)
    } else if runtime::GOOS == "openbsd" {
        cmd = exec::command_context(ctx, "doas", ([string]) { "-n", command }.extend(args)...)
    } else {
        cmd = exec::command_context(ctx, "su", HIGH_PRIV_USER, "-c", fmt::sprintf("%s %s", command, strings::join(args, " ")))
    }
    let (_, err) = cmd.combined_output()
    return err
}

const HIGH_PRIV_USER = "root"

function set_setuid(mutable t: &testing::T, user: string, bin: string) {
    t.helper()
    {
        let err = privesc("chmod", "0777", filepath::dir(bin))
        if err != nil {
            t.skipf("unable to set permissions on %q, likely no passwordless sudo/su: %s", filepath::dir(bin), err)
        }
    }
    {
        let err = privesc("chown", user, bin)
        if err != nil {
            t.skipf("unable to set permissions on test binary, likely no passwordless sudo/su: %s", err)
        }
    }
    {
        let err = privesc("chmod", "u+s", bin)
        if err != nil {
            t.skipf("unable to set permissions on test binary, likely no passwordless sudo/su: %s", err)
        }
    }
}

export function test_suid(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    testenv::must_have_go_build(t)
    let (hello_bin, mutable err) = build_test_prog(t, "testsuid")
    if err != nil {
        t.fatal(err)
    }
    let (mutable f, _re_0_1) = os::create_temp(t.temp_dir(), "suid-output")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    let tempfile_path = f.name()
    f.close()
    let low_priv_user = "nobody"
    set_setuid(t, low_priv_user, hello_bin)
    let mutable b = bytes::new_buffer(nil)
    let (mutable pr, mutable pw, _re_1_2) = os::pipe()
    err = _re_1_2
    if err != nil {
        t.fatal(err)
    }
    let (mutable proc, _re_2_1) = os::start_process(hello_bin, [hello_bin], &os::ProcAttr { env: ["GOTRACEBACK=system", "TEST_OUTPUT=" + tempfile_path], files: [os::stdin, pw] })
    err = _re_2_1
    if err != nil {
        if os::is_permission(err) {
            t.skip("don't have execute permission on setuid binary, possibly directory permission issue?")
        }
        t.fatal(err)
    }
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        io::copy(b, pr)
        pr.close()
        done.send(true)
    }() }
    let (mutable ps, _re_3_1) = proc.wait()
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    pw.close()
    done.receive()
    let output = b.string()
    if ps.exit_code() == 99 {
        t.skip("binary wasn't setuid (uid == euid), unable to effectively test")
    }
    let expected = "GOTRACEBACK=none\n"
    if output != expected {
        t.errorf("unexpected output, got: %q, want %q", output, expected)
    }
    let (fc, _re_4_1) = os::read_file(tempfile_path)
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    if fc as string != "" {
        t.errorf("unexpected file content, got: %q", fc as string)
    }
}
