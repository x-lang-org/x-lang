// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || wasip1

// X 0.0.3 — src/os/removeall_unix.x
module os

import unsafe as _

//x:linkname new_dir_file os.newDirFile
function new_dir_file(fd: integer, name: string) -> (&File, Error) {
    return (new_file_inner(fd, name, KIND_NO_POLL, false), nil)
}
