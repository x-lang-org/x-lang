// Binary-trees benchmark (Computer Language Benchmarks Game).
// Same depths and output as tests/benchmarks_game/binary-trees.toml.

enum Tree {
    Leaf
    Node(Tree, Tree)
}

function bottom_up_tree(depth: integer) -> Tree {
    if depth > 0 {
        Node(bottom_up_tree(depth - 1), bottom_up_tree(depth - 1))
    } else {
        Leaf
    }
}

function item_check(tree: Tree) -> integer {
    when tree is {
        Node(left, right) => 1 + item_check(left) + item_check(right)
        Leaf => 1
    }
}

function power_of_two(p: integer) -> integer {
    let mutable res = 1
    let mutable i = 0
    while i < p {
        res = res * 2
        i = i + 1
    }
    res
}

function main() -> integer {
    let min_depth = 4
    let max_depth = 10
    let stretch_depth = max_depth + 1

    let stretch_tree = bottom_up_tree(stretch_depth)
    println("stretch tree of depth " + stretch_depth + " check: " + item_check(stretch_tree))

    let long_lived_tree = bottom_up_tree(max_depth)

    let mutable depth = min_depth
    while depth <= max_depth {
        let iterations = power_of_two(max_depth - depth + min_depth)
        let mutable check = 0
        let mutable i = 0
        while i < iterations {
            let t = bottom_up_tree(depth)
            check = check + item_check(t)
            i = i + 1
        }
        println(iterations + " trees of depth " + depth + " check: " + check)
        depth = depth + 2
    }

    println("long lived tree of depth " + max_depth + " check: " + item_check(long_lived_tree))
    0
}
