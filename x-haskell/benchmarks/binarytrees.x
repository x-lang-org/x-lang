// binarytrees -- The Computer Language Benchmarks Game
// Translated to the X subset supported by the Haskell backend.

enum Tree {
    Leaf(integer)
    Node(integer, Tree, Tree)
}

function make_tree(i: integer, d: integer) -> Tree {
    if d > 0 {
        Tree.Node(i, make_tree(i + i - 1, d - 1), make_tree(i + i, d - 1))
    } else {
        Tree.Leaf(i)
    }
}

function check_tree(t: Tree) -> integer {
    when t is {
        Tree.Leaf(v) => v
        Tree.Node(v, l, r) => v + check_tree(l) - check_tree(r)
    }
}

function power2(n: integer) -> integer {
    let mutable r = 1
    let mutable i = 0
    while i < n {
        r = r * 2
        i += 1
    }
    r
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 21 }
let min_depth: integer = 4
let max_depth: integer = if n > min_depth + 2 { n } else { min_depth + 2 }
let stretch_depth: integer = max_depth + 1

println("stretch tree of depth " + stretch_depth + "\t check: " + check_tree(make_tree(0, stretch_depth)))

let long_lived: Tree = make_tree(0, max_depth)
let mmd: integer = max_depth + min_depth

let mutable depth: integer = min_depth
while depth < stretch_depth {
    let i: integer = power2(mmd - depth)
    let mutable cs: integer = 0
    let mutable k: integer = 1
    while k <= i {
        cs += check_tree(make_tree(k, depth))
        cs += check_tree(make_tree(0 - k, depth))
        k += 1
    }
    println(i * 2 + "\t trees of depth " + depth + "\t check: " + cs)
    depth += 2
}

println("long lived tree of depth " + max_depth + "\t check: " + check_tree(long_lived))
