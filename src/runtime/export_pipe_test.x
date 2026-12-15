// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin

// X 0.0.2 — src/runtime/export_pipe_test.x
module runtime

import unsafe as _

//x:linkname pipe runtime.Pipe
export let pipe = pipe_inner
