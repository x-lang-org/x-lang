// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48185b.dir/main.x
module main

import "./a"
import fmt

function main() {
    _ = a::UnmarshalOptions1 { unmarshalers: a::unmarshal_func_v2(function(opts: a::UnmarshalOptions1, dec: &a::Decoder1, val: &any) -> Error {
        return fmt::errorf("error")
    }) }
}
