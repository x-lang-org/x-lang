// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/platform_plan9_test.x
module net

function supports_unix_socket() -> boolean {
    return false
}
