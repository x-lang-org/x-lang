import ziglang
import testing

function main() {
    when ziglang.optimize_from_string("ReleaseFast") is {
        Option.some(value: tag) => { testing.equal(tag, "fast") }
        Option.none => { testing.fail("optimize parse failed") }
    }
    testing.is_true(ziglang.optimize_runtime_safety("debug"))
    testing.is_false(ziglang.optimize_runtime_safety("fast"))
    testing.equal(ziglang.endian_native(), "little")
    testing.equal(ziglang.endian_foreign(), "big")
    let c = ziglang.calling_convention_c("x86_64")
    testing.equal(c.tag, "x86_64_sysv")
    let w = ziglang.calling_convention_winapi("x86_64")
    testing.equal(w.tag, "x86_64_win")
    testing.is_true(ziglang.calling_convention_eql(c, c))
    let aligned = ziglang.calling_convention_with_stack_align(c, 16)
    testing.equal(aligned.incoming_stack_alignment, 16)
    let archs = ziglang.calling_convention_archs(c)
    testing.equal(archs[0], "x86_64")
    let loc = ziglang.source_location("main.x", 3, 4)
    testing.equal(loc.line, 3)
    let t = ziglang.type_tag()
    testing.equal(t.tag, "type")
    print("ziglang ok")
}
