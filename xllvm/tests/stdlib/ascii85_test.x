// ascii85 acceptance tests.
//
// The cases are Go's src/encoding/ascii85/ascii85_test.go tables: TestEncode,
// TestEncodeToString (the X convenience wrapper), TestDecode,
// TestDecodeString (the X convenience wrapper), TestDecodeCorrupt,
// TestDecoderInternalWhitespace (the whitespace-filtering rule, without a
// stream), TestBig, plus explicit coverage of the "<~" / "~>" wrapper bytes
// (which Go's Decode leaves to the caller) and the flush=false leftover rule.
// The stream tests (TestEncoder, TestEncoderBuffering, TestDecoder,
// TestDecoderBuffering) are deferred with NewEncoder/NewDecoder because
// xllvm has no io.Reader/io.Writer.
//
// Go's Decode returns (ndst, nsrc, error) and compares the error with
// CorruptInputError(offset); here ascii85_DecodeResult carries ndst, nsrc,
// err (null on success) and offset (-1 on success), so that is what this
// program asserts on.  Byte slices are [integer]; output is compared with the
// whitespace stripped (Go's strip85), because the reference encoding is
// wrapped at 80 columns.

import std.encoding.ascii85
import std.strings
import std.strconv
import std.errors

// ---- Go's pairs -- decoded, encoded --------------------------------------

const a85_big_decoded: string = "Man is distinguished, not only by his reason, but by this singular passion from other animals, which is a lust of the mind, that by a perseverance of delight in the continued and indefatigable generation of knowledge, exceeds the short vehemence of any carnal pleasure."

const a85_big_encoded: string = "9jqo^BlbD-BleB1DJ+*+F(f,q/0JhKF<GL>Cj@.4Gp$d7F!,L7@<6@)/0JDEF<G%<+EV:2F!,\n"
    + "O<DJ+*.@<*K0@<6L(Df-\\0Ec5e;DffZ(EZee.Bl.9pF\"AGXBPCsi+DGm>@3BB/F*&OCAfu2/AKY\n"
    + "i(DIb:@FD,*)+C]U=@3BN#EcYf8ATD3s@q?d$AftVqCh[NqF<G:8+EV:.+Cf>-FD5W8ARlolDIa\n"
    + "l(DId<j@<?3r@:F%a+D58'ATD4$Bl@l3De:,-DJs`8ARoFb/0JMK@qB4^F!,R<AKZ&-DfTqBG%G\n"
    + ">uD.RTpAKYo'+CT/5+Cei#DII?(E,9)oF*2M7/c\n"

// ---- helpers --------------------------------------------------------------

