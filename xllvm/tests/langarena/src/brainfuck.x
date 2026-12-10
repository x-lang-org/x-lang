// LangArena: Brainfuck::Array / Brainfuck::Recursion
// Port of the LangArena C reference (MIT).  Warm-up executes the Hello
// World program 1000 times but its result is discarded (the reference
// ignores execute_program's return value there); only the single measured
// run contributes, with result = (result << 2) + cell per '.' output.
import helper

let bf_tape = array_filled_int(60000, 0)
let mut_program = ">++[<+++++++++++++>-]<[[>+>+<<-]>[<+>-]++++++++[>++++++++<-]>.[-]<<>++++++++++[>++++++++++[>++++++++++[>++++++++++[>++++++++++[>++++++++++[>++++++++++[-]<-]<-]<-]<-]<-]<-]<-]++++++++++."
let mut_warmup = "++++++++++[>+++++++>++++++++++>+++>+<<<<-]>++.>+.+++++++..+++.>++.<<+++++++++++++++.>.+++.------.--------.>+.>."

// Filtered program lengths are precomputed manually; the input strings
// contain only commands anyway, but walk them to stay faithful.
function bf_execute(program: string) -> integer {
    let n = program.length()
    let mutable pc = 0
    let mutable pos = 0
    let mutable result = 0
    let mutable ult = 0
    while ult < 60000 {
        bf_tape[ult] = 0
        ult = ult + 1
    }
    while pc < n {
        let c = program[pc]
        if c == 43 {
            bf_tape[pos] = (bf_tape[pos] + 1) & 255
        } else if c == 45 {
            bf_tape[pos] = (bf_tape[pos] - 1) & 255
        } else if c == 62 {
            pos = pos + 1
        } else if c == 60 {
            if pos > 0 { pos = pos - 1 }
        } else if c == 91 {
            if bf_tape[pos] == 0 {
                let mutable depth = 1
                while depth > 0 {
                    pc = pc + 1
                    let d = program[pc]
                    if d == 91 { depth = depth + 1 }
                    else if d == 93 { depth = depth - 1 }
                }
            }
        } else if c == 93 {
            if bf_tape[pos] != 0 {
                let mutable depth = 1
                while depth > 0 {
                    pc = pc - 1
                    let d = program[pc]
                    if d == 93 { depth = depth + 1 }
                    else if d == 91 { depth = depth - 1 }
                }
            }
        } else if c == 46 {
            result = ((result << 2) + bf_tape[pos]) & 4294967295
        }
        pc = pc + 1
    }
    return result
}

function main() -> integer {
    let mutable w = 0
    while w < 1000 {
        let ignored = bf_execute(mut_warmup)
        w = w + 1
    }
    let checksum = bf_execute(mut_program)
    print_checksum(checksum)
    return 0
}
