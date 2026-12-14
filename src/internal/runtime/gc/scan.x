// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan.go
module gc

import internal.goarch

// ObjMask is a bitmap where each bit corresponds to an object in a span.
// It is sized to accommodate all size classes.
export type ObjMask = [uintptr; MAX_OBJS_PER_SPAN / (goarch::PTR_SIZE * 8)]

// PtrMask is a bitmap where each bit represents a pointer-word in a single runtime page.
export type PtrMask = [uintptr; PAGE_SIZE / goarch::PTR_SIZE / (goarch::PTR_SIZE * 8)]
