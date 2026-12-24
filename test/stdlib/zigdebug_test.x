import testing
import zigdebug

function main() {
    let mutable mut_trace = zigdebug.configurable_trace_init(8)
    zig_add_trace(mut_trace)
    testing.is_true(zigdebug.configurable_trace_enabled(mut_trace))
    testing.equal(zigdebug.configurable_trace_format(mut_trace), "hello,16")
    let cov = zigdebug.coverage_init()
    let mutable mut_cov = cov
    let idx = zigdebug.coverage_add_string_assume_capacity(mut_cov, "src/main.x")
    testing.equal(idx, 0)
    testing.equal(zigdebug.coverage_string_at(mut_cov, 0), "src/main.x")
    testing.equal(zigdebug.source_location_invalid().line, 0)
    testing.equal(zigdebug.symbol_unknown().name, "???")
    testing.is_true(zigdebug.runtime_safety())
    let b = zigdebug.expr_builder_new()
    let mutable mut_b = b
    zig_write_expr(mut_b)
    testing.is_true(mut_b.data.length() > 0)
    testing.equal(mut_b.data[0], 80)
    let lock = zigdebug.safety_lock_new()
    testing.equal(lock.state, 0)
    testing.is_true(zigdebug.strip_instruction_ptr_auth_code(0x123456789ABCDEF0) >= 0)
    print("zigdebug ok")
}

function zig_add_trace(mutable t: DebugConfigurableTrace) {
    zigdebug.configurable_trace_add(t, "hello")
    zigdebug.configurable_trace_add_addr(t, 22)
}

function zig_write_expr(mutable b: DebugExprBuilder) {
    zigdebug.expr_write_reg(b, 0)
    zigdebug.expr_write_plus_uconst(b, 4)
}
