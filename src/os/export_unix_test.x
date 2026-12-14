// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/export_unix_test.go
module os

import unsafe as _

//go:linkname split_path os.SplitPath
export let split_path = split_path_inner
