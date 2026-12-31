function sum_passes(v: [integer], passes: integer) -> integer {
    let mutable acc = 0
    let n = v.length()
    let mutable p = 0
    while p < passes {
        let mutable i = 0
        while i < n {
            acc += v[i]
            i += 1
        }
        p += 1
    }
    return acc
}

function main() {
    let n = 1000000
    let mutable v: [integer] = []
    let mutable i = 0
    while i < n {
        v.push((i * 17 + 3) % 997)
        i += 1
    }
    print(sum_passes(v, 500))
}
