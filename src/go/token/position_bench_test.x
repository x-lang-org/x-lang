// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/position_bench_test.go
module token_test

import go.build
import go.token
import math.rand.v2 as rand
import os
import path.filepath
import testing

export function benchmark_search_ints(mutable b: &testing::B) {
    let mutable data = ([integer])::with_length(10000)
    {
        let mutable i = 0
        while i < 10000 {
            data[i] = i
            i += 1
        }
    }
    const X = 8
    {
        let r = token::search_ints(data, X)
        if r != X {
            b.errorf("got index = %d; want %d", r, X)
        }
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            token::search_ints(data, X)
            i += 1
        }
    }
}

export function benchmark_file_set_position(mutable b: &testing::B) {
    let mutable rng = rand::new(rand::new_pcg(rand::uint64_val(), rand::uint64_val()))
    let mutable net_http_fset = token::new_file_set()
    let (pkg, err) = build::default.import("net/http", "", 0)
    if err != nil {
        b.fatal(err)
    }
    for filename in pkg.go_files {
        filename = filepath::join(pkg.dir, filename)
        let (fi, err) = os::stat(filename)
        if err != nil {
            b.fatal(err)
        }
        net_http_fset.add_file(filename, -1, fi.size() as integer)
    }
    b.run("random", function(mutable b: &testing::B) {
        let base = net_http_fset.base()
        while b.loop() {
            let pos = rng.int_n(base) as token::Pos
            _ = net_http_fset.position(pos)
        }
    })
    b.run("file", function(mutable b: &testing::B) {
        let mutable file: &token::File = nil
        for _range_k in net_http_fset.iterate {
            file = _range_k
            break
        }
        let base = file.base()
        let size = file.size()
        while b.loop() {
            _ = net_http_fset.position((base + rng.int_n(size)) as token::Pos)
        }
    })
    b.run("manyfiles", function(mutable b: &testing::B) {
        let mutable fset = token::new_file_set()
        for _ in 0..<25000 {
            fset.add_file("", -1, 10000)
        }
        let base = fset.base()
        while b.loop() {
            let pos = rng.int_n(base) as token::Pos
            _ = fset.position(pos)
        }
    })
}

export function benchmark_file_set_add_existing_files(mutable b: &testing::B) {
    let rng = rand::new(rand::new_pcg(rand::uint64_val(), rand::uint64_val()))
    let mutable fset = token::new_file_set()
    let mutable files: [&token::File] = nil
    for _ in 0..<25000 {
        files = files.appending(fset.add_file("", -1, 10000))
    }
    token::shuffle(rng, files)
    let choose = function(n: integer) -> [&token::File] {
        let mutable res = ([&token::File])::with_length(n)
        for i in 0..<res.length() {
            res[i] = files[rand::int_n(n)]
        }
        return files[..<n]
    }
    b.run("sequence", function(mutable b: &testing::B) {
        while b.loop() {
            b.stop_timer()
            let mutable fset2 = token::new_file_set()
            fset2.add_existing_files(files[..<10000]...)
            b.start_timer()
            for _ in 0..<1000 {
                fset2.add_existing_files(choose(10)...)
            }
        }
    })
}
