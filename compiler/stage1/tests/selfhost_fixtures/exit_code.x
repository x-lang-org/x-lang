// Selfhost acceptance fixture: explicit program termination with a non-zero
// exit status must be preserved by every execution engine (C23, native
// x86-64, LLVM, interpreter, JIT): stdout bytes before exit and the numeric
// exit code both have to match.

function main() {
    print("exit-fixture:before-exit")
    write_string("exit-fixture:no-newline")
    exit_program(7)
    print("exit-fixture:unreachable")
}
