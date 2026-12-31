// Selfhost acceptance fixture: allocation / reclamation pressure across all
// four pure-X GC implementations and the C23 runtime collector.
//
// Optional command-line argument 1 selects the workload size (default
// "small"); "large" scales every loop tenfold.  The program prints
// allocation-heavy results and the GC cycle count observed by the host
// runtime; the harness only requires stdout equality across GC modes and
// that memory does not grow without bound.

choice Node {
    leaf(value: integer),
    branch(left: Node, right: Node),
}

record Boxed {
    tag: integer,
    payload: string,
    items: [integer],
}

function make_tree(depth: integer, seed: integer) -> Node {
    if depth == 0 then {
        return Node.leaf(value: seed)
    }
    return Node.branch(
        left: make_tree(depth - 1, seed + 1),
        right: make_tree(depth - 1, seed + 2),
    )
}

function tree_sum(node: Node) -> integer {
    when node is {
        Node.leaf(value: v) => { return v }
        Node.branch(left: left, right: right) => {
            return tree_sum(left) + tree_sum(right)
        }
    }
}

function churn_strings(rounds: integer) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < rounds {
        let mutable builder = new_string_builder()
        let mutable j = 0
        while j < 8 {
            builder.append("chunk-")
            builder.append_integer(i * 31 + j)
            builder.append_char(',')
            j += 1
        }
        let text = builder.to_string()
        total += text.length()
        i += 1
    }
    return total
}

function churn_records(rounds: integer) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < rounds {
        let items: [integer] = [i, i + 1, i + 2, i + 3]
        let boxed = Boxed(tag: i, payload: "item-" + string(i), items: items)
        total += boxed.tag + boxed.payload.length() + boxed.items.length()
        i += 1
    }
    return total
}

function churn_maps(rounds: integer) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < rounds {
        let mutable counts: {integer: integer} = {}
        let mutable j = 0
        while j < 16 {
            let key = (i * 17 + j) % 11
            if key in counts then {
                counts[key] = counts[key] + 1
            } else {
                counts[key] = 1
            }
            j += 1
        }
        total += counts.keys().length()
        i += 1
    }
    return total
}

function main() {
    let scale = argument_integer(1, 1)
    let mutable factor = scale
    if factor < 1 then {
        factor = 1
    }
    let mutable subtree_sum = 0
    let mutable i = 0
    while i < 8 * factor {
        let tree = make_tree(12, i)
        subtree_sum += tree_sum(tree)
        i += 1
    }
    print("trees=" + string(subtree_sum))
    print("strings=" + string(churn_strings(300 * factor)))
    print("records=" + string(churn_records(2000 * factor)))
    print("maps=" + string(churn_maps(60 * factor)))
}
