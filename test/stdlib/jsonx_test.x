import jsonx
import testing

function main() {
    testing.is_true(jsonx.is_number_formatted_like_integer("0"))
    testing.is_true(jsonx.is_number_formatted_like_integer("-42"))
    testing.is_true(jsonx.is_number_formatted_like_integer("123456"))
    testing.is_false(jsonx.is_number_formatted_like_integer("-"))
    testing.is_false(jsonx.is_number_formatted_like_integer("01"))
    testing.is_false(jsonx.is_number_formatted_like_integer("1.5"))
    testing.is_false(jsonx.is_number_formatted_like_integer("1e3"))
    testing.is_false(jsonx.is_number_formatted_like_integer("+1"))
    testing.is_false(jsonx.is_number_formatted_like_integer(""))
    print("jsonx ok")
}
