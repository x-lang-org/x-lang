// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin

// Translated from go1.27.5 src/runtime/export_pipe_test.go
module runtime

import unsafe as _

//go:linkname pipe runtime.Pipe
export let pipe = pipe_inner
