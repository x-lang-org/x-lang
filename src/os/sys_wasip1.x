// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.2 — src/os/sys_wasip1.x
module os

// SUPPORTS_CLOSE_ON_EXEC reports whether the platform supports the
// O_CLOEXEC flag.
const SUPPORTS_CLOSE_ON_EXEC = false
