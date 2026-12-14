// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(windows || js || wasip1)

// Translated from go1.27.5 misc/go_android_exec/exitcode_test.go
module main

import regexp
import strings
import testing

export function test_exit_code_filter(mutable t: &testing::T) {
    let mutable out = strings::Builder {}
    let (mutable f, exit_str) = new_exit_code_filter(&out)
    let pre = "abc" + exit_str + "123def"
    let text = pre + exit_str + "1"
    {
        let mutable i = 0
        while i < text.length() {
            let (_, err) = f.write([text[i]])
            if err != nil {
                t.common.fatal(err)
            }
            i += 1
        }
    }
    {
        let want = pre
        let got = out.string()
        if want != got {
            t.common.errorf("filter should have already flushed %q, but flushed %q", want, got)
        }
    }
    let (code, err) = f.finish()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let want = pre
        let got = out.string()
        if want != got {
            t.common.errorf("want output %q, got %q", want, got)
        }
    }
    {
        let want = 1
        if want != code {
            t.common.errorf("want exit code %d, got %d", want, code)
        }
    }
}

export function test_exit_code_missing(mutable t: &testing::T) {
    let mutable want_err: &regexp::Regexp = nil
    let check = function(text: string) {
        t.common.helper()
        let mutable out = strings::Builder {}
        let (mutable f, exit_str) = new_exit_code_filter(&out)
        {
            let want = "exitcode="
            if want != exit_str {
                t.common.fatalf("test assumes exitStr will be %q, but got %q", want, exit_str)
            }
        }
        f.write(text as [byte])
        let (_, err) = f.finish()
        if err == nil or not want_err.match_string(err.error()) {
            t.common.errorf("want error matching %s, got %s", want_err, err)
        }
        {
            let got = out.string()
            if text != got {
                t.common.errorf("want full output %q, got %q", text, got)
            }
        }
    }
    want_err = regexp::must_compile("^no exit code")
    check("abc")
    check("exitcode")
    check("exitcode=")
    check("exitcode=123\n")
    want_err = regexp::must_compile("^bad exit code: .* value out of range")
    check("exitcode=999999999999999999999999")
}
