import testing
import bytes
import zprocess2

function main() {
    let it = zprocess2.args_iterator_init(["a", "b"])
    let (v, it2) = zprocess2.args_iterator_next(it)
    when v is {
        Option.some(value: s) => { testing.equal(s, "a") }
        Option.none => { testing.fail("no arg") }
    }
    let it3 = zprocess2.args_iterator_skip(it2, 1)
    let (v2, _) = zprocess2.args_iterator_next(it3)
    testing.is_none(v2)
    let negargs = ZigProcArgIterator(args: ["a", "b"], index: -1)
    let (negv, negargs2) = zprocess2.args_iterator_next(negargs)
    testing.is_none(negv)
    testing.equal(negargs2.index, -1)
    let m = zprocess2.environ_map_init()
    when zprocess2.environ_map_get_ptr(m, "X") is {
        Option.none => { }
        Option.some(value: s) => { testing.fail("unexpected env") }
    }
    let blk = zprocess2.environ_map_create_block(m)
    testing.is_true(zprocess2.block_is_empty(zprocess2.block_init(blk)))
    testing.is_true(zprocess2.environ_validate_key("A"))
    testing.is_false(zprocess2.environ_validate_key("A=B"))
    let info = zprocess2.user_info_from_environment()
    testing.is_true(info.username.length() >= 0)
    print("zprocess2 ok")
}
