// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/chdir_test.go
module main

import cmd.go.internal.base
import os
import strings
import testing

export function test_chdir(mutable t: &testing::T) {
    t.parallel()
    let (script, err) = os::read_file("testdata/script/chdir.txt")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable walk: (string, &base::Command) -> unit = nil
    walk = function(name: string, mutable cmd: &base::Command) {
        if cmd.commands.length() > 0 {
            for sub in cmd.commands {
                walk(name + " " + sub.name(), sub)
            }
            return
        }
        if not cmd.runnable() {
            return
        }
        if cmd.custom_flags {
            if not strings::contains(script as string, "# " + name + "\n") {
                t.common.errorf("%s has custom flags, not tested in testdata/script/chdir.txt", name)
            }
            return
        }
        let f = cmd.flag.lookup("C")
        if f == nil {
            t.common.errorf("%s has no -C flag", name)
        } else if f.usage != "AddChdirFlag" {
            t.common.errorf("%s has -C flag but not from AddChdirFlag", name)
        }
    }
    walk("go", base::go)
}
