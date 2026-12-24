import testing
import zigprogress

function main() {
    let node = zigprogress.start("build", 10)
    testing.equal(node.name, "build")
    let (cleared, ipc_index) = zigprogress.node_take_ipc_index(node)
    testing.equal(ipc_index, 0)
    testing.equal(zigprogress.node_max_name_len(), 120)
    testing.equal(zigprogress.max_packet_len(), 16384)
    testing.is_true(zigprogress.have_ipc())
    let esc = "a\x1b[31mb\x1b[0m"
    testing.equal(zigprogress.clear_written_with_escape_codes(esc), "ab")
    let st = zigprogress.set_status(node, "success")
    testing.equal(st.status, "success")
    testing.is_false(zigprogress.node_none().name.length() > 0)
    print("zigprogress ok")
}
