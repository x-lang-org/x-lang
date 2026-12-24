import testing
import bytes
import ztzalg

function append_u32_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}
function append_header(out: Bytes, version_code: integer, timecnt: integer, typecnt: integer, charcnt: integer) {
    bytes.append_string(out, "TZif")
    bytes.append(out, version_code)
    let mutable i = 0
    while i < 15 { bytes.append(out, 0); i = i + 1 }
    append_u32_be(out, 0)
    append_u32_be(out, 0)
    append_u32_be(out, 0)
    append_u32_be(out, timecnt)
    append_u32_be(out, typecnt)
    append_u32_be(out, charcnt)
}
function append_ttinfo(out: Bytes, utoff: integer, isdst: integer, abbr: integer) {
    append_u32_be(out, utoff)
    bytes.append(out, isdst)
    bytes.append(out, abbr)
}
function main() {
    let data = bytes.new()
    append_header(data, 50, 1, 1, 4)
    append_u32_be(data, 0)
    bytes.append(data, 0)
    append_ttinfo(data, 3600, 0, 0)
    bytes.append_string(data, "UTC\0")
    append_header(data, 50, 1, 1, 4)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    append_ttinfo(data, 3600, 0, 0)
    bytes.append_string(data, "UTC\0")
    let res = ztzalg.tz_parse(data)
    when res is {
        Result.ok(value: tz) => {
            testing.equal(tz.version, "2")
            testing.equal(tz.transition_times.length(), 1)
            testing.equal(tz.types.length(), 1)
            testing.equal(tz.types[0].utoff, 3600)
            testing.equal(tz.abbrev, "UTC\0")
        }
        Result.error(problem: e) => { testing.fail("tz parse failed: " + e.message) }
    }
    print("ztzalg ok")
}
