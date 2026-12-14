// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/runtime-gdb_unix_test.go
module runtime_test

import bytes
import fmt
import internal.testenv
import io
import os
import os.exec
import path.filepath
import regexp
import runtime
import syscall
import testing

function can_generate_core(mutable t: &testing::T) -> boolean {
    let mutable lim = syscall::Rlimit {}
    let mutable err = syscall::getrlimit(syscall::RLIMIT_CORE, &lim)
    if err != nil {
        t.common.fatalf("error getting rlimit: %v", err)
    }
    // Minimum RLIMIT_CORE max to allow. This is a conservative estimate.
    // Most systems allow infinity.
    const MIN_RLIMIT_CORE = 100 << 20
    if lim.max < MIN_RLIMIT_CORE {
        t.common.skipf("RLIMIT_CORE max too low: %#+v", lim)
    }
    let mutable b: [byte] = nil
    (b, err) = os::read_file("/proc/sys/kernel/core_pattern")
    if err != nil {
        t.common.fatalf("error reading core_pattern: %v", err)
    }
    if b as string != "core\n" {
        t.common.skipf("Unexpected core pattern %q", b as string)
    }
    let mutable core_uses_pid = false
    (b, err) = os::read_file("/proc/sys/kernel/core_uses_pid")
    if err == nil {
        when bytes::trim_space(b) as string is {
            "0" => {
            }
            "1" => {
                core_uses_pid = true
            }
            _ => {
                t.common.skipf("unexpected core_uses_pid value %q", b as string)
            }
        }
    }
    return core_uses_pid
}

const CORE_SIGNAL_SOURCE = "\npackage main\n\nimport (\n\t\"flag\"\n\t\"fmt\"\n\t\"os\"\n\t\"runtime/debug\"\n\t\"syscall\"\n)\n\nvar pipeFD = flag.Int(\"pipe-fd\", -1, \"FD of write end of control pipe\")\n\nfunc enableCore() {\n\tdebug.SetTraceback(\"crash\")\n\n\tvar lim syscall.Rlimit\n\terr := syscall.Getrlimit(syscall.RLIMIT_CORE, &lim)\n\tif err != nil {\n\t\tpanic(fmt.Sprintf(\"error getting rlimit: %v\", err))\n\t}\n\tlim.Cur = lim.Max\n\tfmt.Fprintf(os.Stderr, \"Setting RLIMIT_CORE = %+#v\\n\", lim)\n\terr = syscall.Setrlimit(syscall.RLIMIT_CORE, &lim)\n\tif err != nil {\n\t\tpanic(fmt.Sprintf(\"error setting rlimit: %v\", err))\n\t}\n}\n\nfunc main() {\n\tflag.Parse()\n\n\tenableCore()\n\n\t// Ready to go. Notify parent.\n\tif err := syscall.Close(*pipeFD); err != nil {\n\t\tpanic(fmt.Sprintf(\"error closing control pipe fd %d: %v\", *pipeFD, err))\n\t}\n\n\tfor {}\n}\n"

// test_gdb_core_signal_backtrace tests that gdb can unwind the stack correctly
// through a signal handler in a core file
export function test_gdb_core_signal_backtrace(mutable t: &testing::T) {
    if runtime::GOOS != "linux" {
        t.common.skip("Test only supported on Linux")
    }
    if runtime::GOARCH != "386" and runtime::GOARCH != "amd64" {
        t.common.skip("Backtrace through signal handler only works on 386 and amd64")
    }
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    let core_uses_pid = can_generate_core(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, CORE_SIGNAL_SOURCE as [byte], 0o644)
    if err != nil {
        t.common.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.common.fatalf("building source %v\n%s", err, out)
    }
    let mutable r: &os::File = nil
    let mutable w: &os::File = nil
    (r, w, err) = os::pipe()
    if err != nil {
        t.common.fatalf("error creating control pipe: %v", err)
    }
    defer r.close()
    cmd = testenv::command(t, "./a.exe", "-pipe-fd=3")
    cmd.dir = dir
    cmd.extra_files = [w]
    let mutable output = bytes::Buffer {}
    cmd.stdout = &output
    cmd.stderr = &output
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatalf("error starting test binary: %v", err)
        }
    }
    w.close()
    let pid = cmd.process.pid
    let buf: [byte; 1] = ([byte; 1])::zero()
    {
        let (_, err) = r.read(buf[..])
        if err != io::eof {
            t.common.fatalf("control pipe read get err %v want io.EOF", err)
        }
    }
    {
        let err = cmd.process.signal(syscall::SIGABRT as os::Signal)
        if err != nil {
            t.common.fatalf("erroring signaling child: %v", err)
        }
    }
    err = cmd.wait()
    t.common.logf("child output:\n%s", output.string())
    if err == nil {
        t.common.fatalf("Wait succeeded, want SIGABRT")
    }
    let (mutable ee, mutable ok) = try_as<&exec::ExitError>(err)
    if not ok {
        t.common.fatalf("Wait err got %T %v, want exec.ExitError", ee, ee)
    }
    let mutable ws: syscall::WaitStatus = 0
    (ws, ok) = try_as<syscall::WaitStatus>(ee.process_state.sys())
    if not ok {
        t.common.fatalf("Sys got %T %v, want syscall.WaitStatus", ee.process_state.sys(), ee.process_state.sys())
    }
    if ws.signal() != syscall::SIGABRT {
        t.common.fatalf("Signal got %d want SIGABRT", ws.signal())
    }
    if not ws.core_dump() {
        t.common.fatalf("CoreDump got %v want true", ws.core_dump())
    }
    let mutable core_file = "core"
    if core_uses_pid {
        core_file += fmt::sprintf(".%d", pid)
    }
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "backtrace", filepath::join(dir, "a.exe"), filepath::join(dir, core_file)
    ]
    cmd = testenv::command(t, "gdb", args...)
    let mutable got: [byte] = nil
    (got, err) = cmd.combined_output()
    t.common.logf("gdb output:\n%s", got)
    if err != nil {
        t.common.fatalf("gdb exited with error: %v", err)
    }
    let mutable re = regexp::must_compile("#.* runtime\\.sigtramp ")
    {
        let found = re.find(got) != nil
        if not found {
            t.common.fatalf("could not find sigtramp in backtrace")
        }
    }
    re = regexp::must_compile("#.* <signal handler called>")
    let loc = re.find_index(got)
    if loc == nil {
        t.common.fatalf("could not find signal handler marker in backtrace")
    }
    let rest = got[loc[1]..]
    re = regexp::must_compile("#.* runtime\\.")
    {
        let found = re.find(rest) != nil
        if not found {
            t.common.fatalf("could not find runtime symbol in backtrace after signal handler:\n%s", rest)
        }
    }
}

