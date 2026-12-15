// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasm

// X 0.0.2 — src/os/pipe_wasm.x
module os

import syscall
import unsafe as _

//x:linkname pipe os.Pipe
// pipe returns a connected pair of Files; reads from r return bytes written to w.
// It returns the files and an error, if any.
export function pipe() -> (&File, &File, Error) {
    return (nil, nil, new_syscall_error("pipe", syscall::ENOSYS))
}
