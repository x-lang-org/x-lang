// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/script/engine_test.go
module script

import context
import slices
import testing

export function fuzz_quote_args(mutable f: &testing::F) {
    let (state, err) = new_state(context::background(), f.common.temp_dir(), nil)
    if err != nil {
        f.common.fatalf("failed to create state: %v", err)
    }
    f.add("foo")
    f.add("\"foo\"")
    f.add("'foo'")
    f.fuzz(function(mutable t: &testing::T, s: string) {
        let give = [s]
        let quoted = quote_args(give)
        let (cmd, err) = parse("file.txt", 42, "cmd " + quoted)
        if err != nil {
            t.common.fatalf("quoteArgs(%q) = %q cannot be parsed: %v", give, quoted, err)
        }
        let args = expand_args(state, cmd.raw_args, nil)
        if not slices::equal(give, args) {
            t.common.fatalf("quoteArgs failed to round-trip.\ninput:\n\t%#q\nquoted:\n\t%q\nparsed:\n\t%#q", give, quoted, args)
        }
    })
}
