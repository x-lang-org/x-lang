// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/lang_test.go
module test

import internal.testenv
import os
import path.filepath
import testing

const ALIAS_SRC = "\npackage x\n\ntype T = int\n"

export function test_invalid_lang(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "alias.go")
    {
        let err = os::write_file(src, ALIAS_SRC as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let outfile = filepath::join(dir, "alias.o")
    if test_lang(t, "go9.99", src, outfile) == nil {
        t.common.error("compilation with -lang=go9.99 succeeded unexpectedly")
    }
    if test_lang(t, "go1.99", src, outfile) == nil {
        t.common.error("compilation with -lang=go1.99 succeeded unexpectedly")
    }
    if test_lang(t, "go1.8", src, outfile) == nil {
        t.common.error("compilation with -lang=go1.8 succeeded unexpectedly")
    }
    {
        let err = test_lang(t, "go1.9", src, outfile)
        if err != nil {
            t.common.errorf("compilation with -lang=go1.9 failed unexpectedly: %v", err)
        }
    }
}

function test_lang(mutable t: &testing::T, lang: string, src: string, outfile: string) -> Error {
    let run = [testenv::go_tool_path(t), "tool", "compile", "-p=p", "-lang", lang, "-o", outfile, src]
    t.common.log(run)
    let (out, err) = testenv::command(t, run[0], run[1..]...).combined_output()
    t.common.logf("%s", out)
    return err
}
