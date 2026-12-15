// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/runtime/fds_test.x
module runtime_test

import internal.testenv
import os
import strings
import testing

export function test_check_f_ds(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    testenv::must_have_go_build(t)
    let (fds_bin, mutable err) = build_test_prog(t, "testfds")
    if err != nil {
        t.fatal(err)
    }
    let (mutable i, _re_0_1) = os::create_temp(t.temp_dir(), "fds-input")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    {
        let (_, err) = i.write("stdin" as [byte])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = i.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let (mutable o, _re_1_1) = os::create_temp(t.temp_dir(), "fds-output")
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    let output_path = o.name()
    {
        let err = o.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable env = ["TEST_OUTPUT=" + output_path]
    for e in os::environ() {
        if strings::has_prefix(e, "GODEBUG=") or strings::has_prefix(e, "GOTRACEBACK=") {
            continue
        }
        env = env.appending(e)
    }
    let (mutable proc, _re_2_1) = os::start_process(fds_bin, [fds_bin], &os::ProcAttr { env: env, files: ([&os::File])::with_length(0) })
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    let (mutable ps, _re_3_1) = proc.wait()
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    if ps.exit_code() != 0 {
        t.fatalf("testfds failed: %d", ps.exit_code())
    }
    let (fc, _re_4_1) = os::read_file(output_path)
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    if fc as string != "" {
        t.errorf("unexpected file content, got: %q", fc as string)
    }
}
