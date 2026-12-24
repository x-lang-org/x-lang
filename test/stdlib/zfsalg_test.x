import testing
import zfsalg

function main() {
    let it = zfsalg.component_iterator_new("a/b/c")
    let a = zfsalg.component_iterator_peek_next(it)
    when a is {
        Option.some(value: s) => { testing.equal(s, "a") }
        Option.none => { testing.fail("missing component") }
    }
    let (prev, it2) = zfsalg.component_iterator_previous(ZigPathComponentIterator(components: it.components, index: 1))
    when prev is {
        Option.some(value: s) => { testing.equal(s, "a") }
        Option.none => { testing.fail("missing previous") }
    }
    testing.equal(it2.index, 0)
    testing.equal(zfsalg.get_win32_path_type("C:\\x"), "drive_absolute")
    testing.equal(zfsalg.get_win32_path_type("C:"), "drive_relative")
    testing.equal(zfsalg.get_win32_path_type("foo"), "relative")
    let neg = ZigPathComponentIterator(components: ["a", "b"], index: -1)
    testing.is_none(zfsalg.component_iterator_peek_next(neg))
    let wp = zfsalg.windows_path2_new("\\\\server\\share")
    testing.equal(wp.kind, "unc_absolute")
    print("zfsalg ok")
}
