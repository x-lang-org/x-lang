external "c" function x_list_get_int_unchecked(l: [integer], i: integer) -> integer
function parse(doc: [integer], pos0: integer) -> integer {
    let mut pos = pos0
    let mut v = 0
    while pos < 3 {
        let mut c = 0
        unsafe { c = x_list_get_int_unchecked(doc, pos) }
        if c < 48 or c > 57 { break }
        v = v * 10 + (c - 48)
        pos = pos + 1
    }
    v
}
function main() {
    let d = array_filled_int(4, 0)
    d[0] = 49
    d[1] = 50
    d[2] = 51
    d[3] = 0
    println(parse(d, 0))
    println(d[0])
    println(d[1])
    println(d[2])
    let c0 = 0
    let v = c0 * 10 + (d[0] - 48)
    println(v)
}
