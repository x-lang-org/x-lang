// errorcheckoutput
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test source files and strings containing NUL and invalid UTF-8.

// X 0.0.1 — test/nul1.x
module main

import fmt
import os

function main() {
    let s = "\xc2\xff"
    let t = "\xd0\xfe"
    let u = "\xab\x00\xfc"
    if s.length() != 2 or s[0] != 0xc2 or s[1] != 0xff or t.length() != 2 or t[0] != 0xd0 or t[1] != 0xfe or u.length() != 3 or u[0] != 0xab or u[1] != 0x00 or u[2] != 0xfc {
        println("BUG: non-UTF-8 string mangled")
        os::exit(2)
    }
    fmt::print("\npackage main\n\nvar x = \"in string " + "\x00" + "\"\t// ERROR \"NUL\"\n\nvar y = " + "`in raw string \x00 foo`" + "  // ERROR \"NUL\"\n\n// in comment " + "\x00" + "  // ERROR \"NUL\"\n\n/* in other comment " + "\x00" + " */ // ERROR \"NUL\"\n\n/* in source code */ " + "\x00" + "// ERROR \"NUL\"\n\nvar xx = \"in string " + "\xc2\xff" + "\" // ERROR \"UTF-8\"\n\nvar yy = " + "`in raw string \xff foo`" + "  // ERROR \"UTF-8\"\n\n// in comment " + "\xe2\x80\x01" + "  // ERROR \"UTF-8\"\n\n/* in other comment " + "\xe0\x00\x00" + " */ // ERROR \"UTF-8|NUL\"\n\n/* in variable name */\nvar z" + "\xc1\x81" + " int // ERROR \"UTF-8\"\n\n/* in source code */ " + "var \xc2A int" + "// ERROR \"UTF-8\"\n\n")
}
