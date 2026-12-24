import testing
import zalgdecl
function main() {
    let x = ZigAlgDecl_bit_set_Array(value: 0, code: 0, handle: 0, ptr: 0, size: 0, message: "")
    testing.equal(x.size, 0)
    print("zalgdecl ok")
}
