// errorcheckoutput

// X 0.0.1 — test/fixedbugs/issue4909b.x
module main

import fmt

function main() {
    fmt::printf("// errorcheck\n\n")
    fmt::printf("package p\n\n")
    fmt::println("import \"unsafe\"")
    {
        let mutable n = 1
        while n < 256 {
            write_struct(n)
            n += 1
        }
    }
    {
        let mutable n = 256
        while n < 512 {
            fmt::printf("type T%d int\n", n)
            n += 1
        }
    }
    fmt::printf("var t T1\n")
    fmt::printf("var p *T1\n")
    {
        let mutable n = 2
        while n < 256 {
            write_dot(n)
            n += 1
        }
    }
    {
        let mutable n = 128
        while n < 256 {
            write_dot(n / 16, n)
            n += 1
        }
    }
    {
        let mutable n = 128
        while n < 256 {
            write_dot(n / 64, n / 8, n)
            n += 1
        }
    }
}

const STRUCT_TPL = "\ntype T%d struct {\n\tA%d int\n\tT%d\n\t*T%d\n}\n"

function write_struct(n: integer) {
    fmt::printf(STRUCT_TPL, n, n, 2 * n, 2 * n + 1)
}

function write_dot(ns: [integer]...) {
    for root in ["t", "p"] {
        fmt::printf("const _ = unsafe.Offsetof(%s", root)
        for n in ns {
            fmt::printf(".T%d", n)
        }
        let nlast = ns[ns.length() - 1]
        let mutable nprev = 1
        if ns.length() > 1 {
            nprev = ns[ns.length() - 2]
        }
        let mutable is_indirect = false
        {
            let mutable n = nlast / 2
            while n > nprev {
                if n % 2 == 1 {
                    is_indirect = true
                    break
                }
                n /= 2
            }
        }
        fmt::print(")")
        if is_indirect {
            fmt::print(" // ERROR \"indirection|embedded via a pointer\"")
        }
        fmt::print("\n")
    }
}
