import testing
import zigrender

function main() {
    let mutable r = zigrender.init(4)
    zigrender.write_all(r, "const")
    zigrender.push_space(r, 1)
    zigrender.write_byte(r, 32)
    zigrender.write_all(r, "x")
    zigrender.push_indent(r, 4)
    zigrender.insert_newline(r)
    zigrender.write_all(r, "= 1")
    testing.equal(zigrender.text(r), "const x\n    = 1")
    testing.is_false(zigrender.indent_stack_empty(r))
    testing.equal(zigrender.pop_indent(r), 4)
    testing.is_true(zigrender.indent_stack_empty(r))
    let f = zigrender.fixups_init()
    let mutable ff = f
    testing.equal(zigrender.fixups_count(ff), 0)
    zigrender.fixups_clear_retaining_capacity(ff)
    print("zigrender ok")
}
