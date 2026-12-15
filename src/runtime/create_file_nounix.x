// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix

// X 0.0.2 — src/runtime/create_file_nounix.x
module runtime

const CAN_CREATE_FILE = false

function create(name: &byte, perm: int32) -> int32 {
    throw("unimplemented")
    return -1
}
