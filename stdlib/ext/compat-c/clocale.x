// X standard library: C-style locale categories and localeconv (module
// clocale)
//
// X formatting and character classification are deliberately locale
// independent (Unicode 16.0.0 data tables, '.' decimal point, UTF-8).  This
// module exposes the C <locale.h> interface surface honestly: setlocale only
// accepts the portable "C"/"POSIX" locale (and the empty query), because X
// has no other locales; localeconv returns the fixed numeric punctuation of
// the C locale in an lconv-shaped record.

module clocale

import errors

constant CLOCALE_LC_ALL = 0
constant CLOCALE_LC_COLLATE = 1
constant CLOCALE_LC_CTYPE = 2
constant CLOCALE_LC_MONETARY = 3
constant CLOCALE_LC_NUMERIC = 4
constant CLOCALE_LC_TIME = 5

record Lconv {
    decimal_point: string,
    thousands_sep: string,
    grouping: string,
    int_curr_symbol: string,
    currency_symbol: string,
    mon_decimal_point: string,
    mon_thousands_sep: string,
    mon_grouping: string,
    positive_sign: string,
    negative_sign: string,
    int_frac_digits: integer,
    frac_digits: integer,
    p_cs_precedes: integer,
    p_sep_by_space: integer,
    n_cs_precedes: integer,
    n_sep_by_space: integer,
    p_sign_posn: integer,
    n_sign_posn: integer,
}

// Current active locale name.  X standard library code only implements the
// C locale; the query form returns "C".
constant CLOCALE_CURRENT: [string] = ["C"]

function clocale_locale_is_supported(name: string) -> boolean {
    if name == "C" or name == "POSIX" then {
        return true
    }
    if name == "C.UTF-8" or name == "C.utf8" or name == "UTF-8" then {
        return true
    }
    return false
}

function clocale_valid_category(category: integer) -> boolean {
    return category >= 0 and category <= 5
}

// C setlocale: category selects what is being changed, locale selects the new
// locale ("C", "POSIX", or a UTF-8 spelling accepted by X).  Passing the
// empty string queries the current locale; a null-like "none" option requests
// the environment default, which X treats as "C".
function clocale_setlocale(category: integer, locale: Option<string>) -> Result<string, Error> {
    if not clocale_valid_category(category) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "clocale.setlocale: invalid category"))
    }
    when locale is {
        Option.none => {
            if CLOCALE_CURRENT.length() > 0 then {
                return Result.ok(value: CLOCALE_CURRENT[0])
            }
            return Result.ok(value: "C")
        }
        Option.some(value: name) => {
            if name.length() == 0 then {
                if CLOCALE_CURRENT.length() > 0 then {
                    return Result.ok(value: CLOCALE_CURRENT[0])
                }
                return Result.ok(value: "C")
            }
            if not clocale_locale_is_supported(name) then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "clocale.setlocale: unsupported locale `" + name + "` (X provides the C/UTF-8 locale only)"))
            }
            return Result.ok(value: "C")
        }
    }
}

// C localeconv: the C locale numeric formatting conventions used by X.
function clocale_localeconv() -> Lconv {
    return Lconv(
        decimal_point: ".",
        thousands_sep: "",
        grouping: "",
        int_curr_symbol: "",
        currency_symbol: "",
        mon_decimal_point: "",
        mon_thousands_sep: "",
        mon_grouping: "",
        positive_sign: "",
        negative_sign: "",
        int_frac_digits: 127,
        frac_digits: 127,
        p_cs_precedes: 127,
        p_sep_by_space: 127,
        n_cs_precedes: 127,
        n_sep_by_space: 127,
        p_sign_posn: 127,
        n_sign_posn: 127)
}
