// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8132. stack walk handling of panic stack was confused
// about what was legal.

// X 0.0.1 — test/fixedbugs/issue8132.x
module main

import runtime

let mutable p: &integer

function main() {
    function() {
        defer function() {
            runtime::gc()
            recover()
        }()
        let x: [byte; 8192] = ([byte; 8192])::zero()
        function(x: [byte; 8192]) {
            defer function() {
                {
                    let err = recover()
                    if err != nil {
                        println(*p)
                    }
                }
            }()
            println(*p)
        }(x)
    }()
}
