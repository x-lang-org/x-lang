module std.unicode_test

import std.unicode
import testing

export function test_unicode_classification(t: &testing::T) {
    if not unicode::is_letter('A') or not unicode::is_letter('中') or unicode::is_letter('9') {
        t.Errorf("is_letter failed")
    }
    if not unicode::is_digit('7') or unicode::is_digit('a') {
        t.Errorf("is_digit failed")
    }
    if not unicode::is_space(' ') or not unicode::is_space('\n') or unicode::is_space('x') {
        t.Errorf("is_space failed")
    }
    if not unicode::is_upper('Q') or not unicode::is_lower('q') {
        t.Errorf("is_upper/is_lower failed")
    }
    if unicode::to_upper('g') != 'G' or unicode::to_lower('G') != 'g' {
        t.Errorf("to_upper/to_lower failed")
    }
}
