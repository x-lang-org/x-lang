import testing
import bytes
import zhashalg

function main() {
    let s1 = bytes.from_string("hello")
    testing.equal(zhashalg.adler32_permute(1, s1), 103547413)
    testing.equal(zhashalg.murmur2_64_hash(s1), 2762169579135187400)
    testing.equal(zhashalg.murmur2_64_hash_with_seed(s1, 42), -3164040023442515833)
    testing.equal(zhashalg.murmur2_64_hash_uint32(305419896), 3266066451463107719)
    testing.equal(zhashalg.murmur2_64_hash_uint64(1311768467463790320), -4179850245448402175)
    testing.equal(zhashalg.cityhash64_hash(s1), -5436999610281751320)
    testing.equal(zhashalg.cityhash64_hash_with_seed(s1, 12345), 273764445919477500)
    testing.equal(zhashalg.cityhash64_hash_with_seeds(s1, 111, 222), -7495473596780452534)
    let s2 = bytes.from_string("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    testing.equal(zhashalg.cityhash64_hash(s2), 4267410969091056035)
    let s3 = bytes.from_string("The quick brown fox jumps over the lazy dog and keeps running far away from the city")
    testing.equal(zhashalg.cityhash64_hash(s3), 1825218872201449676)
    testing.equal(zhashalg.hash_int(77), -965537172591410979)
    let st = zhashalg.crc_generic_init(3988292384, 4294967295, true, true, 4294967295)
    let st2 = zhashalg.crc_generic_update(st, s1)
    testing.equal(zhashalg.crc_generic_final(st2), 907060870)
    let z9 = bytes.from_string("123456789")
    testing.equal(zhashalg.crc_generic_final(zhashalg.crc_generic_update(st, z9)), 3421780262)
    let st_tf = zhashalg.crc_generic_init(3988292384, 4294967295, true, false, 4294967295)
    testing.equal(zhashalg.crc_generic_final(zhashalg.crc_generic_update(st_tf, s1)), 1634011244)
    let st_ft = zhashalg.crc_generic_init(3988292384, 4294967295, false, true, 4294967295)
    testing.equal(zhashalg.crc_generic_final(zhashalg.crc_generic_update(st_ft, s1)), 3165031576)
    let st_ff = zhashalg.crc_generic_init(3988292384, 4294967295, false, false, 4294967295)
    testing.equal(zhashalg.crc_generic_final(zhashalg.crc_generic_update(st_ff, s1)), 422667581)
    print("zhashalg ok")
}
