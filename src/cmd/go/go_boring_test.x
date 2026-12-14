// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/cmd/go/go_boring_test.go
module main_test

import testing

export function test_boring_internal_link(t: &testing::T) {
    let tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    tg.temp_file("main.go", "package main\n\t\timport \"crypto/sha1\"\n\t\tfunc main() {\n\t\t\tsha1.New()\n\t\t}")
    tg.run("build", "-ldflags=-w -extld=false", tg.path("main.go"))
    tg.run("build", "-ldflags=-extld=false", tg.path("main.go"))
}
