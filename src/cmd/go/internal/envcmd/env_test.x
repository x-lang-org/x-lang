// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/cmd/go/internal/envcmd/env_test.go
module envcmd

import bytes
import cmd.go.internal.cfg
import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import testing
import unicode

export function fuzz_print_env_escape(mutable f: &testing::F) {
    f.add("$(echo 'cc\"'; echo 'OOPS=\"oops')")
    f.add("$(echo shell expansion 1>&2)")
    f.add("''")
    f.add("C:\\\"Program Files\"\\")
    f.add("\\\\\"Quoted Host\"\\\\share")
    f.add("\xfb")
    f.add("0")
    f.add("")
    f.add("''''''''")
    f.add("\r")
    f.add("\n")
    f.add("E,%")
    f.fuzz(function(mutable t: &testing::T, s: string) {
        t.parallel()
        for c in s as [byte] {
            if c == 0 {
                t.common.skipf("skipping %q: contains a null byte. Null bytes can't occur in the environment" + " outside of Plan 9, which has different code path than Windows and Unix that this test" + " isn't testing.", s)
            }
            if c > unicode::MAX_ASCII {
                t.common.skipf("skipping %#q: contains a non-ASCII character %q", s, c)
            }
            if not unicode::is_graphic(c as character) and not unicode::is_space(c as character) {
                t.common.skipf("skipping %#q: contains non-graphic character %q", s, c)
            }
            if (runtime::GOOS == "windows" and c == '\r') or c == '\n' {
                t.common.skipf("skipping %#q on Windows: contains unescapable character %q", s, c)
            }
        }
        let mutable b = bytes::Buffer {}
        if runtime::GOOS == "windows" {
            b.write_string("@echo off\n")
        }
        print_env(&b, [cfg::EnvVar { name: "var", value: s }], false)
        let mutable want: string = ""
        if runtime::GOOS == "windows" {
            fmt::fprintf(&b, "echo \"%%var%%\"\n")
            want += "\"" + s + "\"\r\n"
        } else {
            fmt::fprintf(&b, "printf '%%s\\n' \"$var\"\n")
            want += s + "\n"
        }
        let mutable scriptfilename = "script.sh"
        if runtime::GOOS == "windows" {
            scriptfilename = "script.bat"
        }
        let mutable cmd: &exec::Cmd = nil
        if runtime::GOOS == "windows" {
            let scriptfile = filepath::join(t.common.temp_dir(), scriptfilename)
            {
                let err = os::write_file(scriptfile, b.bytes(), 0o777)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            cmd = testenv::command(t, "cmd.exe", "/C", scriptfile)
        } else {
            cmd = testenv::command(t, "sh", "-c", b.string())
        }
        let (out, err) = cmd.output()
        t.common.log(out as string)
        if err != nil {
            t.common.fatal(err)
        }
        if out as string != want {
            t.common.fatalf("output of running PrintEnv script and echoing variable: got: %q, want: %q", out as string, want)
        }
    })
}
