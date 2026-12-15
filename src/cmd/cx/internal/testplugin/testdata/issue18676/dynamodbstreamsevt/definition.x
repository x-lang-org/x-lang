// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module dynamodbstreamsevt

import encoding.json

let mutable foo: json::RawMessage

export struct Event {
}

export function (mutable e: &Event).dummy() {
}
