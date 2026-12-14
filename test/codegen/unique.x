// asmcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/unique.x
module codegen

import unique

export function bytes_to_handle(b: [byte]) -> unique::Handle<string> {
    return unique::make(b as string)
}

export struct Pair {
    export s1: string,
    export s2: string,
}

export function bytes_pair_to_handle(b1: [byte], b2: [byte]) -> unique::Handle<Pair> {
    return unique::make(Pair { s1: b1 as string, s2: b2 as string })
}
