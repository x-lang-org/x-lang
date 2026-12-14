// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/pprof/pprof_rusage.go
module pprof

import fmt
import io
import runtime
import syscall
import unsafe as _

//go:linkname add_max_rss runtime/pprof.addMaxRSS
// Adds MaxRSS to platforms that are supported.
function add_max_rss(w: io::Writer) {
    let mutable rss_to_bytes: uintptr = 0
    when runtime::GOOS is {
        "aix" | "android" | "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" => {
            rss_to_bytes = 1024
        }
        "darwin" | "ios" => {
            rss_to_bytes = 1
        }
        "illumos" | "solaris" => {
            rss_to_bytes = syscall::getpagesize() as uintptr
        }
        _ => {
            panic("unsupported OS")
        }
    }
    let mutable rusage = syscall::Rusage {}
    let err = syscall::getrusage(syscall::RUSAGE_SELF, &rusage)
    if err == nil {
        fmt::fprintf(w, "# MaxRSS = %d\n", (rusage.maxrss as uintptr) * rss_to_bytes)
    }
}
