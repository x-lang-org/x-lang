// CLBG benchmark: fannkuch-redux (X language)

function maximum(a: integer, b: integer) -> integer {
    if a > b then { return a }
    return b
}

function fannkuch(n: integer) {
    let mutable perm = []
    let mutable perm1 = []
    let mutable count = []
    let mutable i = 0
    while i < n {
        perm.push(0)
        perm1.push(i)
        count.push(0)
        i += 1
    }

    let mutable max_flips_count = 0
    let mutable perm_count = 0
    let mutable checksum = 0
    let mutable r = n

    loop {
        while r != 1 {
            count[r - 1] = r
            r -= 1
        }
        i = 0
        while i < n {
            perm[i] = perm1[i]
            i += 1
        }
        let mutable flips_count = 0
        let mutable k = perm[0]
        while k != 0 {
            let k2 = (k + 1) >> 1
            i = 0
            while i < k2 {
                let temp = perm[i]
                perm[i] = perm[k - i]
                perm[k - i] = temp
                i += 1
            }
            flips_count += 1
            k = perm[0]
        }
        max_flips_count = maximum(max_flips_count, flips_count)
        if perm_count % 2 == 0 then {
            checksum += flips_count
        } else {
            checksum -= flips_count
        }

        let mutable next_ready = false
        while not next_ready {
            if r == n then {
                print("{checksum}")
                print("Pfannkuchen({n}) = {max_flips_count}")
                return
            }
            let perm0 = perm1[0]
            i = 0
            while i < r {
                let j = i + 1
                perm1[i] = perm1[j]
                i = j
            }
            perm1[r] = perm0
            count[r] = count[r] - 1
            if count[r] > 0 then {
                next_ready = true
            } else {
                r += 1
            }
        }
        perm_count += 1
    }
}

function main() {
    let n = argument_integer(1, 10)
    fannkuch(n)
}
