// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30908.dir/b.x
module b

import io.ioutil
import "./a"

export let mutable g: integer

// An inlinable function. To trigger the bug in question this needs
// to be inlined here within the package and also inlined into some
// other package that imports it.
export function read_values(data: [byte]) -> ({string: any}, Error) {
    let mutable vals: {string: any} = nil
    let mutable err: Error = nil
    err = a::unmarshal(data, &vals)
    if vals.length() == 0 {
        vals = ({string: any})::new()
    }
    return (vals, err)
}

// A local call to the function above, which triggers the "move to heap"
// of the output param.
export function call_read_values(filename: string) -> ({string: any}, Error) {
    defer function() {
        g += 1
    }()
    let (data, err) = ioutil::read_file(filename)
    if err != nil {
        return (({string: any})::new(), err)
    }
    return read_values(data)
}
