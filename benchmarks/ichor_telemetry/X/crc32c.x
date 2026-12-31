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

function make_table() -> [integer] {
    let mutable table: [integer] = []
    let mutable i = 0
    while i < 256 {
        let mutable c = i
        let mutable k = 0
        while k < 8 {
            if (c & 1) != 0 then {
                c = ((c >> 1) ^ 2197175160) & 4294967295
            } else {
                c = c >> 1
            }
            k += 1
        }
        table.push(c)
        i += 1
    }
    return table
}

function main() {
    let table = make_table()
    let n = 100000000
    let b = zero_bytes(n)
    let mutable i = 0
    while i < n {
        bytes.set(b, i, (i * 19 + 7) & 255)
        i += 4096
    }
    let mutable crc = 4294967295
    i = 0
    while i < n {
        let idx = (crc ^ bytes.at(b, i)) & 255
        crc = (table[idx] ^ (crc >> 8)) & 4294967295
        i += 1
    }
    crc = crc ^ 4294967295
    print(crc)
}
