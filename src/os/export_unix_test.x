// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || wasip1

// X 0.0.3 — src/os/export_unix_test.x
module os

import unsafe as _

//x:linkname split_path os.SplitPath
export let split_path = split_path_inner
