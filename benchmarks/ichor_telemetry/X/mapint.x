function hash_key(k: integer) -> integer {
    return ((k * 2654435761) & 2147483647) & 2097151
}

function main() {
    let cap = 2097152
    let n = 1000000
    let mask = 2097151
    let mutable keys: [integer] = []
    let mutable vals: [integer] = []
    let mutable i = 0
    while i < cap {
        keys.push(0)
        vals.push(0)
        i += 1
    }
    let mutable mlen = 0
    i = 0
    while i < n {
        let k = (i * 2654435761) & 2147483647
        let mutable slot = hash_key(k)
        let mutable done = false
        while not done {
            let ks = keys[slot]
            if ks == 0 or ks == -1 then {
                keys[slot] = k + 1
                vals[slot] = i * 3 + 7
                mlen += 1
                done = true
            } else if ks == k + 1 then {
                vals[slot] = i * 3 + 7
                done = true
            } else {
                slot = (slot + 1) & mask
            }
        }
        i += 1
    }
    let mutable acc = 0
    i = 0
    while i < n {
        let k = (i * 2654435761) & 2147483647
        let mutable slot = hash_key(k)
        let mutable done = false
        while not done {
            let ks = keys[slot]
            if ks == 0 then {
                done = true
            } else if ks == k + 1 then {
                acc += vals[slot]
                done = true
            } else {
                slot = (slot + 1) & mask
            }
        }
        i += 1
    }
    i = 0
    while i < 500000 {
        let k = (i * 2654435761) & 2147483647
        let mutable slot = hash_key(k)
        let mutable done = false
        while not done {
            let ks = keys[slot]
            if ks == 0 then {
                done = true
            } else if ks == k + 1 then {
                keys[slot] = -1
                mlen -= 1
                done = true
            } else {
                slot = (slot + 1) & mask
            }
        }
        i += 1
    }
    print(acc + mlen)
}
