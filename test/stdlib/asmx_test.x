import testing

asm(`
.data
.globl x_asm_test_global_value
x_asm_test_global_value:
.quad 4242
.text
`)

function main() {
    let mutable total = 10
    asm(`addq %1, %0`, outputs: [["+r", total]], inputs: [["r", 32]])
    testing.equal(total, 42)

    let mutable value = 0
    asm(`movq $99, %0`, outputs: [["=r", value]])
    testing.equal(value, 99)

    let mutable loaded = 0
    asm(`movq x_asm_test_global_value(%%rip), %0`, outputs: [["=r", loaded]])
    testing.equal(loaded, 4242)

    asm(`nop`, clobbers: ["memory"])

    let mutable shifted = 3
    asm(`shlq $4, %0`, outputs: [["+r", shifted]], clobbers: ["cc"])
    testing.equal(shifted, 48)

    testing.equal(asmx_naked_constant(), 77)
}

naked function asmx_naked_constant() -> integer {
    naked_asm(`movl $77, %eax
    ret`)
}
