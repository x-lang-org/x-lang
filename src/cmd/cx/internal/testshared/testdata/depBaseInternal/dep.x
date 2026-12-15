// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// depBaseInternal is only imported by depBase.

module depBaseInternal

export let mutable initialized: boolean

function init() {
    initialized = true
}
