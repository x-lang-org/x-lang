// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js

// X 0.0.1 — src/runtime/mem_js.x
module runtime

import unsafe as _

//x:linkname reset_memory_data_view runtime.resetMemoryDataView
// reset_memory_data_view signals the JS front-end that WebAssembly's memory.grow instruction has been used.
// This allows the front-end to replace the old DataView object with a new one.
//x:wasmimport gojs runtime.resetMemoryDataView
extern function reset_memory_data_view()
