// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/scanner/example_test.go
module scanner_test

import fmt
import go.scanner
import go.token

export function example_scanner_scan() {
    let src = "cos(x) + 1i*sin(x) // Euler" as [byte]
    let mutable s = scanner::Scanner {}
    let mutable fset = token::new_file_set()
    let file = fset.add_file("", fset.base(), src.length())
    s.init(file, src, nil, scanner::SCAN_COMMENTS)
    loop {
        let (pos, tok, lit) = s.scan()
        if tok == token::EOF {
            break
        }
        fmt::printf("%s\t%s\t%q\n", fset.position(pos), tok, lit)
    }
}
