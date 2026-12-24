import testing
import json
import zzonalg

function main() {
    let mutable mut_src = new_string_builder()
    mut_src.append_char(46 as character)
    mut_src.append_char(123 as character)
    mut_src.append_string(" .a = 1, .b = \"hi\", .c = .")
    mut_src.append_char(123 as character)
    mut_src.append_string(" true, false ")
    mut_src.append_char(125 as character)
    mut_src.append_string(", ")
    mut_src.append_char(125 as character)
    let src = mut_src.to_string()
    let res = zzonalg.from_slice(src)
    let mutable mut_value = JsonValue.json_null
    when res is {
        Result.ok(value: v) => { mut_value = v }
        Result.error(problem: e) => { testing.fail("zon parse failed: " + e.message) }
    }
    let mutable mut_a = json.object_get(mut_value, "a")
    when mut_a is {
        Option.some(value: va) => {
            when json.as_number(va) is {
                Option.some(value: n) => { testing.equal(n.text, "1") }
                Option.none => { testing.fail("a is not number") }
            }
        }
        Option.none => { testing.fail("missing field a") }
    }
    let mutable mut_b = json.object_get(mut_value, "b")
    when mut_b is {
        Option.some(value: vb) => {
            when json.as_string(vb) is {
                Option.some(value: s) => { testing.equal(s, "hi") }
                Option.none => { testing.fail("b is not string") }
            }
        }
        Option.none => { testing.fail("missing field b") }
    }
    let mutable mut_updated_src = new_string_builder()
    mut_updated_src.append_char(46 as character)
    mut_updated_src.append_char(123 as character)
    mut_updated_src.append_string(" .a = 7, ")
    mut_updated_src.append_char(125 as character)
    let upd = zzonalg.update_from_slice(mut_updated_src.to_string(), mut_value)
    when upd is {
        Result.ok(value: uv) => {
            let mutable mut_a2 = json.object_get(uv, "a")
            when mut_a2 is {
                Option.some(value: va2) => {
                    when json.as_number(va2) is {
                        Option.some(value: n2) => { testing.equal(n2.text, "7") }
                        Option.none => { testing.fail("updated a is not number") }
                    }
                }
                Option.none => { testing.fail("missing updated a") }
            }
        }
        Result.error(problem: e) => { testing.fail("zon update failed") }
    }
    let zres = zzonalg.from_zoir("payload")
    when zres is {
        Result.ok(value: zv) => { testing.fail("from_zoir should be unsupported") }
        Result.error(problem: e) => {
            when e.kind is {
                ErrorKind.unsupported => { let ok_kind = true }
                ErrorKind.not_found => { testing.fail("wrong error kind") }
                ErrorKind.permission_denied => { testing.fail("wrong error kind") }
                ErrorKind.already_exists => { testing.fail("wrong error kind") }
                ErrorKind.invalid_input => { testing.fail("wrong error kind") }
                ErrorKind.invalid_data => { testing.fail("wrong error kind") }
                ErrorKind.out_of_range => { testing.fail("wrong error kind") }
                ErrorKind.interrupted => { testing.fail("wrong error kind") }
                ErrorKind.would_block => { testing.fail("wrong error kind") }
                ErrorKind.io_failure => { testing.fail("wrong error kind") }
                ErrorKind.invalid_state => { testing.fail("wrong error kind") }
                ErrorKind.other => { testing.fail("wrong error kind") }
            }
        }
    }
    print("zzonalg ok")
}
