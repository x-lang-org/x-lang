// X standard library: lightweight progress tree nodes (module progressx)
//
// In-memory progress node tracking with a name, completed item count and
// estimated total, matching the state operations of std.Progress.Node.
// Rendering to a terminal is left to callers; these nodes expose the
// bookkeeping used by progress displays and tests.

module progressx

record ProgressNode {
    name: string,
    completed: integer,
    estimated_total: integer,
    started: boolean,
    ended: boolean,
}

function progressx_node(name: string, estimated_total: integer = 0) -> ProgressNode {
    return ProgressNode(name: name, completed: 0, estimated_total: estimated_total, started: false, ended: false)
}

function progressx_start(mutable node: ProgressNode) {
    node.started = true
}

function progressx_end(mutable node: ProgressNode) {
    node.ended = true
}

function progressx_start_fmt(name: string, estimated_total: integer) -> ProgressNode {
    return progressx_node(name, estimated_total)
}

function progressx_complete_one(mutable node: ProgressNode) {
    node.completed += 1
}

function progressx_get_name(node: ProgressNode) -> string {
    return node.name
}

function progressx_set_name(mutable node: ProgressNode, name: string) {
    node.name = name
}

function progressx_set_completed_items(mutable node: ProgressNode, count: integer) {
    node.completed = count
}

function progressx_set_estimated_total_items(mutable node: ProgressNode, count: integer) {
    node.estimated_total = count
}

function progressx_increase_estimated_total_items(mutable node: ProgressNode, count: integer) {
    node.estimated_total += count
}
