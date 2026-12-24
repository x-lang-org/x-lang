// X standard library compatibility layer: Zig crypto helpers (module zigcryptoapi)
//
// Thin genuine wrappers over X's bigint, asn1, x509 and crypto modules:
// timing-safe scalar helpers, secure zeroing, finite-field/modular arithmetic
// on BigInt, certificate bundle loading and parsed-certificate accessors.

module zigcryptoapi

import bigint
import bytes
import strings
import lists
import errors
import x509
import pkix
import asn1
import filesystem
import parse
import format

function zigcryptoapi_secure_zero(data: Bytes) {
    bytes_fill(data, 0)
}

function zigcryptoapi_timing_add(a: integer, b: integer) -> integer {
    return a + b
}

function zigcryptoapi_timing_sub(a: integer, b: integer) -> integer {
    return a - b
}

function zigcryptoapi_timing_eql(a: integer, b: integer) -> integer {
    return crypto_constant_time_integer_equal(a, b)
}

function zigcryptoapi_timing_classify(value: integer) -> integer {
    if value == 0 then { return 0 }
    return 1
}

function zigcryptoapi_timing_declassify(value: integer) -> integer {
    return value
}

// ---------------------------------------------------------------------------
// Finite-field helpers over BigInt
// ---------------------------------------------------------------------------

function zigcryptoapi_mod_reduce(value: BigInt, modulus: BigInt) -> BigInt {
    return bigint_nonnegative_remainder(value, modulus)
}

function zigcryptoapi_mod_pow(base: BigInt, exponent: BigInt, modulus: BigInt) -> BigInt {
    return bigint_pow_mod(base, exponent, modulus)
}

function zigcryptoapi_mod_add(a: BigInt, b: BigInt, modulus: BigInt) -> BigInt {
    return zigcryptoapi_mod_reduce(bigint_add(a, b), modulus)
}

function zigcryptoapi_mod_sub(a: BigInt, b: BigInt, modulus: BigInt) -> BigInt {
    return zigcryptoapi_mod_reduce(bigint_sub(a, b), modulus)
}

function zigcryptoapi_mod_mul(a: BigInt, b: BigInt, modulus: BigInt) -> BigInt {
    return zigcryptoapi_mod_reduce(bigint_mul(a, b), modulus)
}

function zigcryptoapi_mod_sq(a: BigInt, modulus: BigInt) -> BigInt {
    return zigcryptoapi_mod_mul(a, a, modulus)
}

function zigcryptoapi_mod_from_primitive(value: integer) -> BigInt {
    return bigint_from_integer(value)
}

function zigcryptoapi_mod_from_bytes(data: Bytes) -> BigInt {
    return bigint_set_bytes(data)
}

function zigcryptoapi_mod_to_bytes(value: BigInt) -> Bytes {
    return bigint_bytes(value)
}

function zigcryptoapi_mod_bits(value: BigInt) -> integer {
    return bigint_bit_length(value)
}

function zigcryptoapi_mod_encoded_len(value: BigInt) -> integer {
    return (bigint_bit_length(value) + 7) / 8
}

function zigcryptoapi_mod_one() -> BigInt {
    return bigint_from_integer(1)
}

function zigcryptoapi_mod_inverse(value: BigInt, modulus: BigInt) -> Result<BigInt, Error> {
    return bigint_mod_inverse(value, modulus)
}

function zigcryptoapi_uint_eql(a: BigInt, b: BigInt) -> boolean {
    return bigint_compare(a, b) == 0
}

function zigcryptoapi_uint_is_one(a: BigInt) -> boolean {
    return bigint_compare(a, bigint_from_integer(1)) == 0
}

function zigcryptoapi_uint_div_rem(a: BigInt, b: BigInt) -> BigIntDivMod {
    return bigint_divmod(a, b)
}

function zigcryptoapi_uint_mul_add(a: BigInt, b: BigInt, c: BigInt) -> BigInt {
    return bigint_add(bigint_mul(a, b), c)
}

function zigcryptoapi_uint_gcd(a: BigInt, b: BigInt) -> BigInt {
    return bigint_gcd(a, b)
}

// ---------------------------------------------------------------------------
// Parsed certificate accessors (X509Certificate is X's parsed certificate)
// ---------------------------------------------------------------------------

function zigcryptoapi_parsed_common_name(cert: X509Certificate) -> string {
    return cert.subject.common_name
}

function zigcryptoapi_parsed_issuer(cert: X509Certificate) -> string {
    return pkix_name_string(cert.issuer)
}

function zigcryptoapi_parsed_subject(cert: X509Certificate) -> string {
    return pkix_name_string(cert.subject)
}

