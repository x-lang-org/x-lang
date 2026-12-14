// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/os/sys_js.go
module os

// SUPPORTS_CLOSE_ON_EXEC reports whether the platform supports the
// O_CLOEXEC flag.
const SUPPORTS_CLOSE_ON_EXEC = false
