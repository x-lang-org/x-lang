import unicode_casetables
import errors
import testing
function main() {
    let cr = unicode_casetables.case_ranges()
    testing.equal(cr.length(), 278)
    testing.equal(unicode_casetables.apply_case(cr, 97, unicode_casetables.UPPER_CASE), 65)
    testing.equal(unicode_casetables.apply_case(cr, 65, unicode_casetables.LOWER_CASE), 97)
    // U+01C4/01C5/01C6 digraph uses UpperLower alternating range
    testing.is_true(cr.length() > 10)
    let tr = unicode_casetables.turkish_case()
    testing.equal(unicode_casetables.special_to_upper(tr, 105), 304)
    testing.equal(unicode_casetables.special_to_lower(tr, 73), 305)
    testing.equal(unicode_casetables.special_to_lower(tr, 304), 105)
    let az = unicode_casetables.azeri_case()
    testing.equal(unicode_casetables.special_to_upper(az, 105), 304)
    let aliases = unicode_casetables.category_aliases()
    testing.is_true(aliases.length() > 30)
    when unicode_casetables.lookup(aliases, "digit") is {
        Option.some(value: v) => { testing.equal(v, "Nd") }
        Option.none => { testing.fail("Digit alias missing") }
    }
    let props = unicode_casetables.properties()
    testing.is_true(props.length() > 30)
    let scripts = unicode_casetables.scripts()
    testing.is_true(scripts.length() > 150)
    let cats = unicode_casetables.categories()
    testing.equal(cats.length(), 38)
    print("unicode_casetables ok")
}
