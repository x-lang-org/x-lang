function main() {
    let mutable acc = 42
    let mutable n = 50000000
    while n > 0 {
        acc = (acc * 1103515245 + 12345) & 2147483647
        n -= 1
    }
    print(acc)
}
