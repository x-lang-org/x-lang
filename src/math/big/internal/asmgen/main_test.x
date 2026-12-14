// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/main_test.go
module asmgen

import bytes
import flag
import internal.diff
import os
import testing

let generate_flag = flag::bool("generate", false, "generate files")

export function test(mutable t: &testing::T) {
    for arch in arches {
        t.run(arch.name, function(mutable t: &testing::T) {
            let (file, data) = generate(arch)
            let (old, err) = os::read_file("../../" + file)
            if err == nil and bytes::equal(old, data) {
                return
            }
            if *generate_flag {
                {
                    let err = os::write_file("../../" + file, data, 0o666)
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
                return
            }
            if err != nil {
                t.common.fatal(err)
            }
            t.common.fatalf("generated assembly differs:\n%s\n", diff::diff("../../" + file, old, "regenerated", data))
        })
    }
}
