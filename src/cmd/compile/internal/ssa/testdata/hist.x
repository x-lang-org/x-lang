// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This is the input program for an end-to-end test of the DWARF produced
// by the compiler. It is compiled with various flags, then the resulting
// binary is "debugged" under the control of a harness.  Because the compile+debug
// step is time-consuming, the tests for different bugs are all accumulated here
// so that their cost is only the time to "n" through the additional code.

module main

import bufio
import fmt
import io
import os
import strconv
import strings

struct Point {
    x: integer,
    y: integer,
}

struct Line {
    begin: Point,
    end: Point,
}

let mutable zero: integer

let mutable sink: integer

//x:noinline
function tinycall() {
}

function ensure(mutable n: integer, mutable sl: [integer]) -> [integer] {
    while sl.length() <= n {
        sl = sl.appending(0)
    }
    return sl
}

let canned_input: string = "1\n1\n1\n2\n2\n2\n4\n4\n5\n"

function test() {
    let mutable l = Line { begin: Point { x: 1 + zero, y: 2 + zero }, end: Point { x: 3 + zero, y: 4 + zero } }
    tinycall()
    let mutable dx = l.end.x - l.begin.x
    let mutable dy = l.end.y - l.begin.y
    sink = dx + dy
    let mutable hist = ([integer])::with_length(7)
    let mutable reader: io::Reader = strings::new_reader(canned_input)
    if os::args.length() > 1 {
        let mutable err: Error = nil
        (reader, err) = os::open(os::args[1])
        if err != nil {
            fmt::fprintf(os::stderr, "There was an error opening %s: %v\n", os::args[1], err)
            return
        }
    }
    let mutable scanner = bufio::new_scanner(reader)
    while scanner.scan() {
        let mutable s = scanner.text()
        let (mutable i, mutable err_1) = strconv::parse_int(s, 10, 64)
        if err_1 != nil {
            fmt::fprintf(os::stderr, "There was an error: %v\n", err_1)
            return
        }
        hist = ensure((i as integer), hist)
        hist[(i as integer)] += 1
    }
    let mutable t = 0
    let mutable n = 0
    for (i_1, a) in hist {
        if a == 0 {
            continue
        }
        t += i_1 * a
        n += a
        fmt::fprintf(os::stderr, "%d\t%d\t%d\t%d\t%d\n", i_1, a, n, i_1 * a, t)
    }
}

function main() {
    growstack()
    test()
}

let mutable snk: string

//x:noinline
function growstack() {
    snk = fmt::sprintf("%#v,%#v,%#v", 1, true, "cat")
}
