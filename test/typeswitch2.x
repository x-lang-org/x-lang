// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that various erroneous type switches are caught by the compiler.
// Does not compile.

// X 0.0.1 — test/typeswitch2.x
module main

import io

function whatis(x: any) -> string {
    when x is {
        integer => {
            return "int"
        }
        integer => {
            return "int8"
        }
        io::Reader => {
            return "Reader1"
        }
        io::Reader => {
            return "Reader2"
        }
        interface { private function r(); private function w() } => {
            return "rw"
        }
        interface { private function r(); private function w() } => {
            return "wr"
        }
    }
    return ""
}