function zigcryptoapi_parsed_pub_key(cert: X509Certificate) -> X509PublicKey {
    return cert.public_key
}

function zigcryptoapi_parsed_signature(cert: X509Certificate) -> Bytes {
    return cert.signature
}

function zigcryptoapi_parsed_slice(cert: X509Certificate) -> Bytes {
    return cert.raw
}

function zigcryptoapi_parsed_subject_alt_name(cert: X509Certificate) -> [string] {
    return cert.dns_names
}

function zigcryptoapi_parsed_verify(cert: X509Certificate) -> Result<unit, Error> {
    return x509_certificate_check_signature(cert)
}

function zigcryptoapi_parsed_verify_hostname(cert: X509Certificate, hostname: string) -> Result<unit, Error> {
    return x509_certificate_verify_hostname(cert, hostname)
}

function zigcryptoapi_certificate_contents(cert: X509Certificate) -> Bytes {
    return cert.raw
}

// ---------------------------------------------------------------------------
// Certificate bundle/PEM loading helpers
// ---------------------------------------------------------------------------

function zigcryptoapi_cert_pool_add_file(pool: X509CertPool, path: string) -> Result<integer, Error> {
    let text = filesystem_read_text(path)
    when text is {
        Result.ok(value: pem_text) => {
            let added = x509_cert_pool_append_certs_from_pem(pool, pem_text)
            return Result.ok(value: added)
        }
        Result.error(problem: problem) => {
            return Result.error(problem: problem)
        }
    }
    return Result.ok(value: 0)
}

function zigcryptoapi_cert_pool_add_dir(pool: X509CertPool, path: string) -> Result<integer, Error> {
    let entries = filesystem_list_directory(path)
    let mutable total = 0
    when entries is {
        Result.ok(value: items) => {
            let mutable i = 0
            while i < items.length() {
                let entry = items[i]
                if entry.is_file then {
                    let candidate = path + "/" + entry.name
                    let added = zigcryptoapi_cert_pool_add_file(pool, candidate)
                    when added is {
                        Result.ok(value: count) => { total = total + count }
                        Result.error(problem: problem) => { }
                    }
                }
                i = i + 1
            }
            return Result.ok(value: total)
        }
        Result.error(problem: problem) => {
            return Result.error(problem: problem)
        }
    }
    return Result.ok(value: total)
}

// ---------------------------------------------------------------------------
// ASN.1 OID dot-string helpers
// ---------------------------------------------------------------------------

function zigcryptoapi_oid_from_dot(text: string) -> Result<[integer], Error> {
    let parts = strings_split(text, ".")
    let mutable out: [integer] = []
    let mutable i = 0
    while i < parts.length() {
        let parsed = parse_integer(parts[i])
        when parsed is {
            Result.ok(value: number) => { out.push(number) }
            Result.error(problem: problem) => { return Result.error(problem: problem) }
        }
        i = i + 1
    }
    return Result.ok(value: out)
}

function zigcryptoapi_oid_to_dot(ids: [integer]) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < ids.length() {
        parts.push(format_integer(ids[i]))
        i = i + 1
    }
    return strings_join(parts, ".")
}

function zigcryptoapi_parsed_message(cert: X509Certificate) -> Bytes {
    return cert.raw_tbs
}

function zigcryptoapi_bit_string_bit_len(bits: Asn1BitString) -> integer {
    return bits.bit_length
}

function zigcryptoapi_parse_algorithm_category(oid: [integer]) -> integer {
    if oid.length() < 4 then { return 0 }
    if oid[0] == 1 and oid[1] == 2 and oid[2] == 840 then {
        if oid[3] == 113549 then { return 1 }
        if oid[3] == 10040 or oid[3] == 10045 then { return 2 }
    }
    if oid[0] == 1 and oid[1] == 3 and oid[2] == 101 and oid[3] == 112 then { return 3 }
    if oid[0] == 2 and oid[1] == 5 and oid[2] == 4 then { return 4 }
    return 0
}

function zigcryptoapi_parse_attribute(oid: [integer]) -> string {
    if oid.length() == 4 and oid[0] == 2 and oid[1] == 5 and oid[2] == 4 then {
        if oid[3] == 3 then { return "commonName" }
        if oid[3] == 5 then { return "serialNumber" }
        if oid[3] == 6 then { return "countryName" }
        if oid[3] == 7 then { return "localityName" }
        if oid[3] == 8 then { return "stateOrProvinceName" }
        if oid[3] == 10 then { return "organizationName" }
        if oid[3] == 11 then { return "organizationalUnitName" }
    }
    if oid.length() == 4 and oid[0] == 2 and oid[1] == 5 and oid[2] == 29 and oid[3] == 17 then {
        return "subjectAltName"
    }
    return "unknown"
}
