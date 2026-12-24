// CLBG benchmark: binary-trees (X language)

choice Tree {
    empty,
    node(left: Tree, right: Tree),
}

function make_tree(depth: integer) -> Tree {
    if depth == 0 then {
        return Tree.node(left: Tree.empty, right: Tree.empty)
    }
    return Tree.node(left: make_tree(depth - 1), right: make_tree(depth - 1))
}

function check_tree(t: Tree) -> integer {
    when t is {
        Tree.empty => { return 0 }
        Tree.node(left: l, right: r) => {
            return 1 + check_tree(l) + check_tree(r)
        }
    }
}

function main() {
    let n = argument_integer(1, 18)
    let min_depth = 4
    let mutable max_depth = n
    if min_depth + 2 > n then {
        max_depth = min_depth + 2
    }
    let stretch_depth = max_depth + 1
    let stretch = make_tree(stretch_depth)
    print("stretch tree of depth {stretch_depth}\t check: {check_tree(stretch)}")
    let long_lived = make_tree(max_depth)

    let mutable depth = min_depth
    while depth <= max_depth {
        let iterations = 1 << (max_depth - depth + min_depth)
        let mutable check = 0
        let mutable i = 1
        while i <= iterations {
            let temp = make_tree(depth)
            check += check_tree(temp)
            i += 1
        }
        print("{iterations}\t trees of depth {depth}\t check: {check}")
        depth += 2
    }
    print("long lived tree of depth {max_depth}\t check: {check_tree(long_lived)}")
}
