// X standard library: Zig-style progress reporting primitives (module zigprogress)
//
// Pure-X progress node state, IPC slot identifiers, status/terminal enums,
// ANSI escape-code cleanup, and packet size constants matching std.Progress.

module zigprogress

import format
import strings

choice ZigProgressStatus {
    working,
    success,
    failure,
    failure_working,
}

choice ZigProgressTerminalMode {
    off,
    ansi_escape_codes,
    windows_api,
}

record ZigProgressNodeIndex {
    value: integer,
}

record ZigProgressOptionalIndex {
    present: boolean,
    value: integer,
}

record ZigProgressNode {
    index: integer,
    completed: integer,
    estimated: integer,
    name: string,
    ipc_file: integer,
    ipc_index: integer,
    status: string,
}

record ZigProgressOptions {
    terminal_mode: string,
    buffer: string,
    disable_sigpipe: boolean,
}

record ZigProgressIpc {
    generation: integer,
    index: integer,
    slot: string,
}

record ZigProgressSlot {
    state: string,
    data: string,
}

record ZigProgressIpcGeneration {
    value: integer,
}

record ZigProgressIpcIndex {
    value: integer,
}

record ZigProgressWindowsApi {
    code_page: integer,
}

record ZigProgressStartFailure {
    message: string,
}

record ZigProgressParentFileError {
    message: string,
}

constant ZIGPROGRESS_MAX_NAME_LEN = 120
constant ZIGPROGRESS_MAX_PACKET_LEN = 16384

function zigprogress_node_none() -> ZigProgressNode {
    return ZigProgressNode(index: 255, completed: 0, estimated: 0, name: "", ipc_file: 0, ipc_index: 0, status: "working")
}

function zigprogress_node_index_to_optional(index: ZigProgressNodeIndex) -> ZigProgressOptionalIndex {
    return ZigProgressOptionalIndex(present: true, value: index.value)
}

function zigprogress_node_optional_index_unwrap(index: ZigProgressOptionalIndex) -> Option<integer> {
    if not index.present then { return Option.none }
    return Option.some(value: index.value)
}

function zigprogress_node_max_name_len() -> integer { return 120 }

function zigprogress_node_set_ipc_file(node: ZigProgressNode, file: integer) -> ZigProgressNode {
    return ZigProgressNode(index: node.index, completed: node.completed, estimated: node.estimated, name: node.name,
        ipc_file: file, ipc_index: node.ipc_index, status: node.status)
}

function zigprogress_node_set_ipc_index(node: ZigProgressNode, index: integer) -> ZigProgressNode {
    return ZigProgressNode(index: node.index, completed: node.completed, estimated: node.estimated, name: node.name,
        ipc_file: node.ipc_file, ipc_index: index, status: node.status)
}

function zigprogress_node_take_ipc_index(node: ZigProgressNode) -> (ZigProgressNode, integer) {
    let cleared = ZigProgressNode(index: node.index, completed: node.completed, estimated: node.estimated, name: node.name,
        ipc_file: node.ipc_file, ipc_index: 0, status: node.status)
    return (cleared, node.ipc_index)
}

function zigprogress_clear_written_with_escape_codes(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let n = text.length()
    while i < n {
        let code = text[i] as integer
        if code == 27 and i + 1 < n and (text[i + 1] as integer) == 91 then {
            let mutable j = i + 2
            while j < n {
                let c = text[j] as integer
                if c >= 64 and c <= 126 then {
                    j = j + 1
                    break
                }
                j = j + 1
            }
            i = j
        } else if code == 13 then {
            out.append_char(10 as character)
            i = i + 1
        } else {
            out.append_char(text[i])
            i = i + 1
        }
    }
    return out.to_string()
}

function zigprogress_have_ipc() -> boolean { return true }
function zigprogress_max_packet_len() -> integer { return 16384 }

function zigprogress_set_status(node: ZigProgressNode, status: string) -> ZigProgressNode {
    return ZigProgressNode(index: node.index, completed: node.completed, estimated: node.estimated, name: node.name,
        ipc_file: node.ipc_file, ipc_index: node.ipc_index, status: status)
}

function zigprogress_start(name: string, estimated: integer) -> ZigProgressNode {
    return ZigProgressNode(index: 0, completed: 0, estimated: estimated, name: name, ipc_file: 0, ipc_index: 0, status: "working")
}

function zigprogress_status_name(status: ZigProgressStatus) -> string {
    when status is {
        ZigProgressStatus.working => { return "working" }
        ZigProgressStatus.success => { return "success" }
        ZigProgressStatus.failure => { return "failure" }
        ZigProgressStatus.failure_working => { return "failure_working" }
    }
}
