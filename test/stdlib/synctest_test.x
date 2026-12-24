import synctest
import testing
import testing_ext
import time

function main() {
    let mutable ran = false
    let ok = synctest.test("bubble", function (state: TestState) -> unit {
        synctest.sleep(time.milliseconds(1))
        synctest.wait()
        ran = true
        testing_ext.log(state, "inside")
    })
    testing.is_true(ok)
    testing.is_true(ran)
    let bad = synctest.test("failing", function (state: TestState) -> unit {
        testing_ext.error(state, "boom")
    })
    testing.is_false(bad)
    print("synctest ok")
}
