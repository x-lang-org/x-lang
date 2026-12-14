// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/flag_test.go
module testing_test

import flag
import internal.testenv
import os
import os.exec
import testing

let test_flag_arg = flag::string("test_flag_arg", "", "TestFlag: passing -v option")

const FLAG_TEST_ENV = "GO_WANT_FLAG_HELPER_PROCESS"

export function test_flag(mutable t: &testing::T) {
    if os::getenv(FLAG_TEST_ENV) == "1" {
        test_flag_helper(t)
        return
    }
    testenv::must_have_exec(t)
    for flag in ["", "-test.v", "-test.v=test2json"] {
        t.run(flag, function(mutable t: &testing::T) {
            t.parallel()
            let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestFlag$", "-test_flag_arg=" + flag)
            if flag != "" {
                cmd.args = cmd.args.appending(flag)
            }
            cmd.env = cmd.environ().appending(FLAG_TEST_ENV + "=1")
            let (b, err) = cmd.combined_output()
            if b.length() > 0 {
                t.common.logf("%q", b)
            }
            if err != nil {
                t.common.error(err)
            }
        })
    }
}

// test_flag_helper is called by the TestFlagHelper subprocess.
function test_flag_helper(mutable t: &testing::T) {
    let f = flag::lookup("test.v")
    if f == nil {
        t.common.fatal("flag.Lookup(\"test.v\") failed")
    }
    let (bf, mutable ok) = try_as<interface { function is_bool_flag() -> boolean }>(f.value)
    if not ok {
        t.common.errorf("test.v flag (type %T) does not have IsBoolFlag method", f)
    } else if not bf.is_bool_flag() {
        t.common.error("test.v IsBoolFlag() returned false")
    }
    let mutable gf: flag::Getter = nil
    (gf, ok) = try_as<flag::Getter>(f.value)
    if not ok {
        t.common.fatalf("test.v flag (type %T) does not have Get method", f)
    }
    let v = gf.get()
    let mutable want: any = nil
    when *test_flag_arg is {
        "" => {
            want = false
        }
        "-test.v" => {
            want = true
        }
        "-test.v=test2json" => {
            want = "test2json"
        }
        _ => {
            t.common.fatalf("unexpected test_flag_arg %q", *test_flag_arg)
        }
    }
    if v != want {
        t.common.errorf("test.v is %v want %v", v, want)
    }
}
