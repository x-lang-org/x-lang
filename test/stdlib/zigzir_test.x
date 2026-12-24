import testing
import zigzir

function main() {
    let contents = zigzir.decl_contents_init(["a", "b"])
    testing.equal(contents.decls.length(), 2)
    let cleared = zigzir.decl_contents_clear(contents)
    testing.equal(cleared.decls.length(), 0)
    testing.is_true(zigzir.inst_tag_is_always_void("store"))
    testing.is_false(zigzir.inst_tag_is_always_void("add"))
    testing.is_true(zigzir.inst_ref_to_index(5) == 5)
    let block = ZigZirSwitchBlock(scalar_cases_len: 2, multi_cases_len: 1, items: ["a", "b", "c"], any_ranges: true)
    testing.equal(zigzir.switch_block_total_items_len(block), 3)
    testing.is_true(zigzir.switch_block_any_ranges(block))
    let it = zigzir.struct_decl_iterate_fields(["x", "y"])
    testing.equal(it.index, 0)
    let it2 = zigzir.field_iterator_next(it)
    testing.equal(it2.index, 1)
    testing.equal(zigzir.inst_data_get([1, 2, 3], 2), 3)
    print("zigzir ok")
}
