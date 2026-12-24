import testing
import zigzonapi
function main() {
    testing.equal(zigzonapi.ident("hello_1"), "hello_1")
    testing.equal(zigzonapi.ident("a b"), "\"a b\"")
    testing.equal(zigzonapi.string("a\nb"), "\"a\\nb\"")
    testing.equal(zigzonapi.int(42), "42")
    testing.equal(zigzonapi.tuple([zigzonapi.int(1), zigzonapi.int(2)]), ".{{ 1, 2 }}")
    testing.equal(zigzonapi.field("x", "1"), "x = 1")
    testing.equal(zigzonapi.struct_open(), ".{{")
    testing.equal(zigzonapi.close_container(), "}}")
    testing.equal(zigzonapi.code_point(65), "'A'")
    testing.equal(zigzonapi.multiline_string("a\nb"), "\\\\a\n\\\\b")
    print("zigzonapi probe ok")
}
