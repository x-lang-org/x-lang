// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/os/export_linux_test.x
module os

import unsafe as _

//x:linkname poll_copy_file_range_p os.PollCopyFileRangeP
export let poll_copy_file_range_p = &poll_copy_file_range

//x:linkname poll_splice_file os.PollSpliceFile
export let poll_splice_file = &poll_splice

//x:linkname get_poll_fd_and_network os.GetPollFDAndNetwork
export let get_poll_fd_and_network = get_poll_fd_and_network_inner

//x:linkname check_pidfd_once os.CheckPidfdOnce
export let check_pidfd_once = check_pidfd_once_inner

export const STATUS_DONE = STATUS_DONE_inner

export function (mutable p: &Process).status() -> ProcessStatus {
    return p.state.load() as ProcessStatus
}
