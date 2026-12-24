import bytes
import gofmtx
import strings
import testing

function main() {
    let src = bytes.from_string("package p\nfunc F() int {{\n\treturn 1\n}}\ntype T struct {{\n\tX int\n}}\n")
    let formatted = gofmtx.source(src)
    when formatted is {
        Result.ok(value: out) => {
            let mutable text = ""
            when bytes.to_string(out) is {
                Result.ok(value: s) => { text = s }
                Result.error(problem: e) => { testing.is_true(false) }
            }
            testing.is_true(strings.starts_with(text, "package p\n"))
            testing.is_true(strings.contains(text, "func F() int {{"))
            testing.is_true(strings.contains(text, "type T struct {{"))
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let bad = gofmtx.source(bytes.from_string("this is not go"))
    when bad is {
        Result.ok(value: _) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    print("gofmtx source ok")
}
