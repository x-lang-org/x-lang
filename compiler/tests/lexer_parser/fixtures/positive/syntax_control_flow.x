function may_fail(fail: boolean) -> integer {
    if fail then {
        throw "boom"
    }
    return 7
}

function main() {
    let mutable i = 0
    let mutable total = 0
    while i < 4 {
        i += 1
        if i == 2 then { continue }
        total += i
    }
    print(total)

    let mutable count = 0
    loop {
        count += 1
        if count >= 3 then { break }
    }
    print(count)

    let mutable labeled = 0
    outer: for x in 0 until 4 {
        for y in 0 until 4 {
            if y == 2 then { continue outer }
            if x == 3 then { break outer }
            labeled += 1
        }
    }
    print(labeled)

    try {
        print(may_fail(true))
    } catch e: string {
        print("caught:{e}")
    } finally {
        print("finally")
    }
    print(may_fail(false))
}
