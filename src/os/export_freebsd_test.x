// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/export_freebsd_test.x
module os

import unsafe as _

//x:linkname poll_copy_file_range_p os.PollCopyFileRangeP
export let poll_copy_file_range_p = &poll_copy_file_range
