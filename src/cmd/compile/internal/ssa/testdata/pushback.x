module main

export struct Node {
    export circular: boolean,
}

export struct ExtNode<V> {
    v: V,
    export Node,
}

export struct List<V> {
    root: &ExtNode<V>,
    len: integer,
}

export function (mutable list: &List<V>).push_back(mutable arg: V) {
    if list.len == 0 {
        list.root = &ExtNode<V> { v: arg }
        list.root.circular = true
        list.len += 1
        return
    }
    list.len += 1
}

function main() {
    let mutable v: List<integer> = List<integer> {}
    v.push_back(1)
}
