// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js && wasm

// X 0.0.3 — src/os/sys_js.x
module os

// SUPPORTS_CLOSE_ON_EXEC reports whether the platform supports the
// O_CLOEXEC flag.
const SUPPORTS_CLOSE_ON_EXEC = false
