// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48898.x
module main

function main() {
    defer function() {
        println(assert_as<integer>(recover()))
    }()
    function() {
        function() -> [integer; 2] {
            type _ = integer
            return ([integer; 2])::zero()
        }()
        function() {
            defer function() {
                defer function() {
                    recover()
                }()
                defer panic(3)
                panic(2)
            }()
            defer function() {
                recover()
            }()
            panic(1)
        }()
        defer function() {
        }()
    }()
    let x = 123
    function() {
        defer print(x)
        function() {
            defer function() {
            }()
            panic(4)
        }()
    }()
}
