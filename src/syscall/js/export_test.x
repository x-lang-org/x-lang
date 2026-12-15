// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js && wasm

// X 0.0.2 — src/syscall/js/export_test.x
module js

import unsafe as _

//x:linkname js_go syscall/js.JSGo
export let js_go = js_go_inner
