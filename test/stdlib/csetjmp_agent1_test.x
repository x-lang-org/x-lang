import csetjmp
import errors
import testing

function main() {
    let mutable buf = JmpBuf(id: 0, thread_id: 0, active: false)
    let normal = csetjmp.setjmp(buf, function () -> unit { })
    testing.equal(normal, 0)
    let jumped = csetjmp.setjmp(buf, function () -> unit {
        csetjmp.longjmp(buf, 7)
    })
    testing.equal(jumped, 7)
    let zero = csetjmp.setjmp(buf, function () -> unit {
        csetjmp.longjmp(buf, 0)
    })
    testing.equal(zero, 1)
    // nested setjmp frames target only the matching buffer
    let mutable inner = JmpBuf(id: 0, thread_id: 0, active: false)
    let outer = csetjmp.setjmp(buf, function () -> unit {
        let value = csetjmp.setjmp(inner, function () -> unit {
            csetjmp.longjmp(inner, 5)
        })
        testing.equal(value, 5)
        csetjmp.longjmp(buf, 9)
    })
    testing.equal(outer, 9)
    // jumping out of a nested setjmp unwinds the inner frame properly
    let mutable nested = JmpBuf(id: 0, thread_id: 0, active: false)
    let landed = csetjmp.setjmp(buf, function () -> unit {
        let inner_result = csetjmp.setjmp(nested, function () -> unit {
            csetjmp.longjmp(buf, 3)
        })
        csetjmp.longjmp(buf, inner_result)
    })
    testing.equal(landed, 3)
    print("csetjmp ok")
}
