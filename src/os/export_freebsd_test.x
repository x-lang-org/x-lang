// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/export_freebsd_test.go
module os

import unsafe as _

//go:linkname poll_copy_file_range_p os.PollCopyFileRangeP
export let poll_copy_file_range_p = &poll_copy_file_range
