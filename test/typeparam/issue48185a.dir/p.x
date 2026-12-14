// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48185a.dir/p.x
module p

export struct MarshalOptions {
    export marshalers: &Marshalers,
}

export struct Encoder {}

export alias Marshalers = Marshalers_inner<MarshalOptions, Encoder>

struct Marshalers_inner<Options, Coder> {}

export function marshal_func_v1<T>(fn: (T) -> ([byte], Error)) -> &Marshalers {
    return &Marshalers {}
}
