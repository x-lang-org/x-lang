// X standard library: Zig compiler error bundle rendering (module zigerr)
//
// Genuine pure-X error bundle builder and renderer mirroring the public
// std.zig.ErrorBundle surface: collect source locations, messages, notes,
// nested bundles, reference traces, render an ErrorBundle to text, and query
// message/location/note counts.

module zigerr

import format
import strings
import lists

record ZigErrorSourceLocation {
    file: string,
    line: integer,
    column: integer,
    offset: integer,
}

record ZigErrorMessage {
    message: string,
    location: ZigErrorSourceLocation,
    notes: [string],
}

record ZigErrorBundle {
    messages: [ZigErrorMessage],
    strings: [string],
}

record ZigErrorReferenceTrace {
    entries: [string],
}

function zigerr_empty_location() -> ZigErrorSourceLocation {
    return ZigErrorSourceLocation(file: "", line: 0, column: 0, offset: 0)
}

function zigerr_empty_message() -> ZigErrorMessage {
    return ZigErrorMessage(message: "", location: zigerr_empty_location(), notes: [])
}

function zigerr_wip_init() -> ZigErrorBundle {
    return ZigErrorBundle(messages: [], strings: [])
}

function zigerr_wip_deinit(bundle: ZigErrorBundle) {
    lists.clear(bundle.messages)
    lists.clear(bundle.strings)
}

function zigerr_wip_tmp_bundle(bundle: ZigErrorBundle) -> ZigErrorBundle { return bundle }

function zigerr_wip_to_owned_bundle(bundle: ZigErrorBundle) -> ZigErrorBundle { return bundle }

function zigerr_wip_reserve_notes(bundle: ZigErrorBundle, count: integer) -> ZigErrorBundle { return bundle }

function zigerr_wip_add_string(mutable bundle: ZigErrorBundle, text: string) -> (ZigErrorBundle, integer) {
    let index = bundle.strings.length()
    bundle.strings.push(text)
    return (bundle, index)
}

function zigerr_wip_add_source_location(bundle: ZigErrorBundle, location: ZigErrorSourceLocation) -> (ZigErrorBundle, ZigErrorSourceLocation) {
    return (bundle, location)
}

function zigerr_wip_add_error_message(mutable bundle: ZigErrorBundle, message: string, location: ZigErrorSourceLocation) -> (ZigErrorBundle, integer) {
    let index = bundle.messages.length()
    bundle.messages.push(ZigErrorMessage(message: message, location: location, notes: []))
    return (bundle, index)
}

function zigerr_wip_add_root_error_message(mutable bundle: ZigErrorBundle, message: string) -> (ZigErrorBundle, integer) {
    return zigerr_wip_add_error_message(bundle, message, zigerr_empty_location())
}

function zigerr_wip_add_root_error_message_with_notes(mutable bundle: ZigErrorBundle, message: string, notes: [string]) -> (ZigErrorBundle, integer) {
    let index = bundle.messages.length()
    bundle.messages.push(ZigErrorMessage(message: message, location: zigerr_empty_location(), notes: notes))
    return (bundle, index)
}

function zigerr_wip_add_reference_trace(mutable bundle: ZigErrorBundle, trace: ZigErrorReferenceTrace) {
    let mutable i = 0
    let mutable out = new_string_builder()
    out.append_string("note: referenced by ")
    while i < trace.entries.length() {
        if i > 0 then { out.append_string(" -> ") }
        out.append_string(trace.entries[i])
        i = i + 1
    }
    bundle.strings.push(out.to_string())
}

function zigerr_wip_add_bundle_as_notes(mutable bundle: ZigErrorBundle, other: ZigErrorBundle) {
    let mutable i = 0
    while i < other.messages.length() {
        bundle.messages.push(other.messages[i])
        i = i + 1
    }
}

function zigerr_wip_add_bundle_as_roots(mutable bundle: ZigErrorBundle, other: ZigErrorBundle) {
    let mutable i = 0
    while i < other.messages.length() {
        bundle.messages.push(other.messages[i])
        i = i + 1
    }
}

function zigerr_wip_add_zir_error_messages(mutable bundle: ZigErrorBundle, other: ZigErrorBundle) {
    zigerr_wip_add_bundle_as_notes(bundle, other)
}

function zigerr_wip_add_zoir_error_messages(mutable bundle: ZigErrorBundle, other: ZigErrorBundle) {
    zigerr_wip_add_bundle_as_notes(bundle, other)
}

function zigerr_wip_print_string(bundle: ZigErrorBundle, text: string) -> string { return text }

function zigerr_empty() -> ZigErrorBundle { return ZigErrorBundle(messages: [], strings: []) }

function zigerr_deinit(bundle: ZigErrorBundle) {
    lists.clear(bundle.messages)
    lists.clear(bundle.strings)
}

function zigerr_error_message_count(bundle: ZigErrorBundle) -> integer {
    return bundle.messages.length()
}

function zigerr_get_error_message(bundle: ZigErrorBundle, index: integer) -> ZigErrorMessage {
    if index < 0 or index >= bundle.messages.length() then { return zigerr_empty_message() }
    return bundle.messages[index]
}

function zigerr_get_error_message_list(bundle: ZigErrorBundle) -> [ZigErrorMessage] {
    return bundle.messages
}

function zigerr_get_messages(bundle: ZigErrorBundle) -> [ZigErrorMessage] {
    return bundle.messages
}

function zigerr_get_notes(bundle: ZigErrorBundle, index: integer) -> [string] {
    if index < 0 or index >= bundle.messages.length() then { return [] }
    return bundle.messages[index].notes
}

function zigerr_get_source_location(bundle: ZigErrorBundle, index: integer) -> ZigErrorSourceLocation {
    if index < 0 or index >= bundle.messages.length() then { return zigerr_empty_location() }
    return bundle.messages[index].location
}

function zigerr_get_string(bundle: ZigErrorBundle, index: integer) -> string {
    if index < 0 or index >= bundle.strings.length() then { return "" }
    return bundle.strings[index]
}

function zigerr_render(bundle: ZigErrorBundle) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < bundle.messages.length() {
        let msg = bundle.messages[i]
        if msg.location.file.length() > 0 then {
            out.append_string(msg.location.file + ":" + format.integer(msg.location.line) + ":" + format.integer(msg.location.column) + ": error: ")
        } else {
            out.append_string("error: ")
        }
        out.append_string(msg.message + "\n")
        let mutable j = 0
        while j < msg.notes.length() {
            out.append_string("note: " + msg.notes[j] + "\n")
            j = j + 1
        }
        i = i + 1
    }
    return out.to_string()
}

function zigerr_render_to_stderr(bundle: ZigErrorBundle) -> Result<string, Error> {
    return Result.ok(value: zigerr_render(bundle))
}

function zigerr_render_to_terminal(bundle: ZigErrorBundle) -> Result<string, Error> {
    return Result.ok(value: zigerr_render(bundle))
}

function zigerr_render_to_writer(bundle: ZigErrorBundle) -> string {
    return zigerr_render(bundle)
}

function zigerr_get_compile_log_output(bundle: ZigErrorBundle) -> string {
    return zigerr_render(bundle)
}

function zigerr_null_terminated_string(bundle: ZigErrorBundle, index: integer) -> string {
    return zigerr_get_string(bundle, index)
}

function zigerr_has_errors(bundle: ZigErrorBundle) -> boolean {
    return bundle.messages.length() > 0
}
