import testing
import zigllvm

function main() {
    let mutable b = zigllvm.init("demo")
    let ty = zigllvm_call_type(b)
    testing.equal(ty, "i32")
    let arr = zigllvm.array_type(b, ["4", "i8"])
    testing.equal(arr, "[4 x i8]")
    let c = zigllvm.int_const(b, ["i32 42"])
    testing.equal(c, "i32 42")
    let s = zigllvm.string_const(b, ["hello"])
    testing.equal(s, "c\"hello\"")
    let g = zigllvm.add_global(b, ["g", "i32"])
    testing.equal(g, "0")
    let f = zigllvm.add_function(b, ["main", "i32"])
    testing.is_true(f.length() > 0)
    let text = zigllvm.print(b)
    testing.is_true(text.length() > 0)
    b = zigllvm.wip_add(b, ["i32", "1", "2"])
    testing.is_true(b.next_value == 1)
    testing.equal(zigllvm.addrspace_format(256), "addrspace(256)")
    testing.equal(zigllvm.ADDRSPACE_X86_GS, 256)
    print("zigllvm ok")
}

function zigllvm_call_type(mutable b: ZigLlvmBuilder) -> string {
    return zigllvm.call(b, "intType", ["32"])
}

function zigllvm_array_type(mutable b: ZigLlvmBuilder, ops: [string]) -> string {
    return zigllvm.call(b, "arrayType", ops)
}
function zigllvm_int_const(mutable b: ZigLlvmBuilder, ops: [string]) -> string {
    return zigllvm.call(b, "intConst", ops)
}
function zigllvm_string_const(mutable b: ZigLlvmBuilder, ops: [string]) -> string {
    return zigllvm.call(b, "stringConst", ops)
}
function zigllvm_add_global(mutable b: ZigLlvmBuilder, ops: [string]) -> string {
    return zigllvm.call(b, "addGlobal", ops)
}
function zigllvm_add_function(mutable b: ZigLlvmBuilder, ops: [string]) -> string {
    return zigllvm.call(b, "addFunction", ops)
}
function zigllvm_wip_add(mutable b: ZigLlvmBuilder, ops: [string]) -> ZigLlvmBuilder {
    let r = zigllvm.wip_bin(b, ops)
    return b
}
