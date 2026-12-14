// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// mksyscall_windows wraps golang.org/x/sys/windows/mkwinsyscall.

// Translated from go1.27.5 src/syscall/mksyscall_windows.go
module main

import bytes
import os
import os.exec
import path.filepath
import runtime

function main() {
    let go_tool = filepath::join(runtime::goroot(), "bin", "go")
    let mutable list_cmd = exec::command(go_tool, "list", "-m")
    list_cmd.env = os::environ().appending("GO111MODULE=on")
    let mutable cmd_env: [string] = nil
    let mutable mod_args: [string] = nil
    {
        let (out, err) = list_cmd.output()
        if err == nil and bytes::trim_space(out) as string == "std" {
            cmd_env = os::environ().appending("GO111MODULE=on")
            mod_args = ["-mod=readonly"]
        } else {
            os::stderr.write_string("WARNING: Please switch from using:\n    go run $GOROOT/src/syscall/mksyscall_windows.go\nto using:\n    go run golang.org/x/sys/windows/mkwinsyscall\n")
        }
    }
    let mutable args = ["run"].extend(mod_args)
    args = args.appending("golang.org/x/sys/windows/mkwinsyscall")
    args = args.extend(os::args[1..])
    let mutable cmd = exec::command(go_tool, args...)
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    cmd.env = cmd_env
    let err = cmd.run()
    if err != nil {
        os::exit(1)
    }
}
