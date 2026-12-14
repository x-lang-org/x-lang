// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/quotedprintable/example_test.go
module quotedprintable_test

import fmt
import io
import mime.quotedprintable
import os
import strings

export function example_new_reader() {
    for s in ["=48=65=6C=6C=6F=2C=20=47=6F=70=68=65=72=73=21", "invalid escape: <b style=\"font-size: 200%\">hello</b>", "Hello, Gophers! This symbol will be unescaped: =3D and this will be written in =\r\none line."] {
        let (b, err) = io::read_all(quotedprintable::new_reader(strings::new_reader(s)))
        fmt::printf("%s %v\n", b, err)
    }
}

export function example_new_writer() {
    let mutable w = quotedprintable::new_writer(os::stdout)
    w.write("These symbols will be escaped: = \t" as [byte])
    w.close()
}
