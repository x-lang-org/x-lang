// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.1 — src/os/removeall_windows.x
module os

import syscall
import unsafe as _

//x:linkname new_dir_file os.newDirFile
function new_dir_file(fd: syscall::Handle, name: string) -> (&File, Error) {
    return (new_file_inner(fd, name, KIND_OPEN_FILE, false), nil)
}
