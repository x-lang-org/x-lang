// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/compiler.x
module runtime

// COMPILER is the name of the compiler toolchain that built the
// running binary. Known toolchains are:
// gc      Also known as cmd/compile.
// gccgo   The gccgo front end, part of the GCC compiler suite.
export const COMPILER = "gc"
