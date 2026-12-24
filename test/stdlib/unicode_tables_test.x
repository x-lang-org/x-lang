import unicode_tables
import testing
function main() {
    let lu = unicode_tables.lu()
    testing.equal(lu.name, "Lu")
    testing.equal(lu.latin_offset, 3)
    testing.is_true(unicode_tables.table_contains(lu, 65))
    testing.is_false(unicode_tables.table_contains(lu, 97))
    testing.is_true(unicode_tables.table_contains(unicode_tables.latin(), 97))
    testing.is_true(unicode_tables.table_contains(unicode_tables.greek(), 945))
    testing.is_true(unicode_tables.table_contains(unicode_tables.han(), 0x4E00))
    testing.is_true(unicode_tables.table_contains(unicode_tables.white_space(), 32))
    testing.is_false(unicode_tables.table_contains(unicode_tables.white_space(), 65))
    testing.is_true(unicode_tables.table_contains(unicode_tables.deseret(), 0x10400))
    testing.is_false(unicode_tables.table_contains(unicode_tables.deseret(), 65))
    let tables = [unicode_tables.latin(), unicode_tables.greek()]
    testing.is_true(unicode_tables.in(945, tables))
    testing.is_true(unicode_tables.is_one_of(0x41, tables))
    testing.is_false(unicode_tables.in(0x4E00, tables))
    when unicode_tables.find("Arabic") is {
        Option.some(value: t) => { testing.is_true(unicode_tables.table_contains(t, 0x0627)) }
        Option.none => { testing.fail("Arabic missing") }
    }
    testing.is_none(unicode_tables.find("NotARealTable"))
    print("unicode_tables ok")
}
