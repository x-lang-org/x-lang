import testing
import zigtzapi
function main() {
    testing.is_true(zigtzapi.is_dst(1))
    testing.is_true(zigtzapi.standard_time_indicator(2))
    testing.is_true(zigtzapi.ut_indicator(4))
    testing.equal(zigtzapi.timetype_name("UTC"), "UTC")
    print("zigtzapi probe ok")
}
