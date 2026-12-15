// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import io
import runtime.pprof

function main() {
}

export function start() {
    pprof::start_cpu_profile(io::discard)
}
