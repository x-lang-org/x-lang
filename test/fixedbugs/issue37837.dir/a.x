// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue37837.dir/a.x
module a

export function f(i: any) -> integer {
    when i is {
        nil => {
            return 0
        }
        integer => {
            return 1
        }
        float => {
            return 2
        }
        _ => {
            return 3
        }
    }
}

export function g(i: any) -> any {
    {
        let mutable i = i
        when i is {
            nil as i => {
                return &i
            }
            integer as i => {
                return &i
            }
            float as i => {
                return &i
            }
            string | [byte] as i => {
                return &i
            }
            _ => {
                return &i
            }
        }
    }
}
