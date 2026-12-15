// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Generic sort function, tested with two different pointer types.

module mysort

import fmt

export interface LessConstraint<T> {
    function less(T) -> boolean
}

//x:noinline
export function sort<T: LessConstraint<T>>(mutable x: [T]) {
    let mutable n = x.length()
    {
        let mutable i = 1
        while i < n {
            {
                let mutable j = i
                while (j > 0) and x[j].less(x[j - 1]) {
                    (x[j], x[j - 1]) = (x[j - 1], x[j])
                    j -= 1
                }
            }
            i += 1
        }
    }
}

export struct MyInt {
    export value: integer,
}

export function (mutable a: &MyInt).less(mutable b: &MyInt) -> boolean {
    return a.value < b.value
}

//x:noinline
export function f() {
    let mutable sl1 = ([&MyInt]) { &MyInt { value: 4 }, &MyInt { value: 3 }, &MyInt { value: 8 }, &MyInt { value: 7 } }
    sort(sl1)
    fmt::printf("%v %v %v %v\n", sl1[0], sl1[1], sl1[2], sl1[3])
}
