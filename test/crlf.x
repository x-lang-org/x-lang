// runoutput
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test source files and strings containing \r and \r\n.

// X 0.0.1 — test/crlf.x
module main

import fmt
import strings

function main() {
    prog = strings::replace(prog, "BQ", "`", -1)
    prog = strings::replace(prog, "CR", "\r", -1)
    fmt::print(prog)
}

let prog = "\npackage main\nCR\n\nimport \"fmt\"\n\nvar CR s = \"hello\\n\" + CR\n\t\" world\"CR\n\nvar t = BQhelloCR\n worldBQ\n\nvar u = BQhCReCRlCRlCRoCR\n worldBQ\n\nvar golden = \"hello\\n world\"\n\nfunc main() {\n\tif s != golden {\n\t\tfmt.Printf(\"s=%q, want %q\", s, golden)\n\t}\n\tif t != golden {\n\t\tfmt.Printf(\"t=%q, want %q\", t, golden)\n\t}\n\tif u != golden {\n\t\tfmt.Printf(\"u=%q, want %q\", u, golden)\n\t}\n}\n"
