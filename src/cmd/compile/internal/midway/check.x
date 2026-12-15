// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/midway/check.x
module midway

import cmd.compile.internal.base
import cmd.compile.internal.syntax

// check_positions checks that all nodes in the files have known positions.
// This converts lack-of-Pos into an early fatal error instead of a later
// weird downstream error (e.g., in the linker, in debugging information).
export function check_positions(files: [&syntax::File], phase: string) {
    for file in files {
        syntax::inspect(file, function(n: syntax::Node) -> boolean {
            if n == nil {
                return true
            }
            if not n.pos().is_known() {
                base::fatalf("Phase %s, Node without known position: %T\n", phase, n)
            }
            return true
        })
    }
}
