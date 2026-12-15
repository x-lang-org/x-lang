// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/runtime/cgroup/runtime.x
module cgroup

import unsafe as _

//x:linkname throw internal/runtime/cgroup.throw
extern function throw(s: string)
