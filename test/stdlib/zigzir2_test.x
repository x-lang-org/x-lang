import testing
import zigzir

function main() {
    let contents = zigzir.decl_contents_init(["type:struct:Point", "fn:main", "enum:E"])
    testing.equal(zigzir.get_enum_decl(contents, "E").length(), 1)
    testing.is_true(zigzir.type_decls(contents).length() == 1)
    let (s, next) = zigzir.null_terminated_string([65, 66, 0, 67], 0)
    testing.equal(s, "AB")
    testing.equal(next, 3)
    let block = zigzir.get_switch_block(zigzir.decl_contents_init(["switch:s,1,2"]), "s")
    testing.equal(block.items.length(), 3)
    print("zigzir2 ok")
}
