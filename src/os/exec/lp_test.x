// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/lp_test.go
module exec

import testing

let non_existent_paths = ["some-non-existent-path", "non-existent-path/slashed"]

export function test_look_path_not_found(mutable t: &testing::T) {
    for name in non_existent_paths {
        let (path, err) = look_path(name)
        if err == nil {
            t.common.fatalf("LookPath found %q in $PATH", name)
        }
        if path != "" {
            t.common.fatalf("LookPath path == %q when err != nil", path)
        }
        let (perr, ok) = try_as<&ErrorValue>(err)
        if not ok {
            t.common.fatal("LookPath error is not an exec.Error")
        }
        if perr.name != name {
            t.common.fatalf("want Error name %q, got %q", name, perr.name)
        }
    }
}
