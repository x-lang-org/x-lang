function loops(n: integer) {
    let mutable i = 0
    while i < n {
        if i % 2 == 0 then {
            i += 1
        } else if i == 3 then {
            break
        } else {
            i -= 1
            continue
        }
    }
    loop {
        break
    }
    outer: for i in 0 until n {
        for idx, item in [1, 2, 3] {
            print(idx, item)
        }
        for j in 0 through 2 {
            print(j)
        }
        if i == 2 then {
            continue outer
        }
    }
    labeled: while i < 10 {
        i += 1
        if i == 7 then {
            break labeled
        }
    }
    when n is {
        0 => {
            print("zero")
        }
        1, 2 => {
            print("small")
        }
        type integer named value if value > 0 => {
            print(value)
        }
        _ => {
            print("other")
        }
    }
    return
}
function main() {
    print("ok")
}
