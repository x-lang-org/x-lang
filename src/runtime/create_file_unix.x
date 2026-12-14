// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/runtime/create_file_unix.x
module runtime

const CAN_CREATE_FILE = true

// create returns an fd to a write-only file.
function create(name: &byte, perm: int32) -> int32 {
    return open(name, O_CREAT | O_WRONLY | O_TRUNC, perm)
}
