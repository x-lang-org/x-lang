// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/exec_windows_test.go
module syscall_test

import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import slices
import syscall
import testing
import time
import unsafe as _

//go:linkname test_escape_arg syscall.TestEscapeArg
export function test_escape_arg(mutable t: &testing::T) {
    let tests: [struct { input: string, output: string }] = [
        struct { input: string, output: string } { input: "", output: "\"\"" },
        struct { input: string, output: string } { input: "a", output: "a" },
        struct { input: string, output: string } { input: " ", output: "\" \"" },
        struct { input: string, output: string } { input: "\\", output: "\\" },
        struct { input: string, output: string } { input: "\"", output: "\\\"" },
        struct { input: string, output: string } { input: "\\\"", output: "\\\\\\\"" },
        struct { input: string, output: string } { input: "\\\\\"", output: "\\\\\\\\\\\"" },
        struct { input: string, output: string } { input: "\\\\ ", output: "\"\\\\ \"" },
        struct { input: string, output: string } { input: " \\\\", output: "\" \\\\\\\\\"" },
        struct { input: string, output: string } { input: "a ", output: "\"a \"" },
        struct { input: string, output: string } { input: "C:\\", output: "C:\\" },
        struct { input: string, output: string } { input: "C:\\Program Files (x32)\\Common\\", output: "\"C:\\Program Files (x32)\\Common\\\\\"" },
        struct { input: string, output: string } { input: "C:\\Users\\Игорь\\", output: "C:\\Users\\Игорь\\" },
        struct { input: string, output: string } { input: "Андрей\\file", output: "Андрей\\file" },
        struct { input: string, output: string } { input: "C:\\Windows\\temp", output: "C:\\Windows\\temp" },
        struct { input: string, output: string } { input: "c:\\temp\\newfile", output: "c:\\temp\\newfile" },
        struct { input: string, output: string } { input: "\\\\?\\C:\\Windows", output: "\\\\?\\C:\\Windows" },
        struct { input: string, output: string } { input: "\\\\?\\", output: "\\\\?\\" },
        struct { input: string, output: string } { input: "\\\\.\\C:\\Windows\\", output: "\\\\.\\C:\\Windows\\" },
        struct { input: string, output: string } { input: "\\\\server\\share\\file", output: "\\\\server\\share\\file" },
        struct { input: string, output: string } { input: "\\\\newserver\\tempshare\\really.txt", output: "\\\\newserver\\tempshare\\really.txt" }
    ]
    for test in tests {
        {
            let got = syscall::escape_arg(test.input)
            if got != test.output {
                t.errorf("EscapeArg(%#q) = %#q, want %#q", test.input, got, test.output)
            }
        }
    }
}

//go:linkname test_env_block_sorted syscall.TestEnvBlockSorted
export function test_env_block_sorted(mutable t: &testing::T) {
    let tests: [struct { env: [string], want: [string] }] = [
        struct { env: [string], want: [string] } {},
        struct { env: [string], want: [string] } { env: ["A=1"], want: ["A=1"] },
        struct { env: [string], want: [string] } { env: ["A=1", "B=2", "C=3"], want: ["A=1", "B=2", "C=3"] },
        struct { env: [string], want: [string] } { env: ["C=3", "B=2", "A=1"], want: ["A=1", "B=2", "C=3"] },
        struct { env: [string], want: [string] } { env: ["c=3", "B=2", "a=1"], want: ["a=1", "B=2", "c=3"] }
    ]
    for tt in tests {
        let got = syscall::env_sorted(tt.env)
        if not slices::equal(got, tt.want) {
            t.errorf("EnvSorted(%q) = %q, want %q", tt.env, got, tt.want)
        }
    }
}

//go:linkname test_changing_process_parent syscall.TestChangingProcessParent
export function test_changing_process_parent(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "parent" {
        time::sleep(time::MINUTE)
        os::exit(0)
    }
    if os::getenv("GO_WANT_HELPER_PROCESS") == "child" {
        let dump_path = os::getenv("GO_WANT_HELPER_PROCESS_FILE")
        if dump_path == "" {
            fmt::fprintf(os::stderr, "Dump file path cannot be blank.")
            os::exit(1)
        }
        let err = os::write_file(dump_path, fmt::sprintf("%d", os::getppid()) as [byte], 0o644)
        if err != nil {
            fmt::fprintf(os::stderr, "Error writing dump file: %v", err)
            os::exit(2)
        }
        os::exit(0)
    }
    let mutable parent = exec::command(testenv::executable(t), "-test.run=^TestChangingProcessParent$")
    parent.env = os::environ().appending("GO_WANT_HELPER_PROCESS=parent")
    let mutable err = parent.start()
    if err != nil {
        t.fatal(err)
    }
    defer function() {
        parent.process.kill()
        parent.wait()
    }()
    const PROCESS_CREATE_PROCESS = 0x0080
    const PROCESS_DUP_HANDLE = 0x0040
    let child_dump_path = filepath::join(t.temp_dir(), "ppid.txt")
    let mutable ph: syscall::Handle = 0
    (ph, err) = syscall::open_process(PROCESS_CREATE_PROCESS | PROCESS_DUP_HANDLE | syscall::PROCESS_QUERY_INFORMATION, false, parent.process.pid as uint32)
    if err != nil {
        t.fatal(err)
    }
    defer syscall::close_handle(ph)
    let mutable child = exec::command(testenv::executable(t), "-test.run=^TestChangingProcessParent$")
    child.env = os::environ().appending_all(["GO_WANT_HELPER_PROCESS=child", "GO_WANT_HELPER_PROCESS_FILE=" + child_dump_path])
    child.sys_proc_attr = &syscall::SysProcAttr { parent_process: ph }
    let mutable child_output: [byte] = nil
    (child_output, err) = child.combined_output()
    if err != nil {
        t.errorf("child failed: %v: %v", err, child_output as string)
    }
    (child_output, err) = os::read_file(child_dump_path)
    if err != nil {
        t.fatalf("reading child output failed: %v", err)
    }
    {
        let got = child_output as string
        let want = fmt::sprintf("%d", parent.process.pid)
        if got != want {
            t.fatalf("child output: want %q, got %q", want, got)
        }
    }
}
