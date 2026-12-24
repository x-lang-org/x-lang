import bytes
import testing
import zigiostub
import zigiodecl

function main() {
    when zigiostub.random(8) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 8) }
        Result.error(problem: e) => { testing.fail("random failed") }
    }
    when zigiostub.failingDirAccess([]) is {
        Result.ok(value: v) => { testing.fail("failing should error") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    testing.is_false(zigiostub.check_cancel())
    let r = zigio2_record_probe()
    testing.equal(r.code, 7)
    print("zigiostub ok")
}

function zigio2_record_probe() -> ZigIoDecl_Clock {
    return ZigIoDecl_Clock(value: "clock", code: 7, message: "")
}
