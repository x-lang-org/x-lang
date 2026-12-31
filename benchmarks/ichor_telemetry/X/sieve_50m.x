import bytes

function zero_bytes(n: integer) -> Bytes {
    let mutable chunk = "\0"
    let mutable size = 1
    while size < n {
        chunk = chunk + chunk
        size = size * 2
    }
    return bytes.from_string(chunk[from 0 until n])
}

function main() {
    let n = 50000000
    let is_comp = zero_bytes(n)
    let mutable p = 2
    while p * p < n {
        if bytes.at(is_comp, p) == 0 then {
            let mutable j = p * p
            while j < n {
                bytes.set(is_comp, j, 1)
                j += p
            }
        }
        p += 1
    }
    let mutable count = 0
    let mutable sum = 0
    let mutable i = 2
    while i < n {
        if bytes.at(is_comp, i) == 0 then {
            count += 1
            sum += i
        }
        i += 1
    }
    print(count ^ sum)
}
