// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js

// Translated from go1.27.5 src/runtime/mem_js.go
module runtime

import unsafe as _

//go:linkname reset_memory_data_view runtime.resetMemoryDataView
// reset_memory_data_view signals the JS front-end that WebAssembly's memory.grow instruction has been used.
// This allows the front-end to replace the old DataView object with a new one.
//go:wasmimport gojs runtime.resetMemoryDataView
extern function reset_memory_data_view()
