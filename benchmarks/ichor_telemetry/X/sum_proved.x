function main() {
    let n = 100000000
    let mutable a: [integer] = []
    let mutable i = 0
    while i < n {
        a.push((i * 13 + 7) & 255)
        i += 1
    }
    let mutable s = 0
    i = 0
    while i < a.length() {
        s += a[i]
        i += 1
    }
    print(s)
}
