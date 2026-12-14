// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug345.dir/main.x
module main

import bufio
import io as goio
import "./io"

function main() {
    let w: io::Writer = nil
    bufio::new_writer(w)
    let mutable x = goio::SectionReader {}
    io::sr(&x)
}
