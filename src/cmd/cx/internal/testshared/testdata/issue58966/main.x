// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import crypto.elliptic

let mutable curve: elliptic::Curve

function main() {
    when curve is {
        elliptic::p224() => {
        }
    }
}
