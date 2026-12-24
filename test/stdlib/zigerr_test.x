import testing
import zigerr

function main() {
    let mutable b = zigerr.wip_init()
    let (b2, idx) = zigerr.wip_add_root_error_message(b, "bad thing")
    b = b2
    testing.equal(idx, 0)
    testing.equal(zigerr.error_message_count(b), 1)
    let mutable loc = ZigErrorSourceLocation(file: "main.x", line: 3, column: 5, offset: 12)
    let (b3, m) = zigerr.wip_add_error_message(b, "other", loc)
    b = b3
    testing.equal(zigerr.error_message_count(b), 2)
    let text = zigerr.render(b)
    testing.is_true(text.length() > 0)
    testing.is_true(zigerr.has_errors(b))
    testing.equal(zigerr.get_source_location(b, 1).line, 3)
    print("zigerr ok")
}
