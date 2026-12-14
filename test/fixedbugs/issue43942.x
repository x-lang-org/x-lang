// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43942.x
module main

import log

function main() {
    defer function() {
        expect(5, recover())
    }()
    function() {
        expect(nil, recover())
        defer function() {
            defer function() {
                defer function() {
                    defer function() {
                        expect(3, recover())
                    }()
                    defer panic(3)
                    panic(2)
                }()
                defer function() {
                    expect(1, recover())
                }()
                panic(1)
            }()
        }()
    }()
    function() {
        loop {
            defer function() {
                defer panic(5)
            }()
            break
        }
        panic(4)
    }()
}

function expect(want: any, have: any) {
    if want != have {
        log::fatalf("want %v, have %v", want, have)
    }
}
