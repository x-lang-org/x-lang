// CLBG benchmark: fannkuch-redux (X language)

function fannkuch(n: integer) {
    let mutable perm: [integer] = []
    let mutable perm1: [integer] = []
    let mutable count: [integer] = []
    let mutable i = 0
    while i < n {
        perm.push(0)
        perm1.push(i)
        count.push(0)
        i += 1
    }

    let mutable max_flips_count = 0
    let mutable checksum = 0
    let mutable sign = 1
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
            let mutable lo = 0
            let mutable hi = k
            while lo < hi {
                let temp = perm[lo]
                perm[lo] = perm[hi]
                perm[hi] = temp
                lo += 1
                hi -= 1
            }
            flips_count += 1
            k = perm[0]
        }
        if flips_count > max_flips_count then {
            max_flips_count = flips_count
        }
        checksum += sign * flips_count
        sign = -sign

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
                perm1[i] = perm1[i + 1]
                i += 1
            }
            perm1[r] = perm0
            count[r] = count[r] - 1
            if count[r] > 0 then {
                next_ready = true
            } else {
                r += 1
            }
        }
    }
}

function main() {
    let n = argument_integer(1, 10)
    fannkuch(n)
}
