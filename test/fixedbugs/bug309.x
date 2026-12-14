// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1016

// X 0.0.1 — test/fixedbugs/bug309.x
module bug309

function foo(t: any, c: Channel<integer>) {
    {
        let v = t
        when v is {
            integer => {
                wait race {
                    c.receive() => {
                    }
                }
            }
            _ => {
                _ = v
            }
        }
    }
}