const CORE_CRASH_THREAD_SOURCE = "\npackage main\n\n/*\n#cgo CFLAGS: -g -O0\n#include <stdio.h>\n#include <stddef.h>\nvoid trigger_crash()\n{\n\tint* ptr = NULL;\n\t*ptr = 1024;\n}\n*/\nimport \"C\"\nimport (\n\t\"flag\"\n\t\"fmt\"\n\t\"os\"\n\t\"runtime/debug\"\n\t\"syscall\"\n)\n\nfunc enableCore() {\n\tdebug.SetTraceback(\"crash\")\n\n\tvar lim syscall.Rlimit\n\terr := syscall.Getrlimit(syscall.RLIMIT_CORE, &lim)\n\tif err != nil {\n\t\tpanic(fmt.Sprintf(\"error getting rlimit: %v\", err))\n\t}\n\tlim.Cur = lim.Max\n\tfmt.Fprintf(os.Stderr, \"Setting RLIMIT_CORE = %+#v\\n\", lim)\n\terr = syscall.Setrlimit(syscall.RLIMIT_CORE, &lim)\n\tif err != nil {\n\t\tpanic(fmt.Sprintf(\"error setting rlimit: %v\", err))\n\t}\n}\n\nfunc main() {\n\tflag.Parse()\n\n\tenableCore()\n\n\tC.trigger_crash()\n}\n"

// test_gdb_core_crash_thread_backtrace tests that runtime could let the fault thread to crash process
// and make fault thread as number one thread while gdb in a core file
export function test_gdb_core_crash_thread_backtrace(mutable t: &testing::T) {
    if runtime::GOOS != "linux" {
        t.common.skip("Test only supported on Linux")
    }
    if runtime::GOARCH != "386" and runtime::GOARCH != "amd64" {
        t.common.skip("Backtrace through signal handler only works on 386 and amd64")
    }
    testenv::skip_flaky(t, 65138)
    testenv::must_have_cgo(t)
    check_gdb_environment(t)
    t.parallel()
    check_gdb_version(t)
    let core_uses_pid = can_generate_core(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, CORE_CRASH_THREAD_SOURCE as [byte], 0o644)
    if err != nil {
        t.common.fatalf("failed to create file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "a.exe", "main.go")
    cmd.dir = dir
    let mutable out: [byte] = nil
    (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.common.fatalf("building source %v\n%s", err, out)
    }
    cmd = testenv::command(t, "./a.exe")
    cmd.dir = dir
    let mutable output = bytes::Buffer {}
    cmd.stdout = &output
    cmd.stderr = &output
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatalf("error starting test binary: %v", err)
        }
    }
    let pid = cmd.process.pid
    err = cmd.wait()
    t.common.logf("child output:\n%s", output.string())
    if err == nil {
        t.common.fatalf("Wait succeeded, want SIGABRT")
    }
    let (mutable ee, mutable ok) = try_as<&exec::ExitError>(err)
    if not ok {
        t.common.fatalf("Wait err got %T %v, want exec.ExitError", ee, ee)
    }
    let mutable ws: syscall::WaitStatus = 0
    (ws, ok) = try_as<syscall::WaitStatus>(ee.process_state.sys())
    if not ok {
        t.common.fatalf("Sys got %T %v, want syscall.WaitStatus", ee.process_state.sys(), ee.process_state.sys())
    }
    if ws.signal() != syscall::SIGABRT {
        t.common.fatalf("Signal got %d want SIGABRT", ws.signal())
    }
    if not ws.core_dump() {
        t.common.fatalf("CoreDump got %v want true", ws.core_dump())
    }
    let mutable core_file = "core"
    if core_uses_pid {
        core_file += fmt::sprintf(".%d", pid)
    }
    let args = [
        "-nx", "-batch", "-iex",
        "add-auto-load-safe-path " + filepath::join(testenv::goroot(t), "src", "runtime"), "-ex",
        "backtrace", filepath::join(dir, "a.exe"), filepath::join(dir, core_file)
    ]
    cmd = testenv::command(t, "gdb", args...)
    let mutable got: [byte] = nil
    (got, err) = cmd.combined_output()
    t.common.logf("gdb output:\n%s", got)
    if err != nil {
        t.common.fatalf("gdb exited with error: %v", err)
    }
    let mutable re = regexp::must_compile("#.* trigger_crash")
    {
        let found = re.find(got) != nil
        if not found {
            t.common.fatalf("could not find trigger_crash in backtrace")
        }
    }
}
