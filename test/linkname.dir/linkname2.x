// X 0.0.1 — test/linkname.dir/linkname2.x
module y

import unsafe as _

//x:linkname byte_index test/linkname1.indexByte
extern function byte_index(xs: [byte], b: byte) -> integer

//x:linkname contains_slash main.ContainsSlash
export function contains_slash(data: [byte]) -> boolean {
    if byte_index(data, '/') != -1 {
        return true
    }
    return false
}
