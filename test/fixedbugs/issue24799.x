// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Loads of 8 byte go.strings cannot use DS relocation
// in case the alignment is not a multiple of 4.

// X 0.0.1 — test/fixedbugs/issue24799.x
module main

import fmt

export type Level = string

export const LEVEL_BAD: Level = "badvals"

export const LEVEL_NONE: Level = "No"

export const LEVEL_METADATA: Level = "Metadata"

export const LEVEL_REQUEST: Level = "Request"

export const LEVEL_REQUEST_RESPONSE: Level = "RequestResponse"

function ord_level(l: Level) -> integer {
    when l is {
        LEVEL_METADATA => {
            return 1
        }
        LEVEL_REQUEST => {
            return 2
        }
        LEVEL_REQUEST_RESPONSE => {
            return 3
        }
        _ => {
            return 0
        }
    }
}

//x:noinline
function test(l: Level) {
    if ord_level(l) < ord_level(LEVEL_METADATA) {
        fmt::printf("OK\n")
    }
}

function main() {
    test(LEVEL_METADATA)
}
