// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing on windows.

// X 0.0.1 — src/internal/poll/export_windows_test.x
module poll

import unsafe as _

//x:linkname skips_completion_port_on_success internal/poll.SkipsCompletionPortOnSuccess
export function skips_completion_port_on_success(fd: &FD) -> boolean {
    return not fd.wait_on_success
}