function a85_bytes_of(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function a85_text(a: [integer], off: integer, count: integer) -> string {
    return strings.from_bytes(a, off, count)
}

function a85_list(a: [integer]) -> string {
    let s = "[" + strconv.itoa(a.length()) + "]"
    let i = 0
    while i < a.length() {
        s = s + " " + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

function a85_same(a: [integer], b: [integer]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    let i = 0
    while i < a.length() {
        if a[i] != b[i] {
            return false
        }
        i = i + 1
    }
    return true
}

function a85_strip(s: string) -> string {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        let b = (s[i] as integer) & 0xFF
        if b > 32 {
            out.push(b)
        }
        i = i + 1
    }
    return a85_text(out, 0, out.length())
}

function a85_err_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.error()
}

function a85_zeroes(n: integer) -> [integer] {
    let a: [integer] = []
    let i = 0
    while i < n {
        a.push(0)
        i = i + 1
    }
    return a
}

// ---- TestEncode / TestEncodeToString ------------------------------------

function test_encode() {
    // pair 0: empty -> empty
    let empty: [integer] = []
    let e0 = ascii85.encode(a85_zeroes(1), 0, empty)
    if e0 != 0 {
        println("FAIL Encode(empty) = " + strconv.itoa(e0) + ", want 0")
    }

    // pair 1: the Wikipedia paragraph
    let src = a85_bytes_of(a85_big_decoded)
    let buf = a85_zeroes(ascii85.max_encoded_len(src.length()))
    let n = ascii85.encode(buf, 0, src)
    if a85_strip(a85_text(buf, 0, n)) != a85_strip(a85_big_encoded) {
        println("FAIL Encode(bigtest) length " + strconv.itoa(n))
    }
    if n > ascii85.max_encoded_len(src.length()) {
        println("FAIL Encode(bigtest) wrote " + strconv.itoa(n) + " > MaxEncodedLen " + strconv.itoa(ascii85.max_encoded_len(src.length())))
    }
    // 269 = 4*67 + 1: 67 five-symbol blocks plus a two-symbol tail = 337.
    if n != 337 {
        println("FAIL Encode(bigtest) n = " + strconv.itoa(n) + ", want 337")
    }
    let text = ascii85.encode_to_string(src)
    if a85_strip(text) != a85_strip(a85_big_encoded) {
        println("FAIL EncodeToString(bigtest) length " + strconv.itoa(string_length(text)))
    }

    // pair 2: a zero block shortens to 'z'
    let ztext = ascii85.encode_to_string([0, 0, 0, 0])
    if ztext != "z" {
        println("FAIL Encode(zero block) = " + strconv.quote(ztext))
    }
    // Five zeroes are one 'z' block plus a two-symbol one-byte tail.
    let five: [integer] = [0, 0, 0, 0, 0]
    if ascii85.encode_to_string(five) != "z!!" {
        println("FAIL Encode(five zeroes) = " + strconv.quote(ascii85.encode_to_string(five)))
    }

    // MaxEncodedLen's rounding: 0,1,2,3,4,5 -> 0,5,5,5,5,10
    let i = 0
    while i < 6 {
        let want = (i + 3) / 4 * 5
        if ascii85.max_encoded_len(i) != want {
            println("FAIL MaxEncodedLen(" + strconv.itoa(i) + ")")
        }
        i = i + 1
    }
    println("ok encode")
}

// ---- TestDecode / TestDecodeString --------------------------------------

function test_decode() {
    // Pair 0 (empty): flush leaves nsrc = len(src) = 0.
    let empty: [integer] = []
    let d0 = ascii85.decode(a85_zeroes(4), 0, empty, true)
    if d0.err != null || d0.ndst != 0 || d0.nsrc != 0 {
        println("FAIL Decode(empty) " + strconv.itoa(d0.ndst) + " " + strconv.itoa(d0.nsrc))
    }

    // Pair 1: the Wikipedia paragraph, in the exact wrapped form Go decodes.
    let src = a85_bytes_of(a85_big_encoded)
    let dst = a85_zeroes(4 * src.length())
    let r = ascii85.decode(dst, 0, src, true)
    if r.err != null {
        println("FAIL Decode(bigtest): " + a85_err_text(r.err))
    } else if r.nsrc != src.length() {
        println("FAIL Decode(bigtest) nsrc " + strconv.itoa(r.nsrc) + ", want " + strconv.itoa(src.length()))
    } else if r.ndst != string_length(a85_big_decoded) {
        println("FAIL Decode(bigtest) ndst " + strconv.itoa(r.ndst) + ", want " + strconv.itoa(string_length(a85_big_decoded)))
    } else {
        let cut: [integer] = []
        let i = 0
        while i < r.ndst {
            cut.push(dst[i])
            i = i + 1
        }
        if !a85_same(cut, a85_bytes_of(a85_big_decoded)) {
            println("FAIL Decode(bigtest) content differs at " + strconv.itoa(i))
        }
    }

    // Decode into a destination offset, leaving the prefix intact.
    let shifted: [integer] = [7, 7, 7]
    let k = 0
    while k < 4 * src.length() {
        shifted.push(0)
        k = k + 1
    }
    let sr = ascii85.decode(shifted, 3, src, true)
    if sr.err != null || shifted[0] != 7 || shifted[1] != 7 || shifted[2] != 7 {
        println("FAIL Decode-offset(bigtest) prefix or error " + a85_err_text(sr.err))
    } else {
        let scut: [integer] = []
        let j = 0
        while j < sr.ndst {
            scut.push(shifted[3 + j])
            j = j + 1
        }
        if !a85_same(scut, a85_bytes_of(a85_big_decoded)) {
            println("FAIL Decode-offset(bigtest) content differs")
        }
    }

    // Pair 2: "z" -> four zero bytes.
    let z_dst = a85_zeroes(4)
    let zr = ascii85.decode(z_dst, 0, a85_bytes_of("z"), true)
    if zr.err != null || zr.ndst != 4 || zr.nsrc != 1 || !a85_same(z_dst, [0, 0, 0, 0]) {
        println("FAIL Decode(z) " + strconv.itoa(zr.ndst) + " " + strconv.itoa(zr.nsrc) + " " + a85_list(z_dst))
    }

    // DecodeString wrappers agree with the direct call.
    let ds = ascii85.decode_string(a85_big_encoded)
    if ds.err != null || !a85_same(ds.value, a85_bytes_of(a85_big_decoded)) {
        println("FAIL DecodeString(bigtest) len " + strconv.itoa(ds.value.length()))
    }
    let zs = ascii85.decode_string("z")
    if zs.err != null || !a85_same(zs.value, [0, 0, 0, 0]) {
        println("FAIL DecodeString(z) = " + a85_list(zs.value))
    }
    println("ok decode")
}

// ---- TestDecodeCorrupt ---------------------------------------------------

function test_corrupt() {
    // (input, want offset)
    let inputs: [string] = ["v", "!z!!!!!!!!!"]
    let offsets: [integer] = [0, 1]
    let i = 0
    while i < inputs.length() {
        let src = a85_bytes_of(inputs[i])
        let dst = a85_zeroes(4 * src.length())
        let r = ascii85.decode(dst, 0, src, true)
        if r.err == null {
            println("FAIL corruption not detected in " + strconv.quote(inputs[i]))
        } else if r.offset != offsets[i] {
            println("FAIL corruption in " + strconv.quote(inputs[i]) + " at " + strconv.itoa(r.offset) + ", want " + strconv.itoa(offsets[i]))
        } else if strings.index(r.err.error(), "illegal ascii85 data at input byte ") < 0 {
            println("FAIL error text " + strconv.quote(r.err.error()))
        } else if r.ndst != 0 || r.nsrc != 0 {
            println("FAIL corrupt result " + strconv.itoa(r.ndst) + " " + strconv.itoa(r.nsrc))
        }
        i = i + 1
    }
    // The string wrapper reports the same offset and message.
    let sr = ascii85.decode_string("!z!!!!!!!!!")
    if sr.err == null || sr.offset != 1 || sr.value.length() != 0 {
        println("FAIL decode_string corrupt offset " + strconv.itoa(sr.offset))
    }
    println("ok corrupt table " + strconv.itoa(inputs.length()) + " rows")
}

// ---- the <~ ~> wrapper bytes --------------------------------------------

function test_wrappers() {
    // Go's Decode documents that "<~" and "~>" must be stripped by the
    // caller; the loop itself treats '<' (0x3c) as a data digit and '~'
    // (0x7e) as corrupt input.  A leading '<' therefore enters the data and
    // the '~' that follows is reported.
    let wrapped = a85_bytes_of("<~9jqo^BlbD-BleB1DJ+*+F(f,q~>")
    let dst = a85_zeroes(4 * wrapped.length())
    let r = ascii85.decode(dst, 0, wrapped, true)
    if r.err == null || r.offset != 1 {
        println("FAIL wrapper <~ offset " + strconv.itoa(r.offset))
    }
    let tilde_first = a85_bytes_of("~9jqo^BlbD-BleB1DJ+*+F(f,q")
    let r2 = ascii85.decode(a85_zeroes(4 * tilde_first.length()), 0, tilde_first, true)
    if r2.err == null || r2.offset != 0 {
        println("FAIL wrapper ~ offset " + strconv.itoa(r2.offset))
    }
    // Unwrapped data (what the caller is expected to pass) decodes.
    let plain = a85_bytes_of("9jqo^BlbD-BleB1DJ+*+F(f,q")
    let r3 = ascii85.decode(a85_zeroes(4 * plain.length()), 0, plain, true)
    if r3.err != null || r3.ndst != 20 || r3.nsrc != 25 {
        println("FAIL unwrapped " + strconv.itoa(r3.ndst) + " " + strconv.itoa(r3.nsrc))
    }
    println("ok wrappers")
}

// ---- flush=false leftover rule ------------------------------------------

function test_no_flush() {
    // Without flush a 5-symbol block is required; 4 digits stay buffered.
    let part = a85_bytes_of("9jqo")
    let r = ascii85.decode(a85_zeroes(16), 0, part, false)
    if r.err != null || r.ndst != 0 || r.nsrc != 0 {
        println("FAIL no-flush partial " + strconv.itoa(r.ndst) + " " + strconv.itoa(r.nsrc))
    }
    // A complete block is emitted even without flush.
    let full = a85_bytes_of("9jqo^")
    let f = ascii85.decode(a85_zeroes(16), 0, full, false)
    if f.err != null || f.ndst != 4 || f.nsrc != 5 {
        println("FAIL no-flush block " + strconv.itoa(f.ndst) + " " + strconv.itoa(f.nsrc))
    }
    // Two digits with flush produce one byte (Go pads the value with 'u').
    let two = a85_bytes_of("!!")
    let t = ascii85.decode(a85_zeroes(8), 0, two, true)
    if t.err != null || t.ndst != 1 || t.nsrc != 2 {
        println("FAIL flush two " + strconv.itoa(t.ndst) + " " + strconv.itoa(t.nsrc))
    }
    let out = a85_zeroes(8)
    let t2 = ascii85.decode(out, 0, two, true)
    println("two-digit byte = " + strconv.itoa(out[0]) + " ndst=" + strconv.itoa(t2.ndst))
    // A single dangling symbol is the one length error; Go reports it at
    // offset len(src), which is 1 for "!".
    let one = a85_bytes_of("!")
    let e = ascii85.decode(a85_zeroes(8), 0, one, true)
    if e.err == null || e.offset != 1 {
        println("FAIL dangling symbol offset " + strconv.itoa(e.offset))
    }
    println("dangling err=" + a85_err_text(e.err))
    println("ok flush rules")
}

// ---- TestDecoderInternalWhitespace --------------------------------------

function test_whitespace() {
    // 2048 spaces followed by "z": the spaces are filtered, "z" decodes.
    let s = ""
    let i = 0
    while i < 2048 {
        s = s + " "
        i = i + 1
    }
    let ds = ascii85.decode_string(s + "z")
    if ds.err != null || !a85_same(ds.value, [0, 0, 0, 0]) {
        println("FAIL whitespace decode = " + a85_list(ds.value))
    }
    // The same bytes through Decode: nsrc counts the whole input on flush.
    let src = a85_bytes_of(s + "z")
    let r = ascii85.decode(a85_zeroes(8), 0, src, true)
    if r.err != null || r.ndst != 4 || r.nsrc != 2049 {
        println("FAIL whitespace nsrc " + strconv.itoa(r.nsrc) + " ndst " + strconv.itoa(r.ndst))
    }
    println("ok whitespace")
}

// ---- TestBig -------------------------------------------------------------

function test_big() {
    let alpha = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    let n = 3 * 1000 + 1
    let raw: [integer] = []
    let i = 0
    while i < n {
        raw.push((alpha[i % string_length(alpha)] as integer) & 0xFF)
        i = i + 1
    }
    let text = ascii85.encode_to_string(raw)
    // 3001 = 4*750 + 1: 750 full blocks plus a two-symbol tail.
    if string_length(text) != 750*5 + 2 {
        println("FAIL big encoded length " + strconv.itoa(string_length(text)) + ", want " + strconv.itoa(750*5 + 2))
    }
    if string_length(text) > ascii85.max_encoded_len(n) {
        println("FAIL big encoded length over MaxEncodedLen")
    }
    let back = ascii85.decode_string(text)
    if back.err != null || !a85_same(back.value, raw) {
        println("FAIL big round trip len " + strconv.itoa(back.value.length()))
    }
    // Encode into a destination offset, then decode from an offset.
    let padded: [integer] = [7, 7, 7]
    let size = ascii85.max_encoded_len(n)
    i = 0
    while i < size {
        padded.push(0)
        i = i + 1
    }
    let wrote = ascii85.encode(padded, 3, raw)
    if wrote != string_length(text) || padded[0] != 7 || padded[1] != 7 || padded[2] != 7 {
        println("FAIL big offset encode")
    }
    println("ok big")
}

function main() -> integer {
    test_encode()
    test_decode()
    test_corrupt()
    test_wrappers()
    test_no_flush()
    test_whitespace()
    test_big()
    0
}
