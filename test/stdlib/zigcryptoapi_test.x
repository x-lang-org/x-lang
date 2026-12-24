import testing
import zigcryptoapi
import bigint
import bytes
function main() {
    let data = bytes.from_string("secret")
    zigcryptoapi.secure_zero(data)
    testing.equal(bytes.length(data), 6)
    let z = bytes.get(data, 0)
    when z is {
        Option.some(value: byte) => { testing.equal(byte, 0) }
        Option.none => { testing.is_true(false) }
    }
    testing.equal(zigcryptoapi.timing_eql(5, 5), 1)
    testing.equal(zigcryptoapi.timing_classify(0), 0)
    let a = bigint.from_integer(10)
    let b = bigint.from_integer(3)
    let m = bigint.from_integer(7)
    testing.equal(bigint.to_string(zigcryptoapi.mod_add(a, b, m)), "6")
    testing.equal(bigint.to_string(zigcryptoapi.mod_pow(b, b, m)), "6")
    let oid = zigcryptoapi.oid_from_dot("1.2.840.113549")
    when oid is {
        Result.ok(value: ids) => {
            testing.equal(ids.length(), 4)
            testing.equal(zigcryptoapi.oid_to_dot(ids), "1.2.840.113549")
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(zigcryptoapi.parse_attribute([2, 5, 4, 3]), "commonName")
    testing.equal(zigcryptoapi.parse_attribute([2, 5, 4, 99]), "unknown")
    testing.equal(zigcryptoapi.parse_algorithm_category([1, 2, 840, 113549]), 1)
    testing.equal(zigcryptoapi.parse_algorithm_category([1, 3, 101, 112]), 3)
    print("zigcryptoapi probe ok")
}
