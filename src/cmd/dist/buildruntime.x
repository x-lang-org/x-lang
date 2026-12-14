// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/buildruntime.go
module main

import fmt
import os
import strings

// mkzversion writes zversion.go:
// package sys
// (Nothing right now!)
function mkzversion(dir: string, file: string) {
    let mutable buf = strings::Builder {}
    write_header(&buf)
    fmt::fprintf(&buf, "package sys\n")
    writefile(buf.string(), file, WRITE_SKIP_SAME)
}

// mkbuildcfg writes internal/buildcfg/zbootstrap.go:
// package buildcfg
// const defaultGOROOT = <goroot>
// const defaultGO386 = <go386>
// ...
// const defaultGOOS = runtime.GOOS
// const defaultGOARCH = runtime.GOARCH
// The use of runtime.GOOS and runtime.GOARCH makes sure that
// a cross-compiled compiler expects to compile for its own target
// system. That is, if on a Mac you do:
// GOOS=linux GOARCH=ppc64 go build cmd/compile
// the resulting compiler will default to generating linux/ppc64 object files.
// This is more useful than having it default to generating objects for the
// original target (in this example, a Mac).
function mkbuildcfg(file: string) {
    let mutable buf = strings::Builder {}
    write_header(&buf)
    fmt::fprintf(&buf, "package buildcfg\n")
    fmt::fprintln(&buf)
    fmt::fprintf(&buf, "import \"runtime\"\n")
    fmt::fprintln(&buf)
    fmt::fprintf(&buf, "const DefaultGO386 = `%s`\n", go386)
    fmt::fprintf(&buf, "const DefaultGOAMD64 = `%s`\n", goamd64)
    fmt::fprintf(&buf, "const DefaultGOARM = `%s`\n", goarm)
    fmt::fprintf(&buf, "const DefaultGOARM64 = `%s`\n", goarm64)
    fmt::fprintf(&buf, "const DefaultGOMIPS = `%s`\n", gomips)
    fmt::fprintf(&buf, "const DefaultGOMIPS64 = `%s`\n", gomips64)
    fmt::fprintf(&buf, "const DefaultGOPPC64 = `%s`\n", goppc64)
    fmt::fprintf(&buf, "const DefaultGORISCV64 = `%s`\n", goriscv64)
    fmt::fprintf(&buf, "const defaultGOEXPERIMENT = `%s`\n", goexperiment)
    fmt::fprintf(&buf, "const defaultGO_EXTLINK_ENABLED = `%s`\n", goextlinkenabled)
    fmt::fprintf(&buf, "const defaultGO_LDSO = `%s`\n", defaultldso)
    fmt::fprintf(&buf, "const version = `%s`\n", findgoversion())
    fmt::fprintf(&buf, "const defaultGOOS = runtime.GOOS\n")
    fmt::fprintf(&buf, "const defaultGOARCH = runtime.GOARCH\n")
    fmt::fprintf(&buf, "const DefaultGOFIPS140 = `%s`\n", gofips140)
    fmt::fprintf(&buf, "const DefaultCGO_ENABLED = %s\n", quote(os::getenv("CGO_ENABLED")))
    writefile(buf.string(), file, WRITE_SKIP_SAME)
}

// mkobjabi writes cmd/internal/objabi/zbootstrap.go:
// package objabi
// (Nothing right now!)
function mkobjabi(file: string) {
    let mutable buf = strings::Builder {}
    write_header(&buf)
    fmt::fprintf(&buf, "package objabi\n")
    writefile(buf.string(), file, WRITE_SKIP_SAME)
}
