// compile -p=p
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47929.x
module v4

let mutable sink: any

//x:noinline
export function do(mutable result: any, body: any) {
    sink = &result
}

export function data_action(mutable result: DataActionResponse, body: DataActionRequest) {
    do(&result, body)
}

export struct DataActionRequest {
    export action: &any,
}

export struct DataActionResponse {
    export validation_errors: &ValidationError,
}

export struct ValidationError {}
