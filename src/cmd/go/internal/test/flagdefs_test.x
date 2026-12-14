// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/test/flagdefs_test.go
module test

import cmd.go.internal.cfg
import cmd.go.internal.test.internal.genflags
import internal.testenv
import maps
import os
import testing

export function test_main(mutable m: &testing::M) {
    cfg::set_goroot(testenv::goroot(nil), false)
    os::exit(m.run())
}

// test_pass_flag_to_test ensures that the generated table of flags is
// consistent with output of "go tool vet -flags", using the installed
// go command---so if it fails, you may need to re-run make.bash.
export function test_pass_flag_to_test(mutable t: &testing::T) {
    let want_names = genflags::short_test_flags()
    let mutable missing = ({string: boolean})::new()
    for name in want_names {
        if not pass_flag_to_test[name] {
            missing[name] = true
        }
    }
    if missing.length() > 0 {
        t.common.errorf("passFlagToTest is missing entries: %v", missing)
    }
    let extra = maps::clone(pass_flag_to_test)
    for name in want_names {
        extra.remove(name)
    }
    if extra.length() > 0 {
        t.common.errorf("passFlagToTest contains extra entries: %v", extra)
    }
    if t.common.failed() {
        t.common.logf("To regenerate:\n\tgo generate cmd/go/internal/test")
    }
}

export function test_pass_analyzers_to_vet(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (want_names, err) = genflags::vet_analyzers()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable missing = ({string: boolean})::new()
    for name in want_names {
        if not pass_analyzers_to_vet[name] {
            missing[name] = true
        }
    }
    if missing.length() > 0 {
        t.common.errorf("passAnalyzersToVet is missing entries: %v", missing)
    }
    let extra = maps::clone(pass_analyzers_to_vet)
    for name in want_names {
        extra.remove(name)
    }
    if extra.length() > 0 {
        t.common.errorf("passFlagToTest contains extra entries: %v", extra)
    }
    if t.common.failed() {
        t.common.logf("To regenerate:\n\tgo generate cmd/go/internal/test")
    }
}
