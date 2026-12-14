// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 873, 2162

// X 0.0.1 — test/fixedbugs/bug373.x
module foo

function f(x: any) {
    when x is {
        integer => {
        }
    }
}

function g(x: any) {
    when x is {
        integer => {
        }
        float32 as t => {
            println(t)
        }
    }
}

function h(x: any) {
    {
        let t = x
        when t is {
            integer => {
            }
            float32 => {
            }
            _ => {
                println(t)
            }
        }
    }
}
