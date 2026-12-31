// Selfhost acceptance fixture: divide-by-zero must be a runtime failure (not
// a silent wrong answer) in every execution engine (C23, native, LLVM,
// interpreter, JIT).  Stdout before the failing instruction is printed first;
// the harness checks the exit status is non-zero and stderr is non-empty.

function divide(a: integer, b: integer) -> integer {
    return a / b
}

function main() {
    print("trap-fixture:before")
    let divisor = argument_integer(1, 0)
    print(string(divide(100, divisor)))
    print("trap-fixture:unreachable")
}
