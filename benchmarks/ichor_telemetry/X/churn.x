function main() {
    let n = 1000000
    let mutable total = 0
    let mutable r = 0
    while r < 500 {
        let mutable v: [integer] = []
        let mutable i = 0
        while i < n {
            v.push((i * 17 + r) % 997)
            i += 1
        }
        let mutable s = 0
        i = 0
        while i < v.length() {
            s += v[i]
            i += 1
        }
        total += s
        r += 1
    }
    print(total)
}
