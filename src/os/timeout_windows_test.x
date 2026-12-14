// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/timeout_windows_test.x
module os_test

import os
import testing

function init() {
    pipe_deadlines_test_cases = [PipeDeadlineTest { name: "named overlapped pipe", create: function(t: &testing::T) -> (&os::File, &os::File) {
        let mutable r: &os::File = nil
        let mutable w: &os::File = nil
        let name = pipe_name()
        w = new_byte_pipe(t, name, true)
        r = new_file_overlapped(t, name, true)
        return (r, w)
    } }]
}
