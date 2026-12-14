// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !wasip1

// Translated from go1.27.5 src/cmd/go/internal/toolchain/exec.go
module toolchain

import cmd.go.internal.base
import fmt
import internal.godebug
import os
import os.exec as exec_pkg
import runtime
import syscall

// exec_go_toolchain execs the Go toolchain with the given name (gotoolchain),
// GOROOT directory, and go command executable.
// The GOROOT directory is empty if we are invoking a command named
// gotoolchain found in $PATH.
function exec_go_toolchain(gotoolchain: string, dir: string, exe: string) {
    os::setenv(TARGET_ENV, gotoolchain)
    if dir == "" {
        os::unsetenv("GOROOT")
    } else {
        os::setenv("GOROOT", dir)
    }
    if toolchain_trace {
        if dir == "" {
            fmt::fprintf(os::stderr, "go: using %s toolchain located in system PATH (%s)\n", gotoolchain, exe)
        } else {
            fmt::fprintf(os::stderr, "go: using %s toolchain from cache located at %s\n", gotoolchain, exe)
        }
    }
    if godebug::new("#gotoolchainexec").value() == "0" or runtime::GOOS == "windows" {
        let mutable cmd = exec_pkg::command(exe, os::args[1..]...)
        cmd.stdin = os::stdin
        cmd.stdout = os::stdout
        cmd.stderr = os::stderr
        let err = cmd.run()
        if err != nil {
            {
                let (mutable e, ok) = try_as<&exec_pkg::ExitError>(err)
                if ok and e.process_state != nil {
                    if e.process_state.exited() {
                        os::exit(e.process_state.exit_code())
                    }
                    base::fatalf("exec %s: %s", gotoolchain, e.process_state)
                }
            }
            base::fatalf("exec %s: %s", exe, err)
        }
        os::exit(0)
    }
    let err = syscall::exec(exe, os::args, os::environ())
    base::fatalf("exec %s: %v", gotoolchain, err)
}
