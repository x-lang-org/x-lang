// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30908.dir/a.x
module a

import errors
import strings

export let mutable g: any

export function unmarshal(data: [byte], o: any) -> Error {
    g = o
    let (mutable v, ok) = try_as<&{string: any}>(o)
    if not ok {
        return errors::new("eek")
    }
    let mutable vals = ({string: any})::new()
    let s = data as string
    let items = strings::split(s, " ")
    let mutable err: Error = nil
    for item in items {
        vals[item] = s
        if item == "error" {
            err = errors::new("ouch")
        }
    }
    *v = vals
    return err
}
