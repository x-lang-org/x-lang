// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import io
import runtime.pprof
import "C" as c

//export go_start_profile
function go_start_profile() {
    pprof::start_cpu_profile(io::discard)
}

//export go_stop_profile
function go_stop_profile() {
    pprof::stop_cpu_profile()
}

function main() {
}
