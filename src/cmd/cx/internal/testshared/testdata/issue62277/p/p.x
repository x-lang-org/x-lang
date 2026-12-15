// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

export let s = function() -> [string] {
    return ([string]) { "LD_LIBRARY_PATH" }
}()

export let mutable t: [string]

function init() {
    t = function() -> [string] {
        return ([string]) { "LD_LIBRARY_PATH" }
    }()
}
