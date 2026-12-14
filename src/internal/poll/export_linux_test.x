// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing on linux.
// Since testing imports os and os imports internal/poll,
// the internal/poll tests can not be in package poll.

// Translated from go1.27.5 src/internal/poll/export_linux_test.go
module poll

export let get_pipe = get_pipe_inner

export let put_pipe = put_pipe_inner

export let new_pipe = new_pipe_inner

export let destroy_pipe = destroy_pipe_inner

export function get_pipe_fds(p: &SplicePipe) -> (integer, integer) {
    return (p.splice_pipe_fields.rfd, p.splice_pipe_fields.wfd)
}

export alias SplicePipe = SplicePipe_inner
