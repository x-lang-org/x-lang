// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os

function main() {
    let (mutable ss, mutable sa) = shared(23)
    let (mutable ps, mutable pa) = private_(23)
    let (mutable es, mutable ea) = experiment(23)
    fmt::printf("shared s, a; private, s, a; experiment s, a = %d, %d;  %d, %d;  %d, %d\n", ss, sa, ps, pa, es, ea)
    if (((ss != ps) or (ss != es)) or (ea != pa)) or (sa == pa) {
        os::exit(11)
    } else {
        fmt::println("PASS")
    }
}

function experiment(mutable x: integer) -> (integer, integer) {
    let mutable sum = 0
    let mutable is__1: [&integer] = nil
    {
        let mutable i = x
        while i != 1 {
            {
                let mutable j = 0
                while j < 10 {
                    if i == j {
                        j += 1
                        continue
                    }
                    sum += 1
                    j += 1
                }
            }
            i = (i * 3) + 1
            if (i & 1) == 0 {
                is__1 = is__1.appending(&i)
                while (i & 2) == 0 {
                    i = i >> 1
                }
            } else {
                i = i + i
            }
            i = i / 2
        }
    }
    let mutable asum = 0
    for pi in is__1 {
        asum += *pi
    }
    return (sum, asum)
}

function private_(mutable x: integer) -> (integer, integer) {
    let mutable sum = 0
    let mutable is__1: [&integer] = nil
    let mutable i = x
    while i != 1 {
        let mutable i_1 = i
        {
            let mutable j = 0
            while j < 10 {
                if i_1 == j {
                    i = i_1
                    j += 1
                    continue
                }
                sum += 1
                j += 1
            }
        }
        i_1 = (i_1 * 3) + 1
        if (i_1 & 1) == 0 {
            is__1 = is__1.appending(&i_1)
            while (i_1 & 2) == 0 {
                i_1 = i_1 >> 1
            }
        } else {
            i_1 = i_1 + i_1
        }
        i = i_1
        i = i / 2
    }
    let mutable asum = 0
    for pi in is__1 {
        asum += *pi
    }
    return (sum, asum)
}

function shared(mutable x: integer) -> (integer, integer) {
    let mutable sum = 0
    let mutable is__1: [&integer] = nil
    let mutable i = x
    while i != 1 {
        {
            let mutable j = 0
            while j < 10 {
                if i == j {
                    j += 1
                    continue
                }
                sum += 1
                j += 1
            }
        }
        i = (i * 3) + 1
        if (i & 1) == 0 {
            is__1 = is__1.appending(&i)
            while (i & 2) == 0 {
                i = i >> 1
            }
        } else {
            i = i + i
        }
        i = i / 2
    }
    let mutable asum = 0
    for pi in is__1 {
        asum += *pi
    }
    return (sum, asum)
}
