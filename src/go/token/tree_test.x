// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/token/tree_test.x
module token

import math.rand.v2 as rand
import slices
import testing

// test_tree provides basic coverage of the AVL tree operations.
export function test_tree(mutable t: &testing::T) {
    let seed1 = rand::uint64_val()
    let seed2 = rand::uint64_val()
    t.logf("random seeds: %d, %d", seed1, seed2)
    let mutable rng = rand::new(rand::new_pcg(seed1, seed2))
    let mutable files = ([&File])::with_length(500)
    let mutable base: integer = 0
    for i in 0..<files.length() {
        base += 1
        let size = 1000
        files[i] = &File { base_field: base, size_field: size }
        base += size
    }
    let mutable tr = Tree {}
    {
        let files2 = slices::clone(files)
        shuffle(rng, files2)
        for f in files2 {
            tr.add(f)
        }
    }
    for _ in 0..<100 {
        let i = rng.int_n(files.length())
        let mutable file = files[i]
        if file == nil {
            continue
        }
        files[i] = nil
        let (pn, _) = tr.locate(file.key())
        if (*pn).file != file {
            t.fatalf("locate returned wrong file")
        }
        tr.delete(pn)
    }
    for file in files {
        if file == nil {
            continue
        }
        for pos in (([integer]) { file.base_field, file.base_field + file.size_field / 2, file.base_field + file.size_field }) {
            let (pn, _) = tr.locate(Key { start: pos, end: pos })
            if (*pn).file != file {
                t.fatalf("lookup %s@%d returned wrong file %s", file.name_field, pos, (*pn).file.name_field)
            }
        }
    }
    files = slices::delete_func(files, function(f: &File) -> boolean {
        return f == nil
    })
    if not slices::equal(slices::collect(tr.all()), files) {
        t.fatalf("incorrect tree.all sequence")
    }
}

export function shuffle<T>(mutable rng: &rand::Rand, mutable slice: [&T]) {
    rng.shuffle(slice.length(), function(i: integer, j: integer) {
        (slice[i], slice[j]) = (slice[j], slice[i])
    })
}
