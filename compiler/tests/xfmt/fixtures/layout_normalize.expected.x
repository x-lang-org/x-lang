module layout

function helper(u: integer, v: integer) -> integer {
    return u + v
}
function spacing(a: integer, b: integer) -> integer {
    let x = a + b

    let y = (x * 2)
    let z = [1, 2, 3]
    let m = {"k": 1}
    let call = helper(x, y)
    let mutable i = 0
    i += 1
    i -= 1
    let mutable k = 0
    while k < 3 {
        k += 1
    }
    if x > 0 then {
        return x
    } else {
        return y
    }
}

function main() {
    print(spacing(2, 3))
}
