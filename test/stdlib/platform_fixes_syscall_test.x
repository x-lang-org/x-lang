import testing
import syscall

function main() {
    let half = syscall.nsec_to_timeval(-1500)
    testing.equal(half.sec, -1)
    testing.equal(half.usec, 999999)
    let two = syscall.nsec_to_timeval(-2000)
    testing.equal(two.sec, -1)
    testing.equal(two.usec, 999998)
    let tiny = syscall.nsec_to_timeval(-1)
    testing.equal(tiny.sec, 0)
    testing.equal(tiny.usec, 0)
    let exact = syscall.nsec_to_timeval(-1000)
    testing.equal(exact.sec, -1)
    testing.equal(exact.usec, 999999)
    print("platform fixes syscall ok")
}
