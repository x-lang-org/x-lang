import testing
import zigzoir

function main() {
    let error_value = ZigZoirCompileError(notes: ["first", "second"])
    let notes = zigzoir.compile_error_get_notes(error_value)
    testing.equal(notes.length(), 2)
    testing.equal(notes[0], "first")
    testing.equal(notes[1], "second")
    testing.equal(error_value.notes.length(), 2)
    let index = ZigZoirNodeIndex(value: 42)
    testing.equal(zigzoir.node_index_get(index), 42)
    testing.equal(zigzoir.node_index_get_ast_node(index), 42)
    testing.equal(index.value, 42)
    let range = ZigZoirRange(start: 3, end: 9)
    testing.equal(range.start, 3)
    testing.equal(range.end, 9)
    testing.equal(zigzoir.range_at(range, -5), 3)
    testing.equal(zigzoir.range_at(range, 0), 3)
    testing.equal(zigzoir.range_at(range, 1), 9)
    testing.equal(zigzoir.range_at(range, 100), 9)
    testing.equal(zigzoir.null_terminated_string_get("hello"), "hello")
    testing.equal(zigzoir.null_terminated_string_get(""), "")
    testing.is_true(zigzoir.has_compile_errors(true))
    testing.is_false(zigzoir.has_compile_errors(false))
    zigzoir.deinit()
    print("verify_zigzoir ok")
}
