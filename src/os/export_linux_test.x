// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/export_linux_test.go
module os

import unsafe as _

//go:linkname poll_copy_file_range_p os.PollCopyFileRangeP
export let poll_copy_file_range_p = &poll_copy_file_range

//go:linkname poll_splice_file os.PollSpliceFile
export let poll_splice_file = &poll_splice

//go:linkname get_poll_fd_and_network os.GetPollFDAndNetwork
export let get_poll_fd_and_network = get_poll_fd_and_network_inner

//go:linkname check_pidfd_once os.CheckPidfdOnce
export let check_pidfd_once = check_pidfd_once_inner

export const STATUS_DONE = STATUS_DONE_inner

export function (mutable p: &Process).status() -> ProcessStatus {
    return p.state.load() as ProcessStatus
}
