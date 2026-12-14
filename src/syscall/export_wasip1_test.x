// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/syscall/export_wasip1_test.go
module syscall

import unsafe as _

//go:linkname join_path syscall.JoinPath
export function join_path(dir: string, file: string) -> string {
    return join_path_inner(dir, file)
}
