// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO: expand the set of supported platforms, with testing. Nothing about
// the instrumentation is OS specific, but only amd64 and arm64 are
// supported in the runtime. See src/runtime/libfuzzer*.
//
// If you update this constraint, also update internal/platform.FuzzInstrumented.
//
//x:build !((darwin || linux || windows || freebsd || openbsd) && (amd64 || arm64 || loong64))

// X 0.0.1 — src/internal/fuzz/counters_unsupported.x
module fuzz

// coverage returns a [byte] containing unique 8-bit counters for each edge of
// the instrumented source code. This coverage data will only be generated if
// `-d=libfuzzer` is set at build time. This can be used to understand the code
// coverage of a test execution.
function coverage() -> [byte] {
    return nil
}
