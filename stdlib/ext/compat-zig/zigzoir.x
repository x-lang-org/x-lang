// X standard library: Zoir container helper types (module zigzoir)

module zigzoir

record ZigZoirCompileError {
    notes: [string],
}

record ZigZoirNodeIndex {
    value: integer,
}

record ZigZoirRange {
    start: integer,
    end: integer,
}

function zigzoir_compile_error_get_notes(error_value: ZigZoirCompileError) -> [string] {
    return error_value.notes
}
function zigzoir_node_index_get(index: ZigZoirNodeIndex) -> integer { return index.value }
function zigzoir_node_index_get_ast_node(index: ZigZoirNodeIndex) -> integer { return index.value }
function zigzoir_range_at(range: ZigZoirRange, index: integer) -> integer {
    if index < 0 then { return range.start }
    if index == 0 then { return range.start }
    return range.end
}
function zigzoir_null_terminated_string_get(text: string) -> string { return text }
// This module keeps only pure value helpers and record factories; it owns no
// global ZOIR container or allocator state, so teardown has nothing to free.
function zigzoir_deinit() { }
function zigzoir_has_compile_errors(flag: boolean) -> boolean { return flag }
