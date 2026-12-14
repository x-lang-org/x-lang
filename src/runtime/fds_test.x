// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/fds_test.go
module runtime_test

import internal.testenv
import os
import strings
import testing

export function test_check_f_ds(mutable t: &testing::T) {
    if *flag_quick {
        t.common.skip("-quick")
    }
    testenv::must_have_go_build(t)
    let (fds_bin, mutable err) = build_test_prog(t, "testfds")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable i: &os::File = nil
    (i, err) = os::create_temp(t.common.temp_dir(), "fds-input")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = i.write("stdin" as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = i.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable o: &os::File = nil
    (o, err) = os::create_temp(t.common.temp_dir(), "fds-output")
    if err != nil {
        t.common.fatal(err)
    }
    let output_path = o.name()
    {
        let err = o.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable env = ["TEST_OUTPUT=" + output_path]
    for e in os::environ() {
        if strings::has_prefix(e, "GODEBUG=") or strings::has_prefix(e, "GOTRACEBACK=") {
            continue
        }
        env = env.appending(e)
    }
    let mutable proc: &os::Process = nil
    (proc, err) = os::start_process(fds_bin, [fds_bin], &os::ProcAttr { env: env, files: [] })
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ps: &os::ProcessState = nil
    (ps, err) = proc.wait()
    if err != nil {
        t.common.fatal(err)
    }
    if ps.exit_code() != 0 {
        t.common.fatalf("testfds failed: %d", ps.exit_code())
    }
    let mutable fc: [byte] = nil
    (fc, err) = os::read_file(output_path)
    if err != nil {
        t.common.fatal(err)
    }
    if fc as string != "" {
        t.common.errorf("unexpected file content, got: %q", fc as string)
    }
}
