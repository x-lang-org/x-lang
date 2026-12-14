// X 0.0.1 — test/linkname.dir/linkname1.x
module x

function index_byte(xs: [byte], b: byte) -> integer {
    for (i, x) in xs {
        if x == b {
            return i
        }
    }
    return -1
}
