function add(a: integer, b: integer) -> integer {
    return a + b
}

function main() {
    let xs = [
        10,
        20,
        30,
    ]
    let total = add(
        1,
        2,
    )
    let continued = 1 +
        2 * 3
    let m = {
        "k": 1,
    }
    if total > 0 then
    {
        print("pos")
    }
    else
    {
        print("neg")
    }
    let a = 1; let b = 2
    print(total)
    print(continued)
    print(xs[1])
    print(a + b)
    print(m["k"])
}
