// asmcheck -gcflags=-spectre=ret
//x:build amd64

// X 0.0.1 — test/codegen/retpoline.x
module codegen

export function call_func(f: () -> unit) {
    f()
}

export function call_interface(x: interface { function m() }) {
    x.m()
}

// Check to make sure that jump tables are disabled
// when retpoline is on. See issue 57097.
function no_jump_tables(x: integer) -> integer {
    when x is {
        0 => {
            return 0
        }
        1 => {
            return 1
        }
        2 => {
            return 2
        }
        3 => {
            return 3
        }
        4 => {
            return 4
        }
        5 => {
            return 5
        }
        6 => {
            return 6
        }
        7 => {
            return 7
        }
        8 => {
            return 8
        }
        9 => {
            return 9
        }
    }
    return 10
}
