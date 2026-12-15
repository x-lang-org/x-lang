// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.3 — src/syscall/export_wasip1_test.x
module syscall

import unsafe as _

//x:linkname join_path syscall.JoinPath
export function join_path(dir: string, file: string) -> string {
    return join_path_inner(dir, file)
}
