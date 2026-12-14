// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20014.dir/main.x
module main

import sort
import strings
import "issue20014.dir/a"

function main() {
    same_package()
    cross_package()
    let mutable fields: [string] = nil
    for line in strings::split(field_track_info, "\n") {
        if line != "" {
            fields = fields.appending(strings::split(line, "\t")[0])
        }
    }
    sort::strings(fields)
    for field in fields {
        println(field)
    }
}

export struct T {
    export x: integer,
    export y: integer,
    export z: integer,
}

export function (t: &T).get_x() -> integer {
    return t.x
}

export function (t: &T).get_y() -> integer {
    return t.y
}

export function (t: &T).get_z() -> integer {
    return t.z
}

function same_package() {
    let mutable t = T {}
    println(t.get_x())
    println(t.get_z())
}

function cross_package() {
    let t: a::T = any::zero()
    println(t.get_x())
    println(t.get_z())
}

// This global variable is set by the linker using the -k option.
let mutable field_track_info: string
