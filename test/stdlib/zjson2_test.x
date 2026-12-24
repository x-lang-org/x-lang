import testing
import zjson2

function main() {
    let s = zjson2.scanner_init_complete_input("[1, 2, 3]")
    let (r, s2) = zjson2.scanner_next(s)
    when r is {
        Result.ok(value: t) => { testing.equal(t.text, "[") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let st = zjson2.stringify_begin_array(zjson2.stringify_init())
    testing.equal(st.out, "[")
    testing.equal(st.depth, 1)
    print("zjson2 ok")
}
