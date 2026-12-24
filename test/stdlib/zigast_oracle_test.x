import testing
import zigast

function main() {
    testing.is_true(zigast.parseAMPERSAND(" & x"))
    testing.is_false(zigast.parseAMPERSAND(" | x"))
    testing.is_true(zigast.parseKEYWORD_pub("pub fn"))
    testing.is_false(zigast.parseKEYWORD_pub("public"))
    testing.is_true(zigast.parseIDENTIFIER("hello"))
    testing.is_false(zigast.parseIDENTIFIER("const"))
    testing.is_true(zigast.parseNUMBERLITERAL("123"))
    testing.is_true(zigast.parseBUILTINIDENTIFIER("@import"))
    testing.is_true(zigast.parseIDENTIFIER("item"))
    testing.is_true(zigast.parseAMPERSANDEQUAL(" &="))
    testing.is_true(zigast.parseLARROW2PIPEEQUAL(" <<|="))
    testing.is_true(zigast.parseDOTASTERISK(" .*"))
    testing.is_true(zigast.parsekeyword("const"))
    testing.is_true(zigast.parseend_of_word(" "))
    testing.is_false(zigast.parseend_of_word("abc"))
    testing.is_true(zigast.parsebyte_order_mark("x") == false)
    print("zigast oracle ok")
}
