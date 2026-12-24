import testing
import zighashapi
import bytes
function main() {
    let h = zighashapi.murmur2_64(bytes.from_string("hello"))
    testing.equal(h, 2762169579135187400)
    testing.equal(zighashapi.murmur2_64(bytes.from_string("hello"), 0), 2191231550387646743)
    let a = zighashapi.adler_update(1, bytes.from_string("hello"))
    testing.equal(a, 103547413)
    let u = zighashapi.murmur2_u32(7)
    testing.equal(u, -529681894780669377)
    testing.equal(zighashapi.murmur2_u64(7), -3512213125234056719)
    let ih = zighashapi.int_hash(12345)
    testing.equal(ih, -5659436653043695294)
    print("zighashapi probe ok")
}
