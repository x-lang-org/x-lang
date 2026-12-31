function radix_sort(mutable a: [integer], n: integer) {
    let mutable tmp: [integer] = []
    let mutable k = 0
    while k < n {
        tmp.push(0)
        k += 1
    }
    let mutable count: [integer] = []
    let mutable pos: [integer] = []
    k = 0
    while k < 2048 {
        count.push(0)
        pos.push(0)
        k += 1
    }
    let mutable shift = 0
    while shift < 33 {
        k = 0
        while k < 2048 {
            count[k] = 0
            k += 1
        }
        k = 0
        while k < n {
            count[(a[k] >> shift) & 2047] += 1
            k += 1
        }
        let mutable acc = 0
        k = 0
        while k < 2048 {
            pos[k] = acc
            acc += count[k]
            k += 1
        }
        k = 0
        while k < n {
            let d = (a[k] >> shift) & 2047
            let p = pos[d]
            tmp[p] = a[k]
            pos[d] = p + 1
            k += 1
        }
        k = 0
        while k < n {
            a[k] = tmp[k]
            k += 1
        }
        shift += 11
    }
}

function main() {
    let n = 2000000
    let mutable a: [integer] = []
    let mutable st = 42
    let mutable i = 0
    while i < n {
        st = (st * 1103515245 + 12345) & 2147483647
        a.push(st)
        i += 1
    }
    radix_sort(a, n)
    let mutable checksum = 0
    i = 0
    while i < n {
        if i > 0 and a[i - 1] > a[i] then { print(2); return }
        checksum = (checksum * 31 + a[i]) & 2147483647
        i += 1
    }
    print(checksum)
}
