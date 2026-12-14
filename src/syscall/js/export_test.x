// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/js/export_test.go
module js

import unsafe as _

//go:linkname js_go syscall/js.JSGo
export let js_go = js_go_inner
