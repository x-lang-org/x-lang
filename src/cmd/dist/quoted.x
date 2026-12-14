// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/quoted.go
module main

import fmt
import unsafe as _

//go:linkname quoted_split cmd/dist.quotedSplit
// quoted_split is a verbatim copy from cmd/internal/quoted.go:Split and its
// dependencies (isSpaceByte). Since this package is built using the host's
// Go compiler, it cannot use `cmd/internal/...`. We also don't want to export
// it to all Go users.
// Please keep those in sync.
function quoted_split(mutable s: string) -> ([string], Error) {
    let mutable f: [string] = nil
    while s.length() > 0 {
        while s.length() > 0 and is_space_byte(s[0]) {
            s = s[1..]
        }
        if s.length() == 0 {
            break
        }
        if s[0] == '"' or s[0] == '\'' {
            let quote = s[0]
            s = s[1..]
            let mutable i = 0
            while i < s.length() and s[i] != quote {
                i += 1
            }
            if i >= s.length() {
                return (nil, fmt::errorf("unterminated %c string", quote))
            }
            f = f.appending(s[..<i])
            s = s[i + 1..]
            continue
        }
        let mutable i = 0
        while i < s.length() and not is_space_byte(s[i]) {
            i += 1
        }
        f = f.appending(s[..<i])
        s = s[i..]
    }
    return (f, nil)
}

//go:linkname is_space_byte cmd/dist.isSpaceByte
function is_space_byte(c: byte) -> boolean {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r'
}
