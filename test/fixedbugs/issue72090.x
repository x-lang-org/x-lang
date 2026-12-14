// build
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue72090.x
module main

import iter

type LeafSet = {character: struct {}}

type BranchMap = {character: &Node}

function (mutable bm: BranchMap).find_or_create_branch(r: character) -> &Node {
    {
        let (_, ok) = bm[r]
        if not ok {
            bm[r] = new_node()
        }
    }
    return bm[r]
}

function (bm: BranchMap).all_suffixes() -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        for (r, n) in bm {
            for s in n.all_strings() {
                if not yield((r as string) + s) {
                    return
                }
            }
        }
    }
}

struct Node {
    leaf_set: LeafSet,
    branch_map: BranchMap,
}

function (self_recv: Node).all_suffixes() -> iter::Seq<string> {
    return self_recv.branch_map.all_suffixes()
}

function (self_recv: Node).find_or_create_branch(r: int32) -> &Node {
    return self_recv.branch_map.find_or_create_branch(r)
}

function new_node() -> &Node {
    return &Node { leaf_set: LeafSet::new(), branch_map: BranchMap::new() }
}

function (mutable n: &Node).add(s: [character]) {
    when s.length() is {
        0 => {
            return
        }
        1 => {
            n.leaf_set[s[0]] = struct {}
        }
        _ => {
            n.branch_map.find_or_create_branch(s[0]).add(s[1..])
        }
    }
}

function (mutable n: &Node).add_string(s: string) {
    n.add(s as [character])
}

function (n: &Node).all_strings() -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        for s in n.leaf_set.keys() {
            if not yield(s as string) {
                return
            }
        }
        for (r, n) in n.branch_map {
            for s in n.branch_map.all_suffixes() {
                if not yield((r as string) + s) {
                    return
                }
            }
        }
    }
}

function main() {
    let mutable root = new_node()
    for s in ["foo", "bar", "baz", "a", "b", "c", "hello", "world"] {
        root.add_string(s)
    }
    for s in root.all_strings() {
        println(s)
    }
}
