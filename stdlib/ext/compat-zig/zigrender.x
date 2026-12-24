// X standard library: Zig AST rendering writer (module zigrender)
//
// Pure-X implementation of the std.zig.Ast.Render formatting writer: a byte
// buffer with indent/space stacks, newline handling, and fixup tracking, used
// to render token trees back into source text.

module zigrender

import bytes
import format
import zigast
import lists

record ZigRender {
    data: Bytes,
    indent_stack: [integer],
    space_stack: [integer],
    indent_committing: boolean,
    space_mode: boolean,
    indent_delta: integer,
    newline_count: integer,
    last_space_indent: integer,
}

record ZigRenderFixups {
    entries: [string],
}

record ZigRenderOptions {
    indent_delta: integer,
    indent_committing: boolean,
    space_mode: boolean,
}

function zigrender_init(indent_delta: integer = 4) -> ZigRender {
    return ZigRender(data: bytes.new(64), indent_stack: [], space_stack: [],
        indent_committing: true, space_mode: false, indent_delta: indent_delta,
        newline_count: 0, last_space_indent: 0)
}

function zigrender_deinit(render: ZigRender) {
    bytes.clear(render.data)
    lists.clear(render.indent_stack)
    lists.clear(render.space_stack)
}

function zigrender_write_all(mutable render: ZigRender, text: string) {
    bytes.append_string(render.data, text)
}

function zigrender_write_byte(mutable render: ZigRender, byte_value: integer) {
    bytes.append(render.data, byte_value & 255)
}

function zigrender_print(mutable render: ZigRender, text: string) {
    zigrender_write_all(render, text)
}

function zigrender_insert_newline(mutable render: ZigRender) {
    zigrender_write_byte(render, 10)
    render.newline_count = render.newline_count + 1
    let mutable spaces = 0
    if render.indent_stack.length() > 0 then { spaces = render.indent_stack[render.indent_stack.length() - 1] }
    let mutable i = 0
    while i < spaces {
        zigrender_write_byte(render, 32)
        i = i + 1
    }
    render.last_space_indent = spaces
}

function zigrender_maybe_insert_newline(mutable render: ZigRender) -> boolean {
    let len = bytes.length(render.data)
    if len > 0 then {
        let last = bytes.get(render.data, len - 1)
        when last is {
            Option.some(value: v) => {
                if v == 10 then { zigrender_insert_newline(render); return true }
            }
            Option.none => { }
        }
    }
    return false
}

function zigrender_push_indent(mutable render: ZigRender, amount: integer) {
    let mutable current = 0
    if render.indent_stack.length() > 0 then { current = render.indent_stack[render.indent_stack.length() - 1] }
    render.indent_stack.push(current + amount)
}

function zigrender_pop_indent(mutable render: ZigRender) -> integer {
    if render.indent_stack.length() == 0 then { return 0 }
    let value = render.indent_stack[render.indent_stack.length() - 1]
    render.indent_stack.pop()
    return value
}

function zigrender_force_push_indent(mutable render: ZigRender, amount: integer) {
    render.indent_stack.push(amount)
    render.last_space_indent = render.indent_stack.length()
}

function zigrender_force_last_indent(mutable render: ZigRender, amount: integer) {
    if render.indent_stack.length() > 0 then {
        render.indent_stack[render.indent_stack.length() - 1] = amount
    } else {
        render.indent_stack.push(amount)
    }
    render.last_space_indent = render.indent_stack.length()
}

function zigrender_set_indent_delta(mutable render: ZigRender, delta: integer) {
    render.indent_delta = delta
}

function zigrender_enable_indent_committing(mutable render: ZigRender) {
    render.indent_committing = true
}
function zigrender_disable_indent_committing(mutable render: ZigRender) {
    render.indent_committing = false
}
function zigrender_enable_space_mode(mutable render: ZigRender) {
    render.space_mode = true
}
function zigrender_disable_space_mode(mutable render: ZigRender) {
    render.space_mode = false
}

function zigrender_push_space(mutable render: ZigRender, amount: integer) {
    let mutable current = 0
    if render.space_stack.length() > 0 then { current = render.space_stack[render.space_stack.length() - 1] }
    render.space_stack.push(current + amount)
}

function zigrender_pop_space(mutable render: ZigRender) -> integer {
    if render.space_stack.length() == 0 then { return 0 }
    let value = render.space_stack[render.space_stack.length() - 1]
    render.space_stack.pop()
    return value
}

function zigrender_indent_stack_empty(render: ZigRender) -> boolean {
    return render.indent_stack.length() == 0
}

function zigrender_is_line_over_indented(render: ZigRender) -> boolean {
    return render.last_space_indent > render.indent_delta
}

function zigrender_last_space_mode_indent(render: ZigRender) -> integer {
    return render.last_space_indent
}

function zigrender_splat_byte_all(mutable render: ZigRender, byte_value: integer, count: integer) {
    let mutable i = 0
    while i < count {
        zigrender_write_byte(render, byte_value)
        i = i + 1
    }
}

function zigrender_render_tree(mutable render: ZigRender, tree: ZigAst) -> string {
    zigrender_write_all(render, tree.source)
    when bytes.to_string(render.data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
}

function zigrender_text(render: ZigRender) -> string {
    when bytes.to_string(render.data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
}

function zigrender_fixups_init() -> ZigRenderFixups {
    return ZigRenderFixups(entries: [])
}
function zigrender_fixups_clear_retaining_capacity(mutable fixups: ZigRenderFixups) {
    fixups.entries = []
}
function zigrender_fixups_count(fixups: ZigRenderFixups) -> integer {
    return fixups.entries.length()
}
function zigrender_fixups_deinit(fixups: ZigRenderFixups) {
    lists.clear(fixups.entries)
}
