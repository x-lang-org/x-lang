// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/link_test.go
module tls

import bytes
import internal.testenv
import os
import path.filepath
import testing

// Tests that the linker is able to remove references to the Client or Server if unused.
export function test_linker_gc(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    t.parallel()
    let tests: [struct { name: string, program: string, want: [string], bad: [string] }] = [struct { name: string, program: string, want: [string], bad: [string] } { name: "empty_import", program: "package main\nimport _ \"crypto/tls\"\nfunc main() {}\n", bad: ["tls.(*Conn)", "type:crypto/tls.clientHandshakeState", "type:crypto/tls.serverHandshakeState"] }, struct { name: string, program: string, want: [string], bad: [string] } { name: "client_and_server", program: "package main\nimport \"crypto/tls\"\nfunc main() {\n  tls.Dial(\"\", \"\", nil)\n  tls.Server(nil, nil)\n}\n", want: ["crypto/tls.(*Conn).clientHandshake", "crypto/tls.(*Conn).serverHandshake"] }, struct { name: string, program: string, want: [string], bad: [string] } {
        name: "only_client",
        program: "package main\nimport \"crypto/tls\"\nfunc main() { tls.Dial(\"\", \"\", nil) }\n",
        want: ["crypto/tls.(*Conn).clientHandshake"],
        bad: ["crypto/tls.(*Conn).serverHandshake"],
    }]
    let tmp_dir = t.common.temp_dir()
    let go_file = filepath::join(tmp_dir, "x.go")
    let exe_file = filepath::join(tmp_dir, "x.exe")
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let err = os::write_file(go_file, tt.program as [byte], 0o644)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            os::remove(exe_file)
            let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "x.exe", "x.go")
            cmd.dir = tmp_dir
            {
                let (out, err) = cmd.combined_output()
                if err != nil {
                    t.common.fatalf("compile: %v\n%s", err, out)
                }
            }
            cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", "x.exe")
            cmd.dir = tmp_dir
            let (nm, err) = testenv::clean_cmd_env(cmd).combined_output()
            if err != nil {
                t.common.fatalf("nm: %v\n%s", err, nm)
            }
            for sym in tt.want {
                if not bytes::contains(nm, sym as [byte]) {
                    t.common.errorf("expected symbol %q not found", sym)
                }
            }
            for sym in tt.bad {
                if bytes::contains(nm, sym as [byte]) {
                    t.common.errorf("unexpected symbol %q found", sym)
                }
            }
        })
    }
}
