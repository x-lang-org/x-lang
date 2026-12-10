class S {
    public let mutable nodes: [integer]
    public let mutable node_count: integer
    public new() {
        this.nodes = [] as [integer]
        this.node_count = 0
    }
}
external "c" function x_list_set_int_unchecked(l: [integer], i: integer, v: integer) -> unit
function new_node(state: S, kind: integer) -> integer {
    let idx = state.node_count
    let b = idx * 3
    unsafe { x_list_set_int_unchecked(state.nodes, b, kind) }
    state.node_count = idx + 1
    idx
}
function main() {
    let s = S()
    s.nodes = array_filled_int(12, 0)
    let r = new_node(s, 3)
    println(r)
    println(s.node_count)
    println(s.nodes[0])
}
