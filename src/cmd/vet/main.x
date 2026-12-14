// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vet/main.go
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
