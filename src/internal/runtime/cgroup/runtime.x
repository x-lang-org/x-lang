// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/cgroup/runtime.go
module cgroup

import unsafe as _

//go:linkname throw internal/runtime/cgroup.throw
extern function throw(s: string)
