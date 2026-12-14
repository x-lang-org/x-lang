// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.1 — src/runtime/mem_wasip1.x
module runtime

import unsafe as _

//x:linkname reset_memory_data_view runtime.resetMemoryDataView
function reset_memory_data_view() {
}
