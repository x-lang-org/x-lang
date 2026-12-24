import testing
import zmetaalg

function main() {
    let info = zmetaalg.make_struct_info("Point", 8, [ZigMetaFieldInfo(name: "x", type_name: "integer", offset: 0), ZigMetaFieldInfo(name: "y", type_name: "integer", offset: 8)], ["T", "init"], ["init", "move"])
    testing.equal(zmetaalg.alignment(info), 8)
    testing.equal(zmetaalg.container_layout(info), "struct")
    let names = zmetaalg.field_names(info)
    testing.equal(names.length(), 2)
    testing.equal(names[1], "y")
    let idx = zmetaalg.field_index(info, "y")
    when idx is {
        Option.some(value: i) => { testing.equal(i, 1) }
        Option.none => { testing.fail("missing field y") }
    }
    testing.is_true(zmetaalg.has_method(info, "move"))
    testing.is_false(zmetaalg.has_fn(info, "missing"))
    let en = zmetaalg.make_enum_info("Color", ["red", "green", "blue"])
    let tag = zmetaalg.string_to_enum(en, "blue")
    when tag is {
        Option.some(value: t) => { testing.equal(t, 2) }
        Option.none => { testing.fail("missing enum tag") }
    }
    let errinfo = zmetaalg.make_error_info("MyError")
    testing.is_true(zmetaalg.is_error(errinfo))
    let uv = ZigMetaUnionValue(tag: "green", payload: 42)
    testing.equal(zmetaalg.active_tag(uv), "green")
    testing.equal(zmetaalg.type_size("u8"), 1)
    testing.equal(zmetaalg.type_size("i8"), 1)
    testing.equal(zmetaalg.type_size("u16"), 2)
    testing.equal(zmetaalg.type_size("u32"), 4)
    testing.equal(zmetaalg.type_size("f64"), 8)
    testing.equal(zmetaalg.type_size("unknown"), 8)
    let tiny_info = zmetaalg.make_struct_info("Tiny", 1, [ZigMetaFieldInfo(name: "flag", type_name: "u8", offset: 0)], [], [])
    testing.equal(tiny_info.size, 1)
    let mix_info = zmetaalg.make_struct_info("Mix", 4, [ZigMetaFieldInfo(name: "flag", type_name: "u8", offset: 0), ZigMetaFieldInfo(name: "code", type_name: "u32", offset: 4)], [], [])
    testing.equal(mix_info.size, 8)
    print("zmetaalg ok")
}
