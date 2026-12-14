// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47676.x
module main

function main() {
    let d = diff([], function(_: integer) -> string {
        return "foo"
    })
    d()
}

function diff<T>(previous: [T], unique_key: (T) -> string) -> () -> unit {
    return function() {
        let new_json = ({string: T})::new()
        for prev in previous {
            new_json.remove(unique_key(prev))
        }
    }
}
