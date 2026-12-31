function collatz_steps(start: integer) -> integer {
    let mutable n = start
    let mutable steps = 0
    while n != 1 {
        if n % 2 == 0 then {
            n = n / 2
        } else {
            n = n * 3 + 1
        }
        steps += 1
    }
    return steps
}

function main() {
    let mutable total = 0
    let mutable i = 1
    while i <= 1000000 {
        total += collatz_steps(i)
        i += 1
    }
    print(total)
}
