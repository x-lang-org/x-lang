function main() {
    let mutable total = 0
    for i in 0 until 4 { total += i }
    print(total)
    let mutable inclusive = 0
    for j in 1 through 3 { inclusive += j }
    print(inclusive)
    let r = 2 until 5
    print(3 in r)
    print(5 in r)
}
