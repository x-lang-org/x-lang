// Benchmarks Game: binary-trees.
class Node {
    let left: Node
    let right: Node
    let item: integer
}

function make_tree(depth: integer, item: integer) -> Node {
    if depth > 0 {
        return Node(make_tree(depth - 1, item * 2 - 1), make_tree(depth - 1, item * 2), item)
    }
    return Node(null, null, item)
}

function check_tree(node: Node) -> integer {
    if node.left == null {
        return node.item
    }
    return node.item - check_tree(node.left) + check_tree(node.right)
}

let mutable max_depth = 12
if argument_count() > 1 {
    max_depth = atoi(argument(1))
}
let min_depth = 4
let stretch_depth = max_depth + 1
let stretch = make_tree(stretch_depth, 0)
printf("stretch tree of depth %lld\t check: %lld\n", stretch_depth, check_tree(stretch))

let long_lived_tree = make_tree(max_depth, 0)
let mutable depth = min_depth
while depth <= max_depth {
    let mutable iterations = 1
    let mutable shift = max_depth - depth
    while shift > 0 {
        iterations = iterations * 2
        shift -= 1
    }
    let mutable total = 0
    let mutable item = 1
    while item <= iterations {
        total += check_tree(make_tree(depth, item))
        total += check_tree(make_tree(depth, -item))
        item += 1
    }
    printf("%lld\t trees of depth %lld\t check: %lld\n", iterations * 2, depth, total)
    depth += 2
}
printf("long lived tree of depth %lld\t check: %lld\n", max_depth, check_tree(long_lived_tree))
