asm(`
.data
.globl demo_value
demo_value:
.quad 7
`)
naked function raw_add(target: integer, value: integer) -> integer {
    naked_asm(`movq %rcx, %rax
    addq %rdx, %rax
    ret`)
}
function asm_demo() -> integer {
    let mutable x = 1
    let y = 2
    asm(`addq %1, %0`, outputs: [["+r", x]], inputs: [["r", y]])
    asm(`nop`)
    asm(`movq $1, %0`, outputs: [["=r", x]], inputs: [["r", y]], clobbers: ["memory", "cc"])
    return x + 2
}
function main() {
    print(asm_demo())
}
