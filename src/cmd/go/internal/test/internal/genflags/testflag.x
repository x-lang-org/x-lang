// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/test/internal/genflags/testflag.go
module genflags

import flag
import strings
import testing

// short_test_flags returns the set of "-test." flag shorthand names that end
// users may pass to 'go test'.
export function short_test_flags() -> [string] {
    testing::init()
    let mutable names: [string] = nil
    flag::visit_all(function(f: &flag::Flag) {
        let mutable name: string = ""
        let mutable found: boolean = false
        {
            (name, found) = strings::cut_prefix(f.name, "test.")
            if not found {
                return
            }
        }
        when name is {
            "testlogfile" | "paniconexit0" | "fuzzcachedir" | "fuzzworker" | "gocoverdir" => {
            }
            _ => {
                names = names.appending(name)
            }
        }
    })
    return names
}
