// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import io
import runtime
import runtime.pprof
import unsafe

function main() {
    runtime::set_cx_traceback(0, (C::tsan_traceback as unsafe::Pointer), nil, nil)
    pprof::start_cpu_profile(io::discard)
    C::run_threads(C::int(runtime::gomaxprocs(0)))
    pprof::stop_cpu_profile()
}
