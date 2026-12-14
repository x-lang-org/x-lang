// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vet/main.x
module main

import cmd.internal.objabi
import cmd.internal.telemetry.counter
import "golang.org/x/tools/go/analysis/suite/vet"
import "golang.org/x/tools/go/analysis/unitchecker"

function main() {
    counter::open()
    objabi::add_version_flag()
    counter::inc("vet/invocations")
    unitchecker::main(vet::suite...)
}
