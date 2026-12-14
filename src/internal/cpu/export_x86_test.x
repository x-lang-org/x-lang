// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64

// Translated from go1.27.5 src/internal/cpu/export_x86_test.go
module cpu

import unsafe as _

//go:linkname get_goamd64level internal/cpu.GetGOAMD64level
export let get_goamd64level = get_goamd64level_inner
