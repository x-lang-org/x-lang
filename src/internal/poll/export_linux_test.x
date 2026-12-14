// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing on linux.
// Since testing imports os and os imports internal/poll,
// the internal/poll tests can not be in package poll.

// X 0.0.1 — src/internal/poll/export_linux_test.x
module poll

import unsafe as _

//x:linkname get_pipe internal/poll.GetPipe
export let get_pipe = get_pipe_inner

//x:linkname put_pipe internal/poll.PutPipe
export let put_pipe = put_pipe_inner

//x:linkname new_pipe internal/poll.NewPipe
export let new_pipe = new_pipe_inner

//x:linkname destroy_pipe internal/poll.DestroyPipe
export let destroy_pipe = destroy_pipe_inner

//x:linkname get_pipe_fds internal/poll.GetPipeFds
export function get_pipe_fds(p: &SplicePipe) -> (integer, integer) {
    return (p.splice_pipe_fields.rfd, p.splice_pipe_fields.wfd)
}

export alias SplicePipe = SplicePipe_inner
