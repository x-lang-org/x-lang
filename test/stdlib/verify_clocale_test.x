import clocale
import errors
import testing

function expect_locale(category: integer, locale: Option<string>, expected: string) {
    when clocale.setlocale(category, locale) is {
        Result.ok(value: name) => { testing.equal(name, expected) }
        Result.error(problem: e) => { testing.fail("unexpected setlocale error: " + e.message) }
    }
}

function main() {
    testing.equal(clocale.LC_ALL, 0)
    testing.equal(clocale.LC_COLLATE, 1)
    testing.equal(clocale.LC_CTYPE, 2)
    testing.equal(clocale.LC_MONETARY, 3)
    testing.equal(clocale.LC_NUMERIC, 4)
    testing.equal(clocale.LC_TIME, 5)
    testing.equal(clocale.CURRENT.length(), 1)
    testing.equal(clocale.CURRENT[0], "C")
    testing.is_true(clocale.locale_is_supported("C"))
    testing.is_true(clocale.locale_is_supported("POSIX"))
    testing.is_true(clocale.locale_is_supported("C.UTF-8"))
    testing.is_true(clocale.locale_is_supported("C.utf8"))
    testing.is_true(clocale.locale_is_supported("UTF-8"))
    testing.is_false(clocale.locale_is_supported("en_US.UTF-8"))
    testing.is_false(clocale.locale_is_supported(""))
    testing.is_false(clocale.locale_is_supported("c"))
    testing.is_false(clocale.valid_category(-1))
    testing.is_true(clocale.valid_category(0))
    testing.is_true(clocale.valid_category(5))
    testing.is_false(clocale.valid_category(6))
    expect_locale(clocale.LC_ALL, Option.none, "C")
    expect_locale(clocale.LC_CTYPE, Option.some(value: ""), "C")
    expect_locale(clocale.LC_NUMERIC, Option.some(value: "C.UTF-8"), "C")
    expect_locale(clocale.LC_TIME, Option.some(value: "POSIX"), "C")
    let bad_category = clocale.setlocale(6, Option.some(value: "C"))
    testing.is_true(errors.is_kind(bad_category, ErrorKind.invalid_input))
    let bad_locale = clocale.setlocale(clocale.LC_ALL, Option.some(value: "fr_FR.UTF-8"))
    testing.is_true(errors.is_kind(bad_locale, ErrorKind.invalid_input))
    let lc = clocale.localeconv()
    testing.equal(lc.decimal_point, ".")
    testing.equal(lc.thousands_sep, "")
    testing.equal(lc.grouping, "")
    testing.equal(lc.int_curr_symbol, "")
    testing.equal(lc.currency_symbol, "")
    testing.equal(lc.mon_decimal_point, "")
    testing.equal(lc.mon_thousands_sep, "")
    testing.equal(lc.mon_grouping, "")
    testing.equal(lc.positive_sign, "")
    testing.equal(lc.negative_sign, "")
    testing.equal(lc.int_frac_digits, 127)
    testing.equal(lc.frac_digits, 127)
    testing.equal(lc.p_cs_precedes, 127)
    testing.equal(lc.p_sep_by_space, 127)
    testing.equal(lc.n_cs_precedes, 127)
    testing.equal(lc.n_sep_by_space, 127)
    testing.equal(lc.p_sign_posn, 127)
    testing.equal(lc.n_sign_posn, 127)
    print("verify_clocale ok")
}
