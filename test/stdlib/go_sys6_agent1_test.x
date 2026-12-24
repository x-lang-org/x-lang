import bigint
import bigx
import bytes
import dwarf
import errors
import goimporter
import gotoken
import gotypes
import goregexp
import guuid
import list
import macho
import mlkem
import mlkemtest
import pe
import rsub
import rsyn
import testing
import zip

function sys6_lookup(path: string) -> Result<string, Error> {
    if path == "example/pkg" then {
        return Result.ok(value: "package example\nfunc Add(a int) int {{ return a }}\ntype T struct {{ X int }}\n")
    }
    return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "missing " + path))
}

function test_mlkemtest() {
    let mutable seed = bytes.new()
    let mutable i = 0
    while i < 64 {
        bytes.append(seed, (i * 7 + 3) & 255)
        i += 1
    }
    let mutable random = bytes.new()
    let mutable j = 0
    while j < 32 {
        bytes.append(random, j)
        j += 1
    }
    when mlkem.new_decapsulation_key768(seed) is {
        Result.ok(value: dk) => {
            let ek = mlkem.decapsulation_key768_encapsulation_key(dk)
            when mlkemtest.encapsulate768(ek, random) is {
                Result.ok(value: pair) => {
                    let (shared, ciphertext) = pair
                    testing.equal(bytes.length(shared), 32, "768 shared key length")
                    testing.equal(bytes.length(ciphertext), 1088, "768 ciphertext length")
                    when mlkem.decapsulation_key768_decapsulate(dk, ciphertext) is {
                        Result.ok(value: recovered) => {
                            testing.is_true(bytes.equal(recovered, shared), "768 deterministic decapsulation matches")
                        }
                        Result.error(problem: e) => { testing.fail("768 decapsulate: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("768 encapsulate: " + e.message) }
            }
            let mutable bad_random = bytes.new()
            bytes.append(bad_random, 1)
            when mlkemtest.encapsulate768(ek, bad_random) is {
                Result.ok(value: ignored) => { testing.fail("768 accepted short randomness") }
                Result.error(problem: e) => { testing.is_true(true) }
            }
        }
        Result.error(problem: e) => { testing.fail("768 keygen: " + e.message) }
    }
    when mlkem.new_decapsulation_key1024(seed) is {
        Result.ok(value: dk) => {
            let ek = mlkem.decapsulation_key1024_encapsulation_key(dk)
            when mlkemtest.encapsulate1024(ek, random) is {
                Result.ok(value: pair) => {
                    let (shared, ciphertext) = pair
                    testing.equal(bytes.length(shared), 32, "1024 shared key length")
                    testing.equal(bytes.length(ciphertext), 1568, "1024 ciphertext length")
                    when mlkem.decapsulation_key1024_decapsulate(dk, ciphertext) is {
                        Result.ok(value: recovered) => {
                            testing.is_true(bytes.equal(recovered, shared), "1024 deterministic decapsulation matches")
                        }
                        Result.error(problem: e) => { testing.fail("1024 decapsulate: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("1024 encapsulate: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("1024 keygen: " + e.message) }
    }
}

function test_goimporter() {
    let lookup = function(p: string) -> Result<string, Error> { return sys6_lookup(p) }
    let imp = goimporter.for_compiler(gotoken.new_file_set(), "gc", lookup)
    testing.equal(goimporter.compiler_string(imp), "gc", "importer compiler recorded")
    when goimporter.import(imp, "example/pkg") is {
        Result.ok(value: pkg) => {
            testing.equal(pkg.path, "example/pkg", "imported package path")
            testing.equal(gotypes.package_name(pkg), "example", "imported package name")
            let names = gotypes.scope_names(gotypes.package_scope(pkg))
            testing.is_true(names.length() >= 2, "package declarations recorded")
        }
        Result.error(problem: e) => { testing.fail("import failed: " + e.message) }
    }
    when goimporter.import(imp, "missing/pkg") is {
        Result.ok(value: ignored) => { testing.fail("missing import succeeded") }
        Result.error(problem: e) => { testing.is_true(true) }
    }
    let def = goimporter.default()
    testing.equal(goimporter.compiler_string(def), "gc", "default importer compiler")
    let src = goimporter.for("source", lookup)
    testing.equal(src.compiler, "source", "source importer")
}

function test_regex_and_misc() {
    when rsyn.parse("ab*c") is {
        Result.ok(value: re) => {
            when rsyn.compile(re) is {
                Result.ok(value: prog) => {
                    testing.is_true(prog.start >= 0, "prog start")
                    testing.is_true(prog.inst.length() > 0, "prog instruction count")
                    testing.is_true(prog.num_cap >= 0, "prog num cap")
                    let (prefix, complete) = rsyn.prog_prefix(prog)
                    testing.equal(prefix, "a", "prog prefix")
                    testing.is_false(complete, "prog not complete literal")
                    testing.is_true(rsyn.prog_string(prog).length() > 0, "prog string")
                    testing.is_true(rsyn.inst_string(prog.inst[0]).length() > 0, "inst string")
                    testing.is_true(rsyn.prog_start_cond(prog) >= 0, "prog start condition")
                }
                Result.error(problem: e) => { testing.fail("rsyn compile: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("rsyn parse: " + e.message) }
    }
    when rsyn.parse("a") is {
        Result.ok(value: literal_re) => {
            let rune0 = rsyn.regexp_rune0(literal_re)
            testing.equal(rune0.length(), 1, "literal rune0 present")
            testing.equal(rune0[0], 97, "literal rune0 value")
        }
        Result.error(problem: e) => { testing.fail("rsyn parse literal: " + e.message) }
    }
    when rsyn.parse("(a)") is {
        Result.ok(value: group_re) => {
            let sub0 = rsyn.regexp_sub0(group_re)
            when sub0 is {
                Option.some(value: s0) => { testing.is_true(s0.op >= 0, "sub0 op") }
                Option.none => { testing.fail("sub0 missing") }
            }
        }
        Result.error(problem: e) => { testing.fail("rsyn parse group: " + e.message) }
    }
    let rx = goregexp.compile("(a+)(b)")
    let groups = rsub.find_string_submatch(rx, "xaab")
    testing.equal(groups.length(), 3, "submatch group count")
    testing.equal(groups[0], "aab", "submatch full")
    testing.equal(groups[1], "aa", "submatch group 1")
    testing.equal(groups[2], "b", "submatch group 2")
    let indices = rsub.find_string_submatch_index(rx, "xaab")
    testing.equal(indices.length(), 6, "submatch index length")
    testing.equal(indices[0], 1, "submatch start")
    testing.equal(indices[1], 4, "submatch end")

    let u = guuid.must_parse("6ba7b810-9dad-11d1-80b4-00c04fd430c8")
    testing.equal(guuid.string(u), "6ba7b810-9dad-11d1-80b4-00c04fd430c8", "uuid string")
    testing.equal(guuid.compare(guuid.nil(), guuid.nil()), 0, "uuid nil compare")
    testing.equal(guuid.compare(guuid.max(), u), 1, "uuid max compare")
    testing.equal(guuid.string(guuid.new()).length(), 36, "uuid new length")
    testing.equal(guuid.string(guuid.new_v4()).length(), 36, "uuid v4 length")

    let value = bigint.parse("-42")
    let enc = bigx.gob_encode(value)
    when bigx.gob_decode(enc) is {
        Result.ok(value: back) => { testing.equal(bigint.to_string(back), "-42", "big gob roundtrip") }
        Result.error(problem: e) => { testing.fail("big gob decode") }
    }

    let elem = ListElement(value: 7)
    testing.equal(elem.value, 7, "list element value")
    let mutable l = list.new()
    let pushed = list.push_back(l, 5)
    testing.equal(pushed.value, 5, "list push value")
    testing.equal(list.len(l), 1, "list length")

    let mutable writer = zip.new_writer()
    zip.writer_create(writer, "a.txt", bytes.from_string("hello"))
    when zip.writer_close(writer) is {
        Result.ok(value: archive) => {
            when zip.new_reader(archive) is {
                Result.ok(value: reader) => {
                    testing.equal(reader.files.length(), 1, "zip reader files")
                    testing.equal(bytes.length(zip.reader_reader(reader)), bytes.length(archive), "zip reader archive")
                    let header = reader.files[0].file_header
                    testing.is_true(zip.file_header_mod_time(header).length() > 0, "zip modified time")
                }
                Result.error(problem: e) => { testing.fail("zip reader: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("zip writer close: " + e.message) }
    }

    testing.equal(macho.reloc_arm_string(5), "ARM_RELOC_BR24", "macho reloc string")
    testing.equal(macho.reloc_generic_string(1), "GENERIC_RELOC_PAIR", "macho generic reloc string")
    let msym = MachoNlist(name: "sym", type_value: 14, sect: 1, desc: 0, value: 4096)
    testing.equal(msym.name, "sym", "macho symbol name")
    testing.equal(msym.value, 4096, "macho symbol value")
    let perr = PeFormatError(offset: 4, message: "bad")
    testing.equal(pe.format_error_string(perr), "bad in record at byte 4", "pe format error")
    let dtype = DwarfType(offset: 0, tag: 0, name: "int", byte_size: 4, text: "", type_offset: 0)
    testing.equal(dwarf.type_size(dtype), 4, "dwarf type size")
    testing.equal(dwarf.type_string(dtype), "int", "dwarf type string")
}

function main() {
    test_mlkemtest()
    test_goimporter()
    test_regex_and_misc()
    print("go_sys6 ok")
}
