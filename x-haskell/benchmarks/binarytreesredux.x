// binary-trees-redux -- The Computer Language Benchmarks Game
//
// The official redux variant (a GCBench adaptation) builds the same
// trees as binary-trees but is run with a heap limited to 8KB more than
// needed, so its printed output is identical to binary-trees.  To make
// this a genuinely different construction strategy rather than a copy,
// every tree here is built bottom-up with an explicit post-order stack
// (children are allocated before their parents) instead of recursion.

enum Tree {
    Leaf(integer)
    Node(integer, Tree, Tree)
}

function make_tree(root: integer, depth: integer) -> Tree {
    let cap: integer = 128
    let vals: [integer] = array_filled_int(cap, 0)
    let deps: [integer] = array_filled_int(cap, 0)
    let states: [integer] = array_filled_int(cap, 0)
    let nodes: [Tree] = []
    let mutable i: integer = 0
    while i < cap {
        push(nodes, Tree.Leaf(0))
        i += 1
    }

    let mutable top: integer = 1
    vals[0] = root
    deps[0] = depth
    states[0] = 0
    let mutable nt: integer = 0
    while top > 0 {
        let idx: integer = top - 1
        if deps[idx] == 0 {
            top -= 1
            nodes[nt] = Tree.Leaf(vals[idx])
            nt += 1
        } else if states[idx] == 0 {
            states[idx] = 1
            vals[top] = vals[idx] * 2 - 1
            deps[top] = deps[idx] - 1
            states[top] = 0
            top += 1
        } else if states[idx] == 1 {
            states[idx] = 2
            vals[top] = vals[idx] * 2
            deps[top] = deps[idx] - 1
            states[top] = 0
            top += 1
        } else {
            let right: Tree = nodes[nt - 1]
            let left: Tree = nodes[nt - 2]
            top -= 1
            nt -= 2
            nodes[nt] = Tree.Node(vals[idx], left, right)
            nt += 1
        }
    }
    nodes[0]
}

function check_tree(t: Tree) -> integer {
    when t is {
        Tree.Leaf(v) => v
        Tree.Node(v, l, r) => v + check_tree(l) - check_tree(r)
    }
}

function power2(n: integer) -> integer {
    let mutable r: integer = 1
    let mutable i: integer = 0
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
    let trees: integer = power2(mmd - depth)
    let mutable cs: integer = 0
    let mutable k: integer = 1
    while k <= trees {
        cs += check_tree(make_tree(k, depth))
        cs += check_tree(make_tree(0 - k, depth))
        k += 1
    }
    println(trees * 2 + "\t trees of depth " + depth + "\t check: " + cs)
    depth += 2
}

println("long lived tree of depth " + max_depth + "\t check: " + check_tree(long_lived))
