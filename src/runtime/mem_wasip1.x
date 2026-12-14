// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/runtime/mem_wasip1.go
module runtime

import unsafe as _

//go:linkname reset_memory_data_view runtime.resetMemoryDataView
function reset_memory_data_view() {
}
