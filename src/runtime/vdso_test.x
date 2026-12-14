// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (freebsd && (386 || amd64 || arm || arm64 || riscv64)) || (linux && (386 || amd64 || arm || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x))

// Translated from go1.27.5 src/runtime/vdso_test.go
module runtime_test

import bytes
import internal.asan
import internal.goarch
import internal.testenv
import os
import os.exec
import path.filepath
import syscall
import testing
import time

// test_using_vdso tests that we are actually using the VDSO to fetch
// the time.
export function test_using_vdso(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("test fails with ASAN beause the ASAN leak checker won't run under strace")
    }
    const CALLS = 100
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        let mutable total: int64 = 0
        {
            let mutable i = 0
            while i < CALLS {
                total += time::now().unix_nano()
                i += 1
            }
        }
        os::exit(0)
    }
    t.parallel()
    let mutable strace = "/bin/strace"
    {
        let (_, err) = os::stat(strace)
        if err != nil {
            strace = "/usr/bin/strace"
            {
                let (_, err) = os::stat(strace)
                if err != nil {
                    t.common.skipf("skipping test because strace not found: %v", err)
                }
            }
        }
    }
    let (exe, mutable err) = os::executable()
    if err != nil {
        t.common.skipf("skipping because Executable failed: %v", err)
    }
    let mutable trace_filter = "clock_gettime"
    if goarch::PTR_SIZE == 4 {
        trace_filter += ",clock_gettime64"
    }
    t.common.logf("GO_WANT_HELPER_PROCESS=1 %s -f -e %s %s -test.run=^TestUsingVDSO$", strace, trace_filter, exe)
    let mutable cmd = testenv::command(t, strace, "-f", "-e", trace_filter, exe, "-test.run=^TestUsingVDSO$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if out.length() > 0 {
        t.common.logf("%s", out)
    }
    if err != nil {
        {
            let (mutable err, ok) = try_as<&exec::ExitError>(err)
            if ok and (assert_as<syscall::WaitStatus>(err.process_state.sys())).signaled() {
                if not bytes::contains(out, "+++ killed by" as [byte]) {
                    t.common.log(err)
                    testenv::skip_flaky(t, 63734)
                }
            }
        }
        t.common.fatal(err)
    }
    {
        let got = bytes::count(out, "gettime" as [byte])
        if got >= CALLS {
            t.common.logf("found %d gettime calls, want < %d", got, CALLS)
            let tempdir = t.common.temp_dir()
            let cfn = filepath::join(tempdir, "time.c")
            let cexe = filepath::join(tempdir, "time")
            {
                let err = os::write_file(cfn, VDSO_C_PROGRAM as [byte], 0o644)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable cc = os::getenv("CC")
            if cc == "" {
                (cc, err) = exec::look_path("gcc")
                if err != nil {
                    (cc, err) = exec::look_path("clang")
                    if err != nil {
                        t.common.skip("can't verify VDSO status, no C compiler")
                    }
                }
            }
            t.common.logf("%s -o %s %s", cc, cexe, cfn)
            cmd = testenv::command(t, cc, "-o", cexe, cfn)
            cmd = testenv::clean_cmd_env(cmd)
            (out, err) = cmd.combined_output()
            if out.length() > 0 {
                t.common.logf("%s", out)
            }
            if err != nil {
                t.common.skipf("can't verify VDSO status, C compiled failed: %v", err)
            }
            t.common.logf("%s -f -e %s %s", strace, trace_filter, cexe)
            cmd = testenv::command(t, strace, "-f", "-e", trace_filter, cexe)
            cmd = testenv::clean_cmd_env(cmd)
            (out, err) = cmd.combined_output()
            if out.length() > 0 {
                t.common.logf("%s", out)
            }
            if err != nil {
                t.common.skipf("can't verify VDSO status, C program failed: %v", err)
            }
            {
                let cgot = bytes::count(out, "gettime" as [byte])
                if cgot >= 100 {
                    t.common.logf("found %d gettime calls, want < %d", cgot, 100)
                    t.common.log("C program does not use VDSO either")
                    return
                }
            }
            t.common.errorf("did not use VDSO system call")
        }
    }
}

const VDSO_C_PROGRAM = "\n#include <stdio.h>\n#include <time.h>\n\nint main() {\n\tint i;\n\ttime_t tot;\n\tfor (i = 0; i < 100; i++) {\n\t\tstruct timespec ts;\n\t\tclock_gettime(CLOCK_MONOTONIC, &ts);\n\t\ttot += ts.tv_nsec;\n\t}\n\tprintf(\"%d\\n\", (int)(tot));\n\treturn 0;\n}\n"
