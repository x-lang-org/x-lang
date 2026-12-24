import testing
import zigplatapi
import zighttpapi
import zigmathapi
import bigint
import http
function main() {
    testing.equal(zigplatapi.sigrtmin(), 32)
    testing.equal(zigplatapi.sched_priority_max(1), 99)
    testing.is_true(zigplatapi.clock_realtime_ns() > 0)
    let headers = http.headers_add(http.headers(), "upgrade", "websocket")
    let mutable h2 = http.headers()
    when headers is {
        Result.ok(value: h) => { h2 = h }
        Result.error(problem: e) => { h2 = http.headers() }
    }
    let h3 = http.headers_add(h2, "connection", "Upgrade")
    when h3 is {
        Result.ok(value: h) => { testing.is_true(zighttpapi.upgrade_requested(h)) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(zighttpapi.basic_auth_value_length_from_uri("http://user:pass@example.com/x"), 18)
    let a = bigint.from_integer(6)
    let b = bigint.from_integer(3)
    testing.equal(bigint.to_string(zigmathapi.big_bit_and(a, b)), "2")
    testing.equal(bigint.to_string(zigmathapi.big_bit_or(a, b)), "7")
    testing.equal(bigint.to_string(zigmathapi.big_bit_xor(a, b)), "5")
    print("zigrest probe ok")
}
