// X standard library: ASN.1 DER, PEM, and X.509 certificates (module x509)
//
// Implements DER TLV parsing/encoding, PEM decoding/encoding, X.509
// certificate, CSR, CRL, SPKI and PKCS#1/PKCS#8 private key parsing,
// certificate pool management, hostname and chain verification for Ed25519,
// ECDSA (P-256/P-384/P-521) and RSA PKCS#1 v1.5 / RSA-PSS signatures.

module x509

import aes
import base64
import bigint
import bytes
import crypto
import cstdlib
import des
import ecdsa
import ed25519
import elliptic
import errors
import hex
import netip
import os
import parse
import pkix
import lists
import rsa
import strings
import unicode
import winffi

constant X509_SHA1_WITH_RSA = "SHA1-RSA"
constant X509_SHA256_WITH_RSA = "SHA256-RSA"
constant X509_SHA384_WITH_RSA = "SHA384-RSA"
constant X509_SHA512_WITH_RSA = "SHA512-RSA"
constant X509_ECDSA_WITH_SHA256 = "ECDSA-SHA256"
constant X509_ED25519 = "Ed25519"
constant X509_PURE_ED25519 = "Ed25519"
constant X509_RSA = "RSA"
constant X509_DSA = "DSA"
constant X509_ECDSA = "ECDSA"
constant X509_KEY_USAGE_DIGITAL_SIGNATURE = 1
constant X509_KEY_USAGE_CONTENT_COMMITMENT = 2
constant X509_KEY_USAGE_KEY_ENCIPHERMENT = 4
constant X509_KEY_USAGE_DATA_ENCIPHERMENT = 8
constant X509_KEY_USAGE_KEY_AGREEMENT = 16
constant X509_KEY_USAGE_CERT_SIGN = 32
constant X509_KEY_USAGE_CRL_SIGN = 64
constant X509_KEY_USAGE_ENCIPHER_ONLY = 128
constant X509_KEY_USAGE_DECIPHER_ONLY = 256
constant X509_EXT_KEY_USAGE_ANY = 0
constant X509_EXT_KEY_USAGE_SERVER_AUTH = 1
constant X509_EXT_KEY_USAGE_CLIENT_AUTH = 2
constant X509_EXT_KEY_USAGE_CODE_SIGNING = 3
constant X509_EXT_KEY_USAGE_EMAIL_PROTECTION = 4
constant X509_EXT_KEY_USAGE_IPSEC_END_SYSTEM = 5
constant X509_EXT_KEY_USAGE_IPSEC_TUNNEL = 6
constant X509_EXT_KEY_USAGE_IPSEC_USER = 7
constant X509_EXT_KEY_USAGE_TIME_STAMPING = 8
constant X509_EXT_KEY_USAGE_OCSP_SIGNING = 9
constant X509_EXT_KEY_USAGE_MICROSOFT_SERVER_GATED_CRYPTO = 10
constant X509_EXT_KEY_USAGE_NETSCAPE_SERVER_GATED_CRYPTO = 11
constant X509_EXT_KEY_USAGE_MICROSOFT_COMMERCIAL_CODE_SIGNING = 12
constant X509_EXT_KEY_USAGE_MICROSOFT_KERNEL_CODE_SIGNING = 13
constant X509_SIG_MD2_WITH_RSA = "MD2-RSA"
constant X509_SIG_MD5_WITH_RSA = "MD5-RSA"
constant X509_SIG_DSA_WITH_SHA1 = "DSA-SHA1"
constant X509_SIG_DSA_WITH_SHA256 = "DSA-SHA256"
constant X509_SIG_ECDSA_WITH_SHA1 = "ECDSA-SHA1"
constant X509_SIG_ECDSA_WITH_SHA384 = "ECDSA-SHA384"
constant X509_SIG_ECDSA_WITH_SHA512 = "ECDSA-SHA512"
constant X509_SIG_SHA256_WITH_RSA_PSS = "SHA256-RSAPSS"
constant X509_SIG_SHA384_WITH_RSA_PSS = "SHA384-RSAPSS"
constant X509_SIG_SHA512_WITH_RSA_PSS = "SHA512-RSAPSS"
constant X509_PEM_CIPHER_DES = "DES-CBC"
constant X509_PEM_CIPHER_3DES = "DES-EDE3-CBC"
constant X509_PEM_CIPHER_AES128 = "AES-128-CBC"
constant X509_PEM_CIPHER_AES192 = "AES-192-CBC"
constant X509_PEM_CIPHER_AES256 = "AES-256-CBC"

alias X509KeyUsage = integer
alias X509ExtKeyUsage = integer
alias X509SignatureAlgorithm = string
alias X509PublicKeyAlgorithm = string
alias X509PEMCipher = integer
alias X509InvalidReason = integer

constant X509_PEMCIPHER_DES = 1
constant X509_PEMCIPHER_3DES = 2
constant X509_PEMCIPHER_AES128 = 3
constant X509_PEMCIPHER_AES192 = 4
constant X509_PEMCIPHER_AES256 = 5
constant X509_NOT_AUTHORIZED_TO_SIGN = 0
constant X509_EXPIRED = 1
constant X509_CA_NOT_AUTHORIZED_FOR_THIS_NAME = 2
constant X509_TOO_MANY_INTERMEDIATES = 3
constant X509_INCOMPATIBLE_USAGE = 4
constant X509_NAME_MISMATCH = 5
constant X509_NAME_CONSTRAINTS_WITHOUT_SANS = 6
constant X509_UNCONSTRAINED_NAME = 7
constant X509_TOO_MANY_CONSTRAINTS = 8
constant X509_CA_NOT_AUTHORIZED_FOR_EXT_KEY_USAGE = 9
constant X509_NO_VALID_CHAINS = 10
constant X509_MLDSA = "ML-DSA"
constant X509_MLDSA44 = "ML-DSA-44"
constant X509_MLDSA65 = "ML-DSA-65"
constant X509_MLDSA87 = "ML-DSA-87"
constant X509_UNKNOWN_PUBLIC_KEY_ALGORITHM = ""
constant X509_UNKNOWN_SIGNATURE_ALGORITHM = ""
constant X509_ERR_UNSUPPORTED_ALGORITHM = "x509: cannot verify signature: algorithm unimplemented"
constant X509_INCORRECT_PASSWORD_ERROR = "x509: decryption password incorrect"

record X509PolicyMapping {
    issuer_domain_policy: string,
    subject_domain_policy: string,
}

record X509OID {
    dotted: string,
}

record Asn1Node {
    data: Bytes,
    start: integer,
    content_start: integer,
    content_end: integer,
    end: integer,
    tag_class: integer,
    constructed: boolean,
    tag: integer,
}

record X509PublicKey {
    algorithm: string,
    oid: string,
    curve: string,
    raw: Bytes,
    rsa_n: BigInt,
    rsa_e: BigInt,
    ec_x: BigInt,
    ec_y: BigInt,
}

record X509Certificate {
    raw: Bytes,
    raw_tbs: Bytes,
    version: integer,
    serial_number: BigInt,
    signature_algorithm: string,
    public_key_algorithm: string,
    issuer: PkixName,
    subject: PkixName,
    issuer_raw: Bytes,
    subject_raw: Bytes,
    not_before: string,
    not_after: string,
    public_key: X509PublicKey,
    raw_spki: Bytes,
    raw_signature_algorithm: Bytes,
    signature: Bytes,
    extensions: [PkixExtension],
    extra_extensions: [PkixExtension],
    dns_names: [string],
    is_ca: boolean,
    basic_constraints_valid: boolean,
    subject_key_id: Bytes,
    authority_key_id: Bytes,
    key_usage: integer,
    email_addresses: [string],
    ip_addresses: [string],
    uris: [string],
    directory_names: [PkixName],
    ext_key_usage: [integer],
    unknown_ext_key_usage: [string],
    policies: [string],
    policy_identifiers: [string],
    policy_mappings: [X509PolicyMapping],
    inhibit_any_policy: integer,
    inhibit_any_policy_zero: boolean,
    inhibit_policy_mapping: integer,
    inhibit_policy_mapping_zero: boolean,
    require_explicit_policy: integer,
    require_explicit_policy_zero: boolean,
    max_path_len: integer,
    max_path_len_zero: boolean,
    permitted_dns_domains: [string],
    excluded_dns_domains: [string],
    permitted_email_addresses: [string],
    excluded_email_addresses: [string],
    permitted_uri_domains: [string],
    excluded_uri_domains: [string],
    permitted_ip_ranges: [string],
    excluded_ip_ranges: [string],
    permitted_dns_domains_critical: boolean,
    permitted_directory_names: [PkixName],
    excluded_directory_names: [PkixName],
    name_constraints_invalid: boolean,
    crl_distribution_points: [string],
    ocsp_server: [string],
    issuing_certificate_url: [string],
    unhandled_critical_extensions: [string],
}

record X509CertPool {
    certs: [X509Certificate],
}

record X509ChainSearchState {
    found: boolean,
    saw_complete: boolean,
    message: string,
    too_long: boolean,
}

record X509PemBlock {
    type_name: string,
    bytes: Bytes,
    headers: [[string]],
}

record X509PrivateKey {
    kind: string,
    rsa_key: RsaPrivateKey,
    ec_key: EcdsaPrivateKey,
    ed25519_seed: Bytes,
}

record X509CertificateRequest {
    raw: Bytes,
    raw_tbs: Bytes,
    version: integer,
    subject: PkixName,
    raw_subject: Bytes,
    public_key: X509PublicKey,
    raw_spki: Bytes,
    signature_algorithm: string,
    signature: Bytes,
    dns_names: [string],
    public_key_algorithm: string,
    raw_signature_algorithm: Bytes,
    attributes: [PkixAttributeTypeAndValueSET],
    email_addresses: [string],
    extensions: [PkixExtension],
    extra_extensions: [PkixExtension],
    ip_addresses: [string],
    uris: [string],
}

record X509VerifyOptions {
    dns_name: string,
    intermediates: X509CertPool,
    roots: X509CertPool,
    current_time: string,
    key_usages: [integer],
    max_constraint_comparisons: integer,
    certificate_policies: [X509OID],
}

record X509RevocationListEntry {
    serial_number: BigInt,
    revocation_time: string,
    extensions: [PkixExtension],
    extra_extensions: [PkixExtension],
    raw: Bytes,
    reason_code: integer,
}

record X509RevocationList {
    raw: Bytes,
    raw_tbs: Bytes,
    issuer: PkixName,
    raw_issuer: Bytes,
    signature_algorithm: string,
    raw_signature_algorithm: Bytes,
    signature: Bytes,
    this_update: string,
    next_update: string,
    revoked: [X509RevocationListEntry],
    extensions: [PkixExtension],
    extra_extensions: [PkixExtension],
    authority_key_id: Bytes,
    number: BigInt,
}

record X509CertificateInvalidError {
    cert: X509Certificate,
    reason: integer,
    detail: string,
}

record X509ConstraintViolationError {
}

record X509HostnameError {
    certificate: X509Certificate,
    host: string,
}

record X509InsecureAlgorithmError {
    algorithm: string,
}

record X509SystemRootsError {
    err: Option<Error>,
}

record X509UnhandledCriticalExtension {
}

record X509UnknownAuthorityError {
    cert: X509Certificate,
}

function x509_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function x509_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function x509_dummy_rsa_private() -> RsaPrivateKey {
    return rsa.private_key(rsa.public_key(bigint_from_integer(1), bigint_from_integer(1)), bigint_from_integer(0), bigint_from_integer(0), bigint_from_integer(0))
}

function x509_dummy_ec_private() -> EcdsaPrivateKey {
    let curve = elliptic.p256()
    let pub = ecdsa.public_key_from_point(curve, elliptic.point(curve.gx, curve.gy))
    return EcdsaPrivateKey(public_key: pub, d: bigint_from_integer(1))
}

function x509_dummy_public_key() -> X509PublicKey {
    return X509PublicKey(algorithm: "unknown", oid: "", curve: "", raw: bytes.new(), rsa_n: bigint_from_integer(0), rsa_e: bigint_from_integer(0), ec_x: bigint_from_integer(0), ec_y: bigint_from_integer(0))
}

function x509_dummy_private_key() -> X509PrivateKey {
    return X509PrivateKey(kind: "unknown", rsa_key: x509_dummy_rsa_private(), ec_key: x509_dummy_ec_private(), ed25519_seed: bytes.new())
}

function x509_dummy_certificate() -> X509Certificate {
    let mutable empty_ext: [PkixExtension] = []
    let mutable empty_dns: [string] = []
    let mutable empty_strs: [string] = []
    let mutable empty_ints: [integer] = []
    let mutable empty_maps: [X509PolicyMapping] = []
    let mutable empty_names: [PkixName] = []
    let mutable empty_directory_names: [PkixName] = []
    return X509Certificate(
        raw: bytes.new(),
        raw_tbs: bytes.new(),
        version: 3,
        serial_number: bigint_from_integer(0),
        signature_algorithm: "",
        public_key_algorithm: "",
        issuer: pkix.name_new(),
        subject: pkix.name_new(),
        issuer_raw: bytes.new(),
        subject_raw: bytes.new(),
        not_before: "",
        not_after: "",
        public_key: x509_dummy_public_key(),
        raw_spki: bytes.new(),
        raw_signature_algorithm: bytes.new(),
        signature: bytes.new(),
        extensions: empty_ext,
        extra_extensions: empty_ext,
        dns_names: empty_dns,
        is_ca: false,
        basic_constraints_valid: false,
        subject_key_id: bytes.new(),
        authority_key_id: bytes.new(),
        key_usage: 0,
        email_addresses: empty_strs,
        ip_addresses: empty_strs,
        uris: empty_strs,
        directory_names: empty_directory_names,
        ext_key_usage: empty_ints,
        unknown_ext_key_usage: empty_strs,
        policies: empty_strs,
        policy_identifiers: empty_strs,
        policy_mappings: empty_maps,
        inhibit_any_policy: 0,
        inhibit_any_policy_zero: false,
        inhibit_policy_mapping: 0,
        inhibit_policy_mapping_zero: false,
        require_explicit_policy: 0,
        require_explicit_policy_zero: false,
        max_path_len: 0,
        max_path_len_zero: false,
        permitted_dns_domains: empty_strs,
        excluded_dns_domains: empty_strs,
        permitted_email_addresses: empty_strs,
        excluded_email_addresses: empty_strs,
        permitted_uri_domains: empty_strs,
        excluded_uri_domains: empty_strs,
        permitted_ip_ranges: empty_strs,
        excluded_ip_ranges: empty_strs,
        permitted_dns_domains_critical: false,
        permitted_directory_names: empty_names,
        excluded_directory_names: empty_names,
        name_constraints_invalid: false,
        crl_distribution_points: empty_strs,
        ocsp_server: empty_strs,
        issuing_certificate_url: empty_strs,
        unhandled_critical_extensions: empty_strs)
}

// ------------------------------------------------------------- ASN.1 DER

function x509_der_node(data: Bytes, offset: integer) -> Result<Asn1Node, Error> {
    let count = bytes.length(data)
    if offset < 0 or offset >= count then {
        return Result.error(problem: x509_data_error("x509: truncated ASN.1 data"))
    }
    let first = bytes.at(data, offset) & 255
    let tag_class = first >> 6
    let constructed = (first & 32) != 0
    let low = first & 31
    let mutable pos = offset + 1
    let mutable tag = low
    if low == 31 then {
        tag = 0
        let mutable more = true
        while more {
            if pos >= count then {
                return Result.error(problem: x509_data_error("x509: truncated ASN.1 tag"))
            }
            let b = bytes.at(data, pos) & 255
            pos += 1
            tag = (tag << 7) | (b & 127)
            if (b & 128) == 0 then {
                more = false
            }
        }
    }
    if pos >= count then {
        return Result.error(problem: x509_data_error("x509: truncated ASN.1 length"))
    }
    let len_byte = bytes.at(data, pos) & 255
    pos += 1
    let mutable length = 0
    if len_byte < 128 then {
        length = len_byte
    } else {
        let n = len_byte & 127
        if n == 0 or n > 4 then {
            return Result.error(problem: x509_data_error("x509: unsupported ASN.1 length"))
        }
        let mutable k = 0
        while k < n {
            if pos >= count then {
                return Result.error(problem: x509_data_error("x509: truncated ASN.1 length"))
            }
            length = (length << 8) | (bytes.at(data, pos) & 255)
            pos += 1
            k += 1
        }
    }
    let end = pos + length
    if end > count or end < pos then {
        return Result.error(problem: x509_data_error("x509: ASN.1 value out of bounds"))
    }
    return Result.ok(value: Asn1Node(data: data, start: offset, content_start: pos, content_end: end, end: end, tag_class: tag_class, constructed: constructed, tag: tag))
}

function x509_der_raw(node: Asn1Node) -> Bytes {
    return bytes.slice(node.data, node.start, node.end)
}

function x509_der_content(node: Asn1Node) -> Bytes {
    return bytes.slice(node.data, node.content_start, node.content_end)
}

function x509_der_children(node: Asn1Node) -> Result<[Asn1Node], Error> {
    let mutable children: [Asn1Node] = []
    let mutable pos = node.content_start
    while pos < node.content_end {
        let child = x509_der_node(node.data, pos)
        when child is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: c) => {
                children.push(c)
                pos = c.end
            }
        }
    }
    return Result.ok(value: children)
}

function x509_der_expect(node: Asn1Node, tag_class: integer, tag: integer, constructed: boolean) -> Result<unit, Error> {
    if node.tag_class != tag_class or node.tag != tag or node.constructed != constructed then {
        return Result.error(problem: x509_data_error("x509: unexpected ASN.1 tag"))
    }
    return Result.ok(value: ())
}

function x509_der_oid(node: Asn1Node) -> Result<string, Error> {
    if node.tag_class != 0 or node.tag != 6 or node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected OBJECT IDENTIFIER"))
    }
    let count = node.content_end - node.content_start
    if count == 0 then {
        return Result.error(problem: x509_data_error("x509: empty OBJECT IDENTIFIER"))
    }
    let mutable pos = node.content_start
    let mutable out = new_string_builder()
    let mutable first = 0
    let mutable first_done = false
    while not first_done and pos < node.content_end {
        let b = bytes.at(node.data, pos) & 255
        pos += 1
        first = (first << 7) | (b & 127)
        if (b & 128) == 0 then {
            first_done = true
        }
    }
    if not first_done then {
        return Result.error(problem: x509_data_error("x509: truncated OBJECT IDENTIFIER"))
    }
    let mutable first_part = 0
    let mutable second_part = 0
    if first < 40 then {
        first_part = 0
        second_part = first
    } else if first < 80 then {
        first_part = 1
        second_part = first - 40
    } else {
        first_part = 2
        second_part = first - 80
    }
    out.append(string(first_part))
    out.append(".")
    out.append(string(second_part))
    while pos < node.content_end {
        let mutable value = 0
        let mutable done = false
        while not done and pos < node.content_end {
            let b = bytes.at(node.data, pos) & 255
            pos += 1
            value = (value << 7) | (b & 127)
            if (b & 128) == 0 then {
                done = true
            }
        }
        if not done then {
            return Result.error(problem: x509_data_error("x509: truncated OBJECT IDENTIFIER"))
        }
        out.append(".")
        out.append(string(value))
    }
    return Result.ok(value: out.to_string())
}

function x509_der_positive_bigint(node: Asn1Node) -> Result<BigInt, Error> {
    if node.tag_class != 0 or node.tag != 2 or node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected INTEGER"))
    }
    if node.content_start >= node.content_end then {
        return Result.error(problem: x509_data_error("x509: empty INTEGER"))
    }
    let first = bytes.at(node.data, node.content_start) & 255
    if (first & 128) != 0 then {
        return Result.error(problem: x509_data_error("x509: negative INTEGER"))
    }
    if node.content_end - node.content_start > 1  then {
        let second = bytes.at(node.data, node.content_start + 1) & 255
        if first == 0 and (second & 128) == 0 then {
            return Result.error(problem: x509_data_error("x509: non-minimal INTEGER"))
        }
    }
    return Result.ok(value: bigint_set_bytes(bytes.slice(node.data, node.content_start, node.content_end)))
}

function x509_der_integer_small(node: Asn1Node) -> Result<integer, Error> {
    let value = x509_der_positive_bigint(node)
    when value is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => {
            if node.content_end - node.content_start > 8 then {
                return Result.error(problem: x509_data_error("x509: INTEGER overflow"))
            }
            return Result.ok(value: bigint_to_integer(v))
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid INTEGER"))
}

function x509_der_text(node: Asn1Node) -> Result<string, Error> {
    let content = x509_der_content(node)
    let text = bytes.to_string(content)
    when text is {
        Result.ok(value: v) => { return Result.ok(value: v) }
        Result.error(problem: e) => { return Result.error(problem: x509_data_error("x509: invalid string value")) }
    }
    return Result.error(problem: x509_data_error("x509: invalid string value"))
}

function x509_der_boolean(node: Asn1Node) -> Result<boolean, Error> {
    if node.tag_class != 0 or node.tag != 1 or node.constructed or node.content_end - node.content_start != 1 then {
        return Result.error(problem: x509_data_error("x509: expected BOOLEAN"))
    }
    let value = bytes.at(node.data, node.content_start) & 255
    if value != 0 and value != 255 then {
        return Result.error(problem: x509_data_error("x509: invalid BOOLEAN encoding"))
    }
    return Result.ok(value: value != 0)
}

function x509_der_bit_string(node: Asn1Node) -> Result<Bytes, Error> {
    if node.tag_class != 0 or node.tag != 3 or node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected BIT STRING"))
    }
    if node.content_start >= node.content_end then {
        return Result.error(problem: x509_data_error("x509: empty BIT STRING"))
    }
    let unused = bytes.at(node.data, node.content_start) & 255
    if unused > 7 then {
        return Result.error(problem: x509_data_error("x509: invalid BIT STRING padding"))
    }
    if node.content_start + 1 >= node.content_end  then {
        if unused != 0  then {
            return Result.error(problem: x509_data_error("x509: invalid BIT STRING padding"))
        }
        return Result.ok(value: bytes.new())
    }
    if unused > 0  then {
        let last = bytes.at(node.data, node.content_end - 1) & 255
        let mask = (1 << unused) - 1
        if (last & mask) != 0 then {
            return Result.error(problem: x509_data_error("x509: non-zero BIT STRING padding bits"))
        }
    }
    return Result.ok(value: bytes.slice(node.data, node.content_start + 1, node.content_end))
}

function x509_der_bit_string_aligned(node: Asn1Node) -> Result<Bytes, Error> {
    if node.content_start >= node.content_end  then {
        return Result.error(problem: x509_data_error("x509: empty BIT STRING"))
    }
    if (bytes.at(node.data, node.content_start) & 255) != 0 then {
        return Result.error(problem: x509_data_error("x509: non-zero unused bits in BIT STRING"))
    }
    return x509_der_bit_string(node)
}

function x509_der_octet_string(node: Asn1Node) -> Result<Bytes, Error> {
    if node.tag_class != 0 or node.tag != 4 or node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected OCTET STRING"))
    }
    return Result.ok(value: x509_der_content(node))
}

function x509_format_time_digits(text: string, year_len: integer) -> Result<string, Error> {
    if year_len != 2 and year_len != 4 then {
        return Result.error(problem: x509_data_error("x509: unsupported time format"))
    }
    if text.length() < year_len + 10 then {
        return Result.error(problem: x509_data_error("x509: truncated time value"))
    }
    let mutable year = text[from 0 until year_len]
    if year_len == 2 then {
        let yy = x509_decimal(year)
        if yy >= 50 then {
            year = "19" + year
        } else {
            year = "20" + year
        }
    }
    let month = text[from year_len until year_len + 2]
    let day = text[from year_len + 2 until year_len + 4]
    let hour = text[from year_len + 4 until year_len + 6]
    let minute = text[from year_len + 6 until year_len + 8]
    let second = text[from year_len + 8 until year_len + 10]
    return Result.ok(value: year + "-" + month + "-" + day + "T" + hour + ":" + minute + ":" + second + "Z")
}

function x509_time_text_valid(text: string, year_len: integer) -> boolean {
    if year_len != 2 and year_len != 4 then {
        return false
    }
    let expected = year_len + 11
    if text.length() != expected then {
        return false
    }
    if text[expected - 1] != 'Z' then {
        return false
    }
    let mutable i = 0
    while i < expected - 1 {
        let code = text[i] as integer
        if code < 48 or code > 57 then {
            return false
        }
        i += 1
    }
    let month = x509_decimal(text[from year_len until year_len + 2])
    let day = x509_decimal(text[from year_len + 2 until year_len + 4])
    let hour = x509_decimal(text[from year_len + 4 until year_len + 6])
    let minute = x509_decimal(text[from year_len + 6 until year_len + 8])
    let second = x509_decimal(text[from year_len + 8 until year_len + 10])
    if month < 1 or month > 12 then {
        return false
    }
    if day < 1 or day > 31 then {
        return false
    }
    if hour > 23 or minute > 59 or second > 59 then {
        return false
    }
    return true
}

function x509_der_time(node: Asn1Node) -> Result<string, Error> {
    if node.tag_class != 0 or (node.tag != 23 and node.tag != 24) or node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected Time"))
    }
    let text = x509_der_text(node)
    when text is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: t) => {
            if node.tag == 23 then {
                if not x509_time_text_valid(t, 2) then {
                    return Result.error(problem: x509_data_error("x509: invalid UTCTime value"))
                }
                let digits = t[from 0 until 12]
                return x509_format_time_digits(digits, 2)
            }
            if not x509_time_text_valid(t, 4) then {
                return Result.error(problem: x509_data_error("x509: invalid GeneralizedTime value"))
            }
            let digits = t[from 0 until 14]
            return x509_format_time_digits(digits, 4)
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid Time"))
}

function x509_decimal(text: string) -> integer {
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code >= 48 and code <= 57 then {
            value = value * 10 + (code - 48)
        }
        i += 1
    }
    return value
}

// ------------------------------------------------------------- encoding

function x509_der_length_bytes(length: integer) -> Bytes {
    let out = bytes.new()
    if length < 128 then {
        bytes.append(out, length)
    } else {
        let mutable count = 1
        let mutable value = length
        while value >= 256 {
            value = value >> 8
            count += 1
        }
        bytes.append(out, 128 | count)
        let mutable shift = (count - 1) * 8
        while shift >= 0 {
            bytes.append(out, (length >> shift) & 255)
            shift -= 8
        }
    }
    return out
}

function x509_der_encode(tag_byte: integer, content: Bytes) -> Bytes {
    let out = bytes.new(1 + 5 + bytes.length(content))
    bytes.append(out, tag_byte & 255)
    bytes.append_bytes(out, x509_der_length_bytes(bytes.length(content)))
    bytes.append_bytes(out, content)
    return out
}

function x509_der_sequence(content: Bytes) -> Bytes {
    return x509_der_encode(48, content)
}

function x509_der_oid_encode(oid: string) -> Bytes {
    let mutable parts: [integer] = []
    let mutable current = 0
    let mutable index = 0
    while index <= oid.length() {
        if index == oid.length() or oid[index] == '.' then {
            parts.push(current)
            current = 0
        } else {
            let code = oid[index] as integer
            if code >= 48 and code <= 57 then {
                current = current * 10 + (code - 48)
            }
        }
        index += 1
    }
    let content = bytes.new()
    if parts.length() >= 2 then {
        let first = parts[0] * 40 + parts[1]
        if first == 0 then {
            bytes.append(content, 0)
        } else {
            let mutable first_tmp: [integer] = []
            let mutable first_value = first
            while first_value > 0 {
                first_tmp.push(first_value & 127)
                first_value = first_value >> 7
            }
            let mutable first_k = first_tmp.length() - 1
            while first_k >= 0 {
                let b = first_tmp[first_k]
                if first_k > 0 then {
                    bytes.append(content, 128 | b)
                } else {
                    bytes.append(content, b)
                }
                first_k -= 1
            }
        }
        let mutable p = 2
        while p < parts.length() {
            let value = parts[p]
            if value == 0 then {
                bytes.append(content, 0)
            } else {
                let mutable tmp: [integer] = []
                let mutable v = value
                while v > 0 {
                    tmp.push(v & 127)
                    v = v >> 7
                }
                let mutable k = tmp.length() - 1
                while k >= 0 {
                    let b = tmp[k]
                    if k > 0 then {
                        bytes.append(content, 128 | b)
                    } else {
                        bytes.append(content, b)
                    }
                    k -= 1
                }
            }
            p += 1
        }
    }
    return x509_der_encode(6, content)
}

function x509_der_integer_encode(value: BigInt) -> Bytes {
    if bigint_is_zero(value) then {
        return x509_der_encode(2, bytes.from_string("\x00"))
    }
    let raw = bigint_bytes(value)
    let content = bytes.new()
    if ((bytes.at(raw, 0) & 255) & 128) != 0 then {
        bytes.append(content, 0)
    }
    bytes.append_bytes(content, raw)
    return x509_der_encode(2, content)
}

function x509_der_null() -> Bytes {
    return x509_der_encode(5, bytes.new())
}

// ------------------------------------------------------------- PEM

function x509_pem_encode(block_type: string, der: Bytes) -> string {
    let encoded = base64.encode(der, Base64Alphabet.standard, true)
    let mutable out = new_string_builder()
    out.append("-----BEGIN ")
    out.append(block_type)
    out.append("-----\n")
    let mutable index = 0
    while index < encoded.length() {
        let mutable finish = index + 64
        if finish > encoded.length() then {
            finish = encoded.length()
        }
        out.append(encoded[from index until finish])
        out.append("\n")
        index += 64
    }
    out.append("-----END ")
    out.append(block_type)
    out.append("-----\n")
    return out.to_string()
}

function x509_pem_encode_headers(block_type: string, der: Bytes, headers: [[string]]) -> string {
    let encoded = base64.encode(der, Base64Alphabet.standard, true)
    let mutable out = new_string_builder()
    out.append("-----BEGIN ")
    out.append(block_type)
    out.append("-----\n")
    let mutable hi = 0
    while hi < headers.length() {
        if headers[hi].length() >= 2 then {
            out.append(headers[hi][0])
            out.append(": ")
            out.append(headers[hi][1])
            out.append("\n")
        }
        hi += 1
    }
    if headers.length() > 0 then {
        out.append("\n")
    }
    let mutable index = 0
    while index < encoded.length() {
        let mutable finish = index + 64
        if finish > encoded.length() then {
            finish = encoded.length()
        }
        out.append(encoded[from index until finish])
        out.append("\n")
        index += 64
    }
    out.append("-----END ")
    out.append(block_type)
    out.append("-----\n")
    return out.to_string()
}

function x509_pem_decode(text: string) -> Result<X509PemBlock, Error> {
    let marker = "-----BEGIN "
    let mutable begin_index = -1
    let mutable i = 0
    while i + marker.length() <= text.length() {
        if text[from i until i + marker.length()] == marker then {
            begin_index = i
            i = text.length()
        } else {
            i += 1
        }
    }
    if begin_index < 0 then {
        return Result.error(problem: x509_data_error("x509: no PEM block found"))
    }
    let mutable header_end = begin_index + marker.length()
    while header_end < text.length() and text[header_end] != '-' {
        header_end += 1
    }
    let type_name = text[from begin_index + marker.length() until header_end]
    let mutable body_start = header_end
    while body_start < text.length() and text[body_start] != '\n' {
        body_start += 1
    }
    body_start += 1
    let end_marker = "-----END " + type_name + "-----"
    let mutable end_index = -1
    let mutable j = body_start
    while j + end_marker.length() <= text.length() {
        if text[from j until j + end_marker.length()] == end_marker then {
            end_index = j
            j = text.length()
        } else {
            j += 1
        }
    }
    if end_index < 0 then {
        return Result.error(problem: x509_data_error("x509: PEM end marker missing"))
    }
    let mutable headers: [[string]] = []
    let mutable payload_start = body_start
    let mutable cursor = body_start
    let mutable scanning_headers = true
    while scanning_headers and cursor < end_index {
        let mutable line_end = cursor
        while line_end < end_index and text[line_end] != '\n' {
            line_end += 1
        }
        let mutable line = text[from cursor until line_end]
        if line.length() > 0 and line[line.length() - 1] == '\r' then {
            line = line[from 0 until line.length() - 1]
        }
        if line.length() == 0 then {
            payload_start = line_end + 1
            scanning_headers = false
        } else {
            let colon = strings.find(line, ":")
            when colon is {
                Option.some(value: pos) => {
                    let key = strings.trim(line[from 0 until pos])
                    let value = strings.trim(line[from pos + 1 until line.length()])
                    headers.push([key, value])
                    cursor = line_end + 1
                    payload_start = cursor
                }
                Option.none => {
                    scanning_headers = false
                }
            }
        }
    }
    let mutable cleaned = new_string_builder()
    let mutable k = payload_start
    while k < end_index {
        let ch = text[k]
        let code = ch as integer
        if code != 10 and code != 13 and code != 32 and code != 9 then {
            cleaned.append_char(ch)
        }
        k += 1
    }
    let decoded = base64.decode(cleaned.to_string(), Base64Alphabet.standard, true)
    when decoded is {
        Result.error(problem: e) => { return Result.error(problem: x509_data_error("x509: invalid PEM base64")) }
        Result.ok(value: data) => {
            return Result.ok(value: X509PemBlock(type_name: type_name, bytes: data, headers: headers))
        }
    }
    return Result.error(problem: x509_data_error("x509: PEM decode failed"))
}

// ------------------------------------------------------------- names / OIDs

function x509_signature_algorithm_name(oid: string) -> string {
    if oid == "1.3.101.112" then { return "Ed25519" }
    if oid == "1.2.840.10045.4.3.2" then { return "ECDSA-SHA256" }
    if oid == "1.2.840.10045.4.3.3" then { return "ECDSA-SHA384" }
    if oid == "1.2.840.10045.4.3.4" then { return "ECDSA-SHA512" }
    if oid == "1.2.840.10045.4.1" then { return "ECDSA-SHA1" }
    if oid == "1.2.840.113549.1.1.5" then { return "SHA1-RSA" }
    if oid == "1.2.840.113549.1.1.11" then { return "SHA256-RSA" }
    if oid == "1.2.840.113549.1.1.12" then { return "SHA384-RSA" }
    if oid == "1.2.840.113549.1.1.13" then { return "SHA512-RSA" }
    if oid == "1.2.840.113549.1.1.10" then { return "RSAPSS" }
    return oid
}

// Resolves a signature AlgorithmIdentifier (including RSASSA-PSS parameters
// per RFC 4055: hashAlgorithm, maskGenAlgorithm and saltLength) into one of
// the canonical names used by x509_verify_signature.  PSS defaults are
// SHA-1 with a 20-byte salt when the parameters field is absent.
function x509_signature_algorithm_from_alg(alg: PkixAlgorithmIdentifier) -> string {
    if alg.algorithm == "1.2.840.113549.1.1.10" then {
        let mutable hash_name = "SHA1"
        let mutable salt_len = 20
        if bytes.length(alg.parameters) > 0 then {
            let node = x509_der_node(alg.parameters, 0)
            when node is {
                Result.ok(value: n) => {
                    if n.tag_class != 0 or n.tag != 16 or not n.constructed or n.end != bytes.length(alg.parameters)  then {
                        hash_name = ""
                    } else {
                    let kids = x509_der_children(n)
                    when kids is {
                        Result.ok(value: fields) => {
                            let mutable i = 0
                            while i < fields.length() {
                                let f = fields[i]
                                let fc = x509_der_children(f)
                                when fc is {
                                    Result.ok(value: pair) => {
                                        if pair.length() >= 1 then {
                                            if f.tag_class == 2 and f.tag == 0 then {
                                                hash_name = ""
                                                let ha = x509_parse_algorithm(pair[0])
                                                when ha is {
                                                    Result.ok(value: h) => { hash_name = x509_sha_oid_name(h.algorithm) }
                                                    Result.error(problem: e) => { hash_name = "" }
                                                }
                                            }
                                            if f.tag_class == 2 and f.tag == 2 then {
                                                let iv = x509_der_integer_small(pair[0])
                                                when iv is {
                                                    Result.ok(value: v) => { salt_len = v }
                                                    Result.error(problem: e) => { hash_name = "" }
                                                }
                                            }
                                        } else {
                                            hash_name = ""
                                        }
                                    }
                                    Result.error(problem: e) => { hash_name = "" }
                                }
                                i += 1
                            }
                        }
                        Result.error(problem: e) => { hash_name = "" }
                    }
                    }
                }
                Result.error(problem: e) => { hash_name = "" }
            }
        }
        return x509_pss_algorithm_name(hash_name, salt_len)
    }
    return x509_signature_algorithm_name(alg.algorithm)
}

function x509_sha_oid_name(oid: string) -> string {
    if oid == "1.3.14.3.2.26" then { return "SHA1" }
    if oid == "2.16.840.1.101.3.4.2.1" then { return "SHA256" }
    if oid == "2.16.840.1.101.3.4.2.2" then { return "SHA384" }
    if oid == "2.16.840.1.101.3.4.2.3" then { return "SHA512" }
    return ""
}

function x509_sha_name_oid(name: string) -> string {
    if name == "SHA1" or name == "SHA-1" then { return "1.3.14.3.2.26" }
    if name == "SHA256" or name == "SHA-256" then { return "2.16.840.1.101.3.4.2.1" }
    if name == "SHA384" or name == "SHA-384" then { return "2.16.840.1.101.3.4.2.2" }
    if name == "SHA512" or name == "SHA-512" then { return "2.16.840.1.101.3.4.2.3" }
    return ""
}

// Prefix carrying the hash and salt length for an RSASSA-PSS signature
// algorithm name: "PSS-SHA256-32", "PSS-SHA384-48", ...  A bare "RSAPSS"
// (emitted by older parsers or hand-built DER without parameters) keeps the
// historical name and is verified with the SHA-256 default and automatic
// salt-length detection.
function x509_pss_algorithm_name(hash_name: string, salt_len: integer) -> string {
    let mutable label = ""
    if hash_name == "SHA256" or hash_name == "SHA-256" then { label = "SHA256" }
    if hash_name == "SHA384" or hash_name == "SHA-384" then { label = "SHA384" }
    if hash_name == "SHA512" or hash_name == "SHA-512" then { label = "SHA512" }
    if hash_name == "SHA1" or hash_name == "SHA-1" then { label = "SHA1" }
    if label.length() == 0 then { return "" }
    return "PSS-" + label + "-" + string(salt_len)
}

function x509_pss_parse_name(name: string) -> (string, integer) {
    if name == "RSAPSS" then { return ("SHA-256", RSA_PSS_SALT_LENGTH_AUTO) }
    let mutable rest = ""
    if strings.starts_with(name, "PSS-") then { rest = name[from 4 until name.length()] }
    if rest.length() == 0 then { return ("SHA-256", RSA_PSS_SALT_LENGTH_AUTO) }
    let dash = strings.find(rest, "-")
    when dash is {
        Option.some(value: idx) => {
            let hash_part = rest[from 0 until idx]
            let salt_part = rest[from idx + 1 until rest.length()]
            let mutable kind = "SHA-256"
            if hash_part == "SHA384" then { kind = "SHA-384" }
            if hash_part == "SHA512" then { kind = "SHA-512" }
            if hash_part == "SHA1" then { kind = "SHA-1" }
            let mutable salt = RSA_PSS_SALT_LENGTH_AUTO
            when parse_integer(salt_part) is {
                Result.ok(value: v) => { salt = v }
                Result.error(problem: e) => { }
            }
            return (kind, salt)
        }
        Option.none => { }
    }
    return ("SHA-256", RSA_PSS_SALT_LENGTH_AUTO)
}

function x509_public_key_algorithm_name(oid: string) -> string {
    if oid == "1.2.840.113549.1.1.1" then { return "RSA" }
    if oid == "1.2.840.10045.2.1" then { return "ECDSA" }
    if oid == "1.3.101.112" then { return "Ed25519" }
    return oid
}

function x509_parse_algorithm(node: Asn1Node) -> Result<PkixAlgorithmIdentifier, Error> {
    if node.tag_class != 0 or node.tag != 16 or not node.constructed then {
        return Result.error(problem: x509_data_error("x509: invalid AlgorithmIdentifier"))
    }
    let kids = x509_der_children(node)
    when kids is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: children) => {
            if children.length() < 1 or children.length() > 2 then {
                return Result.error(problem: x509_data_error("x509: invalid AlgorithmIdentifier"))
            }
            let oid = x509_der_oid(children[0])
            when oid is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: algorithm_oid) => {
                    let mutable parameters = bytes.new()
                    if children.length() > 1 then {
                        parameters = x509_der_raw(children[1])
                    }
                    return Result.ok(value: PkixAlgorithmIdentifier(algorithm: algorithm_oid, parameters: parameters))
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid AlgorithmIdentifier"))
}

function x509_parse_name(node: Asn1Node) -> Result<PkixName, Error> {
    if node.tag_class != 0 or node.tag != 16 or not node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected Name sequence"))
    }
    let mutable name = pkix.name_new()
    name.raw = x509_der_raw(node)
    let mutable attrs: [PkixAttributeTypeAndValue] = []
    let rdns = x509_der_children(node)
    when rdns is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sets) => {
            let mutable i = 0
            while i < sets.length() {
                if sets[i].tag_class != 0 or sets[i].tag != 17 or not sets[i].constructed then {
                    return Result.error(problem: x509_data_error("x509: expected RDN set"))
                }
                let atvs = x509_der_children(sets[i])
                when atvs is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: items) => {
                        let mutable j = 0
                        while j < items.length() {
                            if items[j].tag_class != 0 or items[j].tag != 16 or not items[j].constructed then {
                                return Result.error(problem: x509_data_error("x509: invalid RDN attribute"))
                            }
                            let pair = x509_der_children(items[j])
                            when pair is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: fields) => {
                                    if fields.length() != 2 then {
                                        return Result.error(problem: x509_data_error("x509: invalid RDN attribute"))
                                    }
                                    let oid_result = x509_der_oid(fields[0])
                                    let value_result = x509_der_text(fields[1])
                                    when oid_result is {
                                        Result.ok(value: attr_oid) => {
                                            when value_result is {
                                                Result.ok(value: attr_value) => {
                                                    let attr = PkixAttributeTypeAndValue(type: attr_oid, value: attr_value)
                                                    attrs.push(attr)
                                                    if attr_oid == pkix.OID_COMMON_NAME then { name.common_name = attr_value }
                                                    else { if attr_oid == pkix.OID_COUNTRY then { name.country = attr_value }
                                                    else { if attr_oid == pkix.OID_LOCALITY then { name.locality = attr_value }
                                                    else { if attr_oid == pkix.OID_PROVINCE then { name.province = attr_value }
                                                    else { if attr_oid == pkix.OID_ORGANIZATION then { name.organization = attr_value }
                                                    else { if attr_oid == pkix.OID_ORGANIZATIONAL_UNIT then { name.organizational_unit = attr_value }
                                                    else { if attr_oid == pkix.OID_SERIAL_NUMBER then { name.serial_number = attr_value }
                                                    else { if attr_oid == pkix.OID_STREET_ADDRESS then { name.street_address = attr_value }
                                                    else { if attr_oid == pkix.OID_POSTAL_CODE then { name.postal_code = attr_value } } } } } } } } }
                                                }
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                            }
                                        }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                            }
                            j += 1
                        }
                    }
                }
                i += 1
            }
        }
    }
    name.names = attrs
    return Result.ok(value: name)
}

// ------------------------------------------------------------- SPKI

function x509_ec_curve_from_oid(oid: string) -> string {
    if oid == "1.2.840.10045.3.1.7" then { return "P-256" }
    if oid == "1.3.132.0.34" then { return "P-384" }
    if oid == "1.3.132.0.35" then { return "P-521" }
    if oid == "1.3.132.0.33" then { return "P-224" }
    return ""
}

function x509_ec_curve_for_name(name: string) -> EllipticCurveParams {
    if name == "P-384" then { return elliptic.p384() }
    if name == "P-521" then { return elliptic.p521() }
    return elliptic.p256()
}

function x509_parse_spki(node: Asn1Node) -> Result<X509PublicKey, Error> {
    if node.tag_class != 0 or node.tag != 16 or not node.constructed then {
        return Result.error(problem: x509_data_error("x509: invalid SubjectPublicKeyInfo"))
    }
    let kids_result = x509_der_children(node)
    when kids_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: kids) => {
            if kids.length() != 2 then {
                return Result.error(problem: x509_data_error("x509: invalid SubjectPublicKeyInfo"))
            }
            let alg_result = x509_parse_algorithm(kids[0])
            when alg_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: alg) => {
                    let bits_result = x509_der_bit_string_aligned(kids[1])
                    when bits_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: bits) => {
                            let algorithm = x509_public_key_algorithm_name(alg.algorithm)
                            let mutable curve = ""
                            let mutable rsa_n = bigint_from_integer(0)
                            let mutable rsa_e = bigint_from_integer(0)
                            let mutable ec_x = bigint_from_integer(0)
                            let mutable ec_y = bigint_from_integer(0)
                            if algorithm == "RSA" or algorithm == "RSAPSS" then {
                                let rsa_node = x509_der_node(bits, 0)
                                when rsa_node is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: rn) => {
                                        if rn.tag_class != 0 or rn.tag != 16 or not rn.constructed or rn.end != bytes.length(bits) then {
                                            return Result.error(problem: x509_data_error("x509: invalid RSA public key"))
                                        }
                                        let rsa_kids = x509_der_children(rn)
                                        when rsa_kids is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: fields) => {
                                                if fields.length() != 2 then {
                                                    return Result.error(problem: x509_data_error("x509: invalid RSA public key"))
                                                }
                                                let n_res = x509_der_positive_bigint(fields[0])
                                                when n_res is {
                                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                                    Result.ok(value: nv) => {
                                                        if bigint_is_zero(nv) then {
                                                            return Result.error(problem: x509_data_error("x509: invalid RSA public key"))
                                                        }
                                                        rsa_n = nv
                                                    }
                                                }
                                                let e_res = x509_der_positive_bigint(fields[1])
                                                when e_res is {
                                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                                    Result.ok(value: ev) => {
                                                        if bigint_is_zero(ev) then {
                                                            return Result.error(problem: x509_data_error("x509: invalid RSA public key"))
                                                        }
                                                        rsa_e = ev
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            if algorithm == "ECDSA" then {
                                let mut_params = x509_der_node(alg.parameters, 0)
                                when mut_params is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: pnode) => {
                                        if pnode.end != bytes.length(alg.parameters) then {
                                            return Result.error(problem: x509_data_error("x509: invalid EC parameters"))
                                        }
                                        let curve_oid = x509_der_oid(pnode)
                                        when curve_oid is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: coid) => {
                                                curve = x509_ec_curve_from_oid(coid)
                                                if curve.length() == 0 then {
                                                    return Result.error(problem: x509_data_error("x509: unsupported elliptic curve"))
                                                }
                                                let mutable field_len = 32
                                                if curve == "P-384" then { field_len = 48 }
                                                if curve == "P-521" then { field_len = 66 }
                                                if curve == "P-224" then { field_len = 28 }
                                                if bytes.length(bits) != 1 + 2 * field_len or (bytes.at(bits, 0) & 255) != 4 then {
                                                    return Result.error(problem: x509_data_error("x509: invalid elliptic curve public key"))
                                                }
                                                ec_x = elliptic.to_big_be(bits, 1, field_len)
                                                ec_y = elliptic.to_big_be(bits, 1 + field_len, field_len)
                                            }
                                        }
                                    }
                                }
                            }
                            if algorithm == "Ed25519" and bytes.length(bits) != 32 then {
                                return Result.error(problem: x509_data_error("x509: invalid Ed25519 public key"))
                            }
                            return Result.ok(value: X509PublicKey(
                                algorithm: algorithm, oid: alg.algorithm, curve: curve, raw: bits,
                                rsa_n: rsa_n, rsa_e: rsa_e, ec_x: ec_x, ec_y: ec_y))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid SubjectPublicKeyInfo"))
}

function x509_parse_pkix_public_key(der: Bytes) -> Result<X509PublicKey, Error> {
    let node = x509_der_node(der, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => { return x509_parse_spki(root) }
    }
    return Result.error(problem: x509_data_error("x509: invalid public key"))
}

// ------------------------------------------------------------- extensions / certificate

function x509_parse_extensions(node: Asn1Node) -> Result<[PkixExtension], Error> {
    if node.tag_class != 0 or node.tag != 16 or not node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected Extensions sequence"))
    }
    let list = x509_der_children(node)
    when list is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: items) => {
            let mutable extensions: [PkixExtension] = []
            let mutable i = 0
            while i < items.length() {
                if items[i].tag_class != 0 or items[i].tag != 16 or not items[i].constructed then {
                    return Result.error(problem: x509_data_error("x509: invalid Extension"))
                }
                let fields_result = x509_der_children(items[i])
                when fields_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: fields) => {
                        if fields.length() < 2 or fields.length() > 3 then {
                            return Result.error(problem: x509_data_error("x509: invalid Extension"))
                        }
                        let oid_result = x509_der_oid(fields[0])
                        let mutable critical = false
                        let mutable value_index = 1
                        if fields.length() == 3 then {
                            let crit = x509_der_boolean(fields[1])
                            when crit is {
                                Result.ok(value: b) => { critical = b }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            value_index = 2
                        }
                        let value_result = x509_der_octet_string(fields[value_index])
                        when oid_result is {
                            Result.ok(value: oid) => {
                                let mutable duplicate = false
                                let mutable di = 0
                                while di < extensions.length() {
                                    if extensions[di].id == oid then { duplicate = true }
                                    di += 1
                                }
                                if duplicate then {
                                    return Result.error(problem: x509_data_error("x509: duplicate extension"))
                                }
                                when value_result is {
                                    Result.ok(value: ext_value) => {
                                        extensions.push(PkixExtension(id: oid, critical: critical, value: ext_value))
                                    }
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                }
                            }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
                i += 1
            }
            return Result.ok(value: extensions)
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid extensions"))
}

function x509_validate_basic_constraints(value: Bytes) -> Result<unit, Error> {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value) then {
                return Result.error(problem: x509_data_error("x509: invalid basic constraints"))
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: fields) => {
                    if fields.length() > 2 then {
                        return Result.error(problem: x509_data_error("x509: invalid basic constraints"))
                    }
                    let mutable index = 0
                    if index < fields.length() and fields[index].tag_class == 0 and fields[index].tag == 1 then {
                        let flag = x509_der_boolean(fields[index])
                        when flag is {
                            Result.ok(value: b) => { }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                        index += 1
                    }
                    if index < fields.length()  then {
                        if fields[index].tag_class != 0 or fields[index].tag != 2 then {
                            return Result.error(problem: x509_data_error("x509: invalid basic constraints"))
                        }
                        let path = x509_der_integer_small(fields[index])
                        when path is {
                            Result.ok(value: n) => { }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                        index += 1
                    }
                    if index != fields.length() then {
                        return Result.error(problem: x509_data_error("x509: invalid basic constraints"))
                    }
                }
            }
        }
    }
    return Result.ok(value: ())
}

function x509_validate_key_usage(value: Bytes) -> Result<unit, Error> {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 3 or root.constructed or root.end != bytes.length(value) then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
            let count = root.content_end - root.content_start
            if count < 2 then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
            let unused = bytes.at(root.data, root.content_start) & 255
            if unused > 7 then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
            let data_len = count - 1
            if data_len > 2 then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
            let last = bytes.at(root.data, root.content_end - 1) & 255
            if last == 0 then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
            let mask = (1 << unused) - 1
            if (last & mask) != 0 then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
            let mutable trailing = 0
            let mutable v = last
            while (v & 1) == 0 and trailing < 7 {
                v = v >> 1
                trailing += 1
            }
            if unused != trailing then {
                return Result.error(problem: x509_data_error("x509: non-minimal key usage"))
            }
            if data_len == 2 and last != 128 then {
                return Result.error(problem: x509_data_error("x509: invalid key usage"))
            }
        }
    }
    return Result.ok(value: ())
}

function x509_apply_basic_constraints(mutable cert: X509Certificate, value: Bytes) {
    let node = x509_der_node(value, 0)
    when node is {
        Result.ok(value: root) => {
            let kids = x509_der_children(root)
            when kids is {
                Result.ok(value: fields) => {
                    cert.basic_constraints_valid = true
                    let mutable i = 0
                    while i < fields.length() {
                        if fields[i].tag_class == 0 and fields[i].tag == 1 then {
                            let flag = x509_der_boolean(fields[i])
                            when flag is { Result.ok(value: b) => { cert.is_ca = b }
                                                        Result.error(problem: e) => { } }
                        }
                        if fields[i].tag_class == 0 and fields[i].tag == 2 then {
                            let path = x509_der_integer_small(fields[i])
                            when path is {
                                Result.ok(value: n) => {
                                    cert.max_path_len = n
                                    if n == 0 then { cert.max_path_len_zero = true }
                                }
                                Result.error(problem: e) => { }
                            }
                        }
                        i += 1
                    }
                }
                Result.error(problem: e) => { }
            }
        }
        Result.error(problem: e) => { }
    }
}

function x509_apply_key_usage(mutable cert: X509Certificate, value: Bytes) {
    let node = x509_der_node(value, 0)
    when node is {
        Result.ok(value: root) => {
            if root.content_start + 1 < root.content_end then {
                let byte0 = bytes.at(root.data, root.content_start + 1) & 255
                let mutable usage = 0
                if (byte0 & 128) != 0 then { usage = usage | 1 }
                if (byte0 & 64) != 0 then { usage = usage | 2 }
                if (byte0 & 32) != 0 then { usage = usage | 4 }
                if (byte0 & 16) != 0 then { usage = usage | 8 }
                if (byte0 & 8) != 0 then { usage = usage | 16 }
                if (byte0 & 4) != 0 then { usage = usage | 32 }
                if (byte0 & 2) != 0 then { usage = usage | 64 }
                if (byte0 & 1) != 0 then { usage = usage | 128 }
                if root.content_start + 2 < root.content_end then {
                    let byte1 = bytes.at(root.data, root.content_start + 2) & 255
                    if (byte1 & 128) != 0 then { usage = usage | 256 }
                }
                cert.key_usage = usage
            }
        }
        Result.error(problem: e) => { }
    }
}

function x509_format_ip_raw(raw: Bytes) -> string {
    let n = bytes.length(raw)
    let mutable mut_out = new_string_builder()
    if n == 4 then {
        let mutable i = 0
        while i < 4 {
            if i > 0 then { mut_out.append(".") }
            mut_out.append(string(bytes.at(raw, i) & 255))
            i += 1
        }
        return mut_out.to_string()
    }
    if n == 16 then {
        let mutable groups: [integer] = []
        let mutable i = 0
        while i < 8 {
            let hi = bytes.at(raw, i * 2) & 255
            let lo = bytes.at(raw, i * 2 + 1) & 255
            groups.push((hi << 8) | lo)
            i += 1
        }
        let mutable best_start = -1
        let mutable best_len = 0
        let mutable cur_start = -1
        let mutable cur_len = 0
        i = 0
        while i < 8 {
            if groups[i] == 0 then {
                if cur_start < 0 then {
                    cur_start = i
                    cur_len = 1
                } else {
                    cur_len += 1
                }
                if cur_len > best_len then {
                    best_len = cur_len
                    best_start = cur_start
                }
            } else {
                cur_start = -1
                cur_len = 0
            }
            i += 1
        }
        if best_len < 2 then {
            best_start = -1
            best_len = 0
        }
        let hex = "0123456789abcdef"
        i = 0
        while i < 8 {
            if i == best_start then {
                mut_out.append("::")
                i += best_len
            } else {
                if i > 0 then {
                    if not (best_start >= 0 and i == best_start + best_len) then {
                        mut_out.append(":")
                    }
                }
                let g = groups[i]
                let mutable started = false
                let mutable nibble = 3
                while nibble >= 0 {
                    let digit = (g >> (nibble * 4)) & 15
                    if digit != 0 or started or nibble == 0 then {
                        mut_out.append_char(hex[digit])
                        started = true
                    }
                    nibble -= 1
                }
                i += 1
            }
        }
        return mut_out.to_string()
    }
    return ""
}

function x509_ip_mask_prefix_len(mask: Bytes) -> integer {
    let n = bytes.length(mask)
    let mutable prefix = 0
    let mutable seen_zero = false
    let mutable i = 0
    while i < n {
        let byte = bytes.at(mask, i) & 255
        let mutable bit = 7
        while bit >= 0 {
            let is_one = ((byte >> bit) & 1) == 1
            if is_one  then {
                if seen_zero  then {
                    return -1
                }
                prefix += 1
            } else {
                seen_zero = true
            }
            bit -= 1
        }
        i += 1
    }
    return prefix
}

// Formats an iPAddress name-constraint value (8 bytes for IPv4, 32 bytes for
// IPv6: address followed by a CIDR mask).  Returns "" for a malformed value,
// including a non-contiguous mask, so the caller can reject the extension.
function x509_format_ip_constraint(raw: Bytes) -> string {
    let total = bytes.length(raw)
    if total != 8 and total != 32  then {
        return ""
    }
    let half = total / 2
    let addr = bytes.slice(raw, 0, half)
    let mask = bytes.slice(raw, half, total)
    let prefix = x509_ip_mask_prefix_len(mask)
    if prefix < 0  then {
        return ""
    }
    let masked = bytes.new()
    let mutable i = 0
    while i < half {
        let byte = (bytes.at(addr, i) & 255) & (bytes.at(mask, i) & 255)
        bytes.append(masked, byte)
        i += 1
    }
    return x509_format_ip_raw(masked) + "/" + string(prefix)
}

// Strict ASCII handling for name-constraint text: only IA5/ASCII input is
// accepted.  IDNA names must arrive as their ASCII A-label ("xn--...") form;
// raw UTF-8/Unicode names are rejected rather than compared bytewise.
function x509_ascii_only(text: string) -> boolean {
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 32 or code > 126  then {
            return false
        }
        i += 1
    }
    return true
}

function x509_dns_constraint_text_valid(text: string) -> boolean {
    let mutable start = 0
    if text.length() > 0 and text[0] == '.'  then {
        start = 1
    }
    if start >= text.length()  then {
        return false
    }
    if text.length() - start > 253  then {
        return false
    }
    let mutable label_len = 0
    let mutable label_start = start
    let mutable i = start
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if ch == '.'  then {
            if label_len == 0 or label_len > 63  then {
                return false
            }
            if text[label_start] == '-' or text[i - 1] == '-'  then {
                return false
            }
            label_len = 0
            label_start = i + 1
        } else {
            let alnum = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
            if not alnum and ch != '-'  then {
                return false
            }
            label_len += 1
        }
        i += 1
    }
    if label_len == 0 or label_len > 63  then {
        return false
    }
    if text[label_start] == '-' or text[text.length() - 1] == '-'  then {
        return false
    }
    return true
}

// Validates the textual payload of a DNS/email/URI name-constraint value.
function x509_constraint_text_ok(kind: integer, text: string) -> boolean {
    if text.length() == 0  then {
        return false
    }
    let trimmed = x509_strip_trailing_dots(text)
    if trimmed.length() == 0  then {
        return false
    }
    if not x509_ascii_only(trimmed) then {
        return false
    }
    if trimmed[0] == '.' and trimmed.length() <= 1  then {
        return false
    }
    if kind == 0 then {
        return x509_dns_constraint_text_valid(trimmed)
    }
    if kind == 1 and x509_ascii_contains(trimmed, '@')  then {
        let at = x509_last_at(trimmed)
        if at <= 0 or at + 1 >= trimmed.length()  then {
            return false
        }
        let local = trimmed[from 0 until at]
        let domain = trimmed[from at + 1 until trimmed.length()]
        if local.length() == 0 or domain.length() == 0 then {
            return false
        }
        return x509_dns_constraint_text_valid(domain)
    }
    if kind == 1 then {
        return x509_dns_constraint_text_valid(trimmed)
    }
    if kind == 2  then {
        let mutable i = 0
        while i < trimmed.length() {
            let ch = trimmed[i]
            if ch == '/' or ch == ':' or ch == '@' or ch == '?' or ch == '#'  then {
                return false
            }
            i += 1
        }
        return x509_dns_constraint_text_valid(trimmed)
    }
    return true
}

function x509_apply_general_name(mutable cert: X509Certificate, node: Asn1Node, mode: integer) -> boolean {
    if node.tag_class != 2 then {
        if mode != 0  then { cert.name_constraints_invalid = true }
        return mode == 0
    }
    if node.tag == 2 then {
        let text = x509_der_text(node)
        when text is {
            Result.ok(value: t) => {
                if mode == 0  then {
                    cert.dns_names.push(t)
                } else if not x509_constraint_text_ok(0, t)  then {
                    cert.name_constraints_invalid = true
                } else if mode == 1  then {
                    cert.permitted_dns_domains.push(t)
                } else {
                    cert.excluded_dns_domains.push(t)
                }
                return true
            }
            Result.error(problem: e) => {
                if mode != 0  then { cert.name_constraints_invalid = true }
                return false
            }
        }
        return true
    }
    if node.tag == 1 then {
        let text = x509_der_text(node)
        when text is {
            Result.ok(value: t) => {
                if mode == 0  then {
                    cert.email_addresses.push(t)
                } else if not x509_constraint_text_ok(1, t)  then {
                    cert.name_constraints_invalid = true
                } else if mode == 1  then {
                    cert.permitted_email_addresses.push(t)
                } else {
                    cert.excluded_email_addresses.push(t)
                }
                return true
            }
            Result.error(problem: e) => {
                if mode != 0  then { cert.name_constraints_invalid = true }
                return false
            }
        }
        return true
    }
    if node.tag == 6 then {
        let text = x509_der_text(node)
        when text is {
            Result.ok(value: t) => {
                if mode == 0  then {
                    cert.uris.push(t)
                } else if not x509_constraint_text_ok(2, t)  then {
                    cert.name_constraints_invalid = true
                } else if mode == 1  then {
                    cert.permitted_uri_domains.push(t)
                } else {
                    cert.excluded_uri_domains.push(t)
                }
                return true
            }
            Result.error(problem: e) => {
                if mode != 0  then { cert.name_constraints_invalid = true }
                return false
            }
        }
        return true
    }
    if node.tag == 7 then {
        let raw_ip = x509_der_content(node)
        if mode == 0  then {
            let ip = x509_format_ip_raw(raw_ip)
            if ip.length() == 0  then {
                return false
            }
            cert.ip_addresses.push(ip)
        } else {
            let ip = x509_format_ip_constraint(raw_ip)
            if ip.length() == 0  then {
                cert.name_constraints_invalid = true
            } else if mode == 1  then {
                cert.permitted_ip_ranges.push(ip)
            } else {
                cert.excluded_ip_ranges.push(ip)
            }
        }
        return true
    }
    if node.tag == 4  then {
        if not node.constructed  then {
            if mode != 0  then { cert.name_constraints_invalid = true }
            return false
        }
        let seq_bytes = x509_der_sequence(x509_der_content(node))
        let seq_node = x509_der_node(seq_bytes, 0)
        when seq_node is {
            Result.error(problem: e) => {
                if mode != 0  then { cert.name_constraints_invalid = true }
                return false
            }
            Result.ok(value: sn) => {
                let parsed = x509_parse_name(sn)
                when parsed is {
                    Result.error(problem: e) => {
                        if mode != 0  then { cert.name_constraints_invalid = true }
                        return false
                    }
                    Result.ok(value: dn) => {
                        if mode == 0  then {
                            cert.directory_names.push(dn)
                        } else if mode == 1  then {
                            cert.permitted_directory_names.push(dn)
                        } else {
                            cert.excluded_directory_names.push(dn)
                        }
                        return true
                    }
                }
            }
        }
        return false
    }
    if mode != 0  then {
        cert.name_constraints_invalid = true
    }
    return true
}

function x509_apply_san(mutable cert: X509Certificate, value: Bytes) -> Result<unit, Error> {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value) then {
                return Result.error(problem: x509_data_error("x509: invalid subject alternative name"))
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: fields) => {
                    if fields.length() == 0 then {
                        return Result.error(problem: x509_data_error("x509: empty subject alternative name"))
                    }
                    let mutable i = 0
                    while i < fields.length() {
                        if not x509_apply_general_name(cert, fields[i], 0) then {
                            return Result.error(problem: x509_data_error("x509: invalid subject alternative name"))
                        }
                        i += 1
                    }
                }
            }
        }
    }
    return Result.ok(value: ())
}

// Parses NameConstraints (RFC 5280 4.2.1.10).  Malformed encodings, unsupported
// GeneralName forms, invalid IP CIDR masks, and non-profile minimum/maximum
// fields set `name_constraints_invalid` so verification rejects the chain.
function x509_apply_name_constraints(mutable cert: X509Certificate, value: Bytes) {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { cert.name_constraints_invalid = true }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value)  then {
                cert.name_constraints_invalid = true
                return
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { cert.name_constraints_invalid = true }
                Result.ok(value: sections) => {
                    if sections.length() == 0  then {
                        cert.name_constraints_invalid = true
                        return
                    }
                    let mutable seen_permitted = false
                    let mutable seen_excluded = false
                    let mutable i = 0
                    while i < sections.length() {
                        let section = sections[i]
                        if section.tag_class != 2 or (section.tag != 0 and section.tag != 1) or not section.constructed  then {
                            cert.name_constraints_invalid = true
                        } else {
                            if section.tag == 0  then {
                                if seen_permitted  then { cert.name_constraints_invalid = true }
                                seen_permitted = true
                            } else {
                                if seen_excluded  then { cert.name_constraints_invalid = true }
                                seen_excluded = true
                            }
                            let mutable mode = 2
                            if section.tag == 0  then { mode = 1 }
                            let subs = x509_der_children(section)
                            when subs is {
                                Result.error(problem: e) => { cert.name_constraints_invalid = true }
                                Result.ok(value: subtrees) => {
                                    if subtrees.length() == 0  then {
                                        cert.name_constraints_invalid = true
                                    }
                                    let mutable j = 0
                                    while j < subtrees.length() {
                                        let sub = subtrees[j]
                                        if sub.tag_class != 0 or sub.tag != 16 or not sub.constructed  then {
                                            cert.name_constraints_invalid = true
                                        } else {
                                            let base = x509_der_children(sub)
                                            when base is {
                                                Result.error(problem: e) => { cert.name_constraints_invalid = true }
                                                Result.ok(value: base_fields) => {
                                                    if base_fields.length() == 0  then {
                                                        cert.name_constraints_invalid = true
                                                    } else {
                                                        x509_apply_general_name(cert, base_fields[0], mode)
                                                        let mutable fi = 1
                                                        while fi < base_fields.length() {
                                                            let extra = base_fields[fi]
                                                            if extra.tag_class == 2 and extra.tag == 0 and not extra.constructed  then {
                                                                let number = x509_node_integer_content(extra)
                                                                when number is {
                                                                    Result.ok(value: n) => {
                                                                        if n != 0  then { cert.name_constraints_invalid = true }
                                                                    }
                                                                    Result.error(problem: e) => { cert.name_constraints_invalid = true }
                                                                }
                                                            } else {
                                                                // maximum [1] or any other field is outside the RFC 5280 profile
                                                                cert.name_constraints_invalid = true
                                                            }
                                                            fi += 1
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        j += 1
                                    }
                                }
                            }
                        }
                        i += 1
                    }
                }
            }
        }
    }
}

function x509_eku_from_oid(oid: string) -> integer {
    if oid == "2.5.29.37.0" then { return 0 }
    if oid == "1.3.6.1.5.5.7.3.1" then { return 1 }
    if oid == "1.3.6.1.5.5.7.3.2" then { return 2 }
    if oid == "1.3.6.1.5.5.7.3.3" then { return 3 }
    if oid == "1.3.6.1.5.5.7.3.4" then { return 4 }
    if oid == "1.3.6.1.5.5.7.3.5" then { return 5 }
    if oid == "1.3.6.1.5.5.7.3.6" then { return 6 }
    if oid == "1.3.6.1.5.5.7.3.7" then { return 7 }
    if oid == "1.3.6.1.5.5.7.3.8" then { return 8 }
    if oid == "1.3.6.1.5.5.7.3.9" then { return 9 }
    if oid == "1.3.6.1.4.1.311.10.3.3" then { return 10 }
    if oid == "2.16.840.1.113730.4.1" then { return 11 }
    if oid == "1.3.6.1.4.1.311.2.1.22" then { return 12 }
    if oid == "1.3.6.1.4.1.311.61.1.1" then { return 13 }
    return -1
}

function x509_apply_ext_key_usage(mutable cert: X509Certificate, value: Bytes) -> boolean {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return false }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value) then {
                return false
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return false }
                Result.ok(value: fields) => {
                    if fields.length() == 0 then {
                        return false
                    }
                    let mutable parsed_eku: [integer] = []
                    let mutable parsed_unknown: [string] = []
                    let mutable i = 0
                    while i < fields.length() {
                        let oid_result = x509_der_oid(fields[i])
                        when oid_result is {
                            Result.error(problem: e) => { return false }
                            Result.ok(value: oid) => {
                                let eku = x509_eku_from_oid(oid)
                                if eku >= 0 then {
                                    parsed_eku.push(eku)
                                } else {
                                    parsed_unknown.push(oid)
                                }
                            }
                        }
                        i += 1
                    }
                    let mutable j = 0
                    while j < parsed_eku.length() {
                        cert.ext_key_usage.push(parsed_eku[j])
                        j += 1
                    }
                    j = 0
                    while j < parsed_unknown.length() {
                        cert.unknown_ext_key_usage.push(parsed_unknown[j])
                        j += 1
                    }
                    return true
                }
            }
        }
    }
    return false
}

function x509_apply_certificate_policies(mutable cert: X509Certificate, value: Bytes) -> boolean {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return false }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value) then {
                return false
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return false }
                Result.ok(value: infos) => {
                    if infos.length() == 0 then {
                        return false
                    }
                    let mutable parsed: [string] = []
                    let mutable i = 0
                    while i < infos.length() {
                        let info = infos[i]
                        if info.tag_class != 0 or info.tag != 16 or not info.constructed then {
                            return false
                        }
                        let fields = x509_der_children(info)
                        when fields is {
                            Result.error(problem: e) => { return false }
                            Result.ok(value: list) => {
                                if list.length() < 1 or list.length() > 2 then {
                                    return false
                                }
                                let oid_result = x509_der_oid(list[0])
                                when oid_result is {
                                    Result.error(problem: e) => { return false }
                                    Result.ok(value: oid) => {
                                        parsed.push(oid)
                                    }
                                }
                                if list.length() == 2 then {
                                    let qualifiers = list[1]
                                    if qualifiers.tag_class != 0 or qualifiers.tag != 16 or not qualifiers.constructed then {
                                        return false
                                    }
                                }
                            }
                        }
                        i += 1
                    }
                    let mutable j = 0
                    while j < parsed.length() {
                        cert.policies.push(parsed[j])
                        cert.policy_identifiers.push(parsed[j])
                        j += 1
                    }
                    return true
                }
            }
        }
    }
    return false
}

function x509_apply_policy_mappings(mutable cert: X509Certificate, value: Bytes) -> boolean {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return false }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value) then {
                return false
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return false }
                Result.ok(value: mappings) => {
                    if mappings.length() == 0 then {
                        return false
                    }
                    let mutable parsed: [X509PolicyMapping] = []
                    let mutable i = 0
                    while i < mappings.length() {
                        let item = mappings[i]
                        if item.tag_class != 0 or item.tag != 16 or not item.constructed then {
                            return false
                        }
                        let fields = x509_der_children(item)
                        when fields is {
                            Result.error(problem: e) => { return false }
                            Result.ok(value: list) => {
                                if list.length() != 2 then {
                                    return false
                                }
                                let issuer = x509_der_oid(list[0])
                                when issuer is {
                                    Result.error(problem: e) => { return false }
                                    Result.ok(value: a) => {
                                        let subject = x509_der_oid(list[1])
                                        when subject is {
                                            Result.error(problem: e) => { return false }
                                            Result.ok(value: b) => {
                                                if a == "2.5.29.32.0" or b == "2.5.29.32.0" then {
                                                    return false
                                                }
                                                parsed.push(X509PolicyMapping(issuer_domain_policy: a, subject_domain_policy: b))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        i += 1
                    }
                    let mutable j = 0
                    while j < parsed.length() {
                        cert.policy_mappings.push(parsed[j])
                        j += 1
                    }
                    return true
                }
            }
        }
    }
    return false
}

function x509_node_integer_content(node: Asn1Node) -> Result<integer, Error> {
    if node.content_start >= node.content_end then {
        return Result.error(problem: x509_data_error("x509: empty integer"))
    }
    let first = bytes.at(node.data, node.content_start) & 255
    if (first & 128) != 0 then {
        return Result.error(problem: x509_data_error("x509: negative INTEGER"))
    }
    if node.content_end - node.content_start > 1  then {
        let second = bytes.at(node.data, node.content_start + 1) & 255
        if first == 0 and (second & 128) == 0 then {
            return Result.error(problem: x509_data_error("x509: non-minimal INTEGER"))
        }
    }
    if node.content_end - node.content_start > 8 then {
        return Result.error(problem: x509_data_error("x509: INTEGER overflow"))
    }
    let value = bigint_set_bytes(bytes.slice(node.data, node.content_start, node.content_end))
    return Result.ok(value: bigint_to_integer(value))
}

function x509_skip_certs_content(node: Asn1Node) -> Result<integer, Error> {
    if node.content_start >= node.content_end then {
        return Result.error(problem: x509_data_error("x509: empty INTEGER"))
    }
    let mutable start = node.content_start
    let first = bytes.at(node.data, start) & 255
    if (first & 128) != 0 then {
        return Result.error(problem: x509_data_error("x509: negative INTEGER"))
    }
    if first == 0 and start + 1 < node.content_end  then {
        let second = bytes.at(node.data, start + 1) & 255
        if (second & 128) == 0 then {
            return Result.error(problem: x509_data_error("x509: non-minimal INTEGER"))
        }
        start += 1
    }
    if node.content_end - start > 4 then {
        return Result.error(problem: x509_data_error("x509: INTEGER overflow"))
    }
    let mutable value = 0
    while start < node.content_end {
        value = (value << 8) | (bytes.at(node.data, start) & 255)
        start += 1
    }
    return Result.ok(value: value)
}

function x509_der_skip_certs(node: Asn1Node) -> Result<integer, Error> {
    if node.tag_class != 0 or node.tag != 2 or node.constructed then {
        return Result.error(problem: x509_data_error("x509: expected INTEGER"))
    }
    return x509_skip_certs_content(node)
}

function x509_apply_policy_constraints(mutable cert: X509Certificate, value: Bytes) -> boolean {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return false }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed or root.end != bytes.length(value) then {
                return false
            }
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return false }
                Result.ok(value: fields) => {
                    let mutable seen_require = false
                    let mutable require_value = 0
                    let mutable seen_inhibit = false
                    let mutable inhibit_value = 0
                    let mutable last_tag = -1
                    let mutable i = 0
                    while i < fields.length() {
                        let item = fields[i]
                        if item.tag_class != 2 or item.constructed or (item.tag != 0 and item.tag != 1) then {
                            return false
                        }
                        if item.tag <= last_tag then {
                            return false
                        }
                        last_tag = item.tag
                        let number = x509_skip_certs_content(item)
                        when number is {
                            Result.error(problem: e) => { return false }
                            Result.ok(value: n) => {
                                if item.tag == 0 then {
                                    seen_require = true
                                    require_value = n
                                } else {
                                    seen_inhibit = true
                                    inhibit_value = n
                                }
                            }
                        }
                        i += 1
                    }
                    if not seen_require and not seen_inhibit then {
                        return false
                    }
                    if seen_require then {
                        cert.require_explicit_policy = require_value
                        if require_value == 0 then { cert.require_explicit_policy_zero = true }
                    }
                    if seen_inhibit then {
                        cert.inhibit_policy_mapping = inhibit_value
                        if inhibit_value == 0 then { cert.inhibit_policy_mapping_zero = true }
                    }
                    return true
                }
            }
        }
    }
    return false
}

function x509_apply_inhibit_any_policy(mutable cert: X509Certificate, value: Bytes) -> boolean {
    let node = x509_der_node(value, 0)
    when node is {
        Result.error(problem: e) => { return false }
        Result.ok(value: root) => {
            if root.end != bytes.length(value) then {
                return false
            }
            let number = x509_der_skip_certs(root)
            when number is {
                Result.error(problem: e) => { return false }
                Result.ok(value: n) => {
                    cert.inhibit_any_policy = n
                    if n == 0 then { cert.inhibit_any_policy_zero = true }
                    return true
                }
            }
        }
    }
    return false
}

function x509_collect_urls(node: Asn1Node, mutable out: [string]) {
    if node.tag_class == 2 and node.tag == 6 then {
        let text = x509_der_text(node)
        when text is {
            Result.ok(value: t) => { out.push(t) }
            Result.error(problem: e) => { }
        }
        return
    }
    if node.constructed then {
        let kids = x509_der_children(node)
        when kids is {
            Result.ok(value: fields) => {
                let mutable i = 0
                while i < fields.length() {
                    x509_collect_urls(fields[i], out)
                    i += 1
                }
            }
            Result.error(problem: e) => { }
        }
    }
}

function x509_apply_aia(mutable cert: X509Certificate, root: Asn1Node) {
    let kids = x509_der_children(root)
    when kids is {
        Result.ok(value: descriptions) => {
            let mutable i = 0
            while i < descriptions.length() {
                let fields = x509_der_children(descriptions[i])
                when fields is {
                    Result.ok(value: parts) => {
                        if parts.length() >= 2 then {
                            let method = x509_der_oid(parts[0])
                            when method is {
                                Result.ok(value: oid) => {
                                    let location = x509_der_text(parts[1])
                                    when location is {
                                        Result.ok(value: url) => {
                                            if oid == "1.3.6.1.5.5.7.48.1" then { cert.ocsp_server.push(url) }
                                            if oid == "1.3.6.1.5.5.7.48.2" then { cert.issuing_certificate_url.push(url) }
                                        }
                                        Result.error(problem: e) => { }
                                    }
                                }
                                Result.error(problem: e) => { }
                            }
                        }
                    }
                    Result.error(problem: e) => { }
                }
                i += 1
            }
        }
        Result.error(problem: e) => { }
    }
}

function x509_apply_one_extension(mutable cert: X509Certificate, ext: PkixExtension) -> boolean {
    if ext.id == "2.5.29.19" then {
        x509_apply_basic_constraints(cert, ext.value)
        return true
    }
    if ext.id == "2.5.29.15" then {
        x509_apply_key_usage(cert, ext.value)
        return true
    }
    if ext.id == "2.5.29.17" then {
        let ignored = x509_apply_san(cert, ext.value)
        return true
    }
    if ext.id == "2.5.29.14" then {
        let node = x509_der_node(ext.value, 0)
        when node is {
            Result.ok(value: n) => {
                let inner = x509_der_octet_string(n)
                when inner is { Result.ok(value: b) => { cert.subject_key_id = b }
                                                Result.error(problem: e) => { } }
            }
            Result.error(problem: e) => { }
        }
        return true
    }
    if ext.id == "2.5.29.35" then {
        let node = x509_der_node(ext.value, 0)
        when node is {
            Result.ok(value: root) => {
                let kids = x509_der_children(root)
                when kids is {
                    Result.ok(value: fields) => {
                        let mutable k = 0
                        while k < fields.length() {
                            if fields[k].tag_class == 2 and fields[k].tag == 0 then {
                                cert.authority_key_id = x509_der_content(fields[k])
                            }
                            k += 1
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
            Result.error(problem: e) => { }
        }
        return true
    }
    if ext.id == "2.5.29.37" then {
        return x509_apply_ext_key_usage(cert, ext.value)
    }
    if ext.id == "2.5.29.32" then {
        return x509_apply_certificate_policies(cert, ext.value)
    }
    if ext.id == "2.5.29.33" then {
        return x509_apply_policy_mappings(cert, ext.value)
    }
    if ext.id == "2.5.29.36" then {
        return x509_apply_policy_constraints(cert, ext.value)
    }
    if ext.id == "2.5.29.54" then {
        return x509_apply_inhibit_any_policy(cert, ext.value)
    }
    if ext.id == "2.5.29.30" then {
        x509_apply_name_constraints(cert, ext.value)
        cert.permitted_dns_domains_critical = ext.critical
        return true
    }
    if ext.id == "2.5.29.31" then {
        let node = x509_der_node(ext.value, 0)
        when node is {
            Result.ok(value: root) => { x509_collect_urls(root, cert.crl_distribution_points) }
            Result.error(problem: e) => { }
        }
        return true
    }
    if ext.id == "1.3.6.1.5.5.7.1.1" or ext.id == "1.3.6.1.5.5.7.1.2" then {
        let node = x509_der_node(ext.value, 0)
        when node is {
            Result.ok(value: root) => { x509_apply_aia(cert, root) }
            Result.error(problem: e) => { }
        }
        return true
    }
    return false
}

function x509_apply_extensions(mutable cert: X509Certificate, extensions: [PkixExtension]) -> Result<unit, Error> {
    let mutable i = 0
    while i < extensions.length() {
        let ext = extensions[i]
        if ext.id == "2.5.29.15"  then {
            when x509_validate_key_usage(ext.value) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        if ext.id == "2.5.29.19"  then {
            when x509_validate_basic_constraints(ext.value) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        if ext.id == "2.5.29.17"  then {
            when x509_apply_san(cert, ext.value) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        } else {
            let handled = x509_apply_one_extension(cert, ext)
            if ext.critical and not handled then {
                cert.unhandled_critical_extensions.push(ext.id)
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

function x509_parse_certificate(der: Bytes) -> Result<X509Certificate, Error> {
    let root_result = x509_der_node(der, 0)
    when root_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            if root.tag_class != 0 or root.tag != 16 or not root.constructed then {
                return Result.error(problem: x509_data_error("x509: certificate is not a SEQUENCE"))
            }
            if root.end != bytes.length(der) then {
                return Result.error(problem: x509_data_error("x509: trailing data after certificate"))
            }
            let root_kids = x509_der_children(root)
            when root_kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: parts) => {
                    if parts.length() != 3 then {
                        return Result.error(problem: x509_data_error("x509: invalid certificate structure"))
                    }
                    let tbs = parts[0]
                    if tbs.tag_class != 0 or tbs.tag != 16 or not tbs.constructed then {
                        return Result.error(problem: x509_data_error("x509: invalid TBSCertificate"))
                    }
                    let tbs_kids = x509_der_children(tbs)
                    when tbs_kids is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: fields) => {
                            if fields.length() == 0 then {
                                return Result.error(problem: x509_data_error("x509: truncated TBSCertificate"))
                            }
                            let mutable index = 0
                            let mutable version = 1
                            if fields[0].tag_class == 2 and fields[0].tag == 0 then {
                                if not fields[0].constructed then {
                                    return Result.error(problem: x509_data_error("x509: invalid TBSCertificate version"))
                                }
                                let inner = x509_der_children(fields[0])
                                when inner is {
                                    Result.ok(value: v) => {
                                        if v.length() != 1 then {
                                            return Result.error(problem: x509_data_error("x509: invalid TBSCertificate version"))
                                        }
                                        let vnum = x509_der_integer_small(v[0])
                                        when vnum is {
                                            Result.ok(value: n) => {
                                                if n > 2 then {
                                                    return Result.error(problem: x509_data_error("x509: unsupported TBSCertificate version"))
                                                }
                                                version = n + 1
                                            }
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                        }
                                    }
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                }
                                index = 1
                            }
                            if index + 5 >= fields.length() then {
                                return Result.error(problem: x509_data_error("x509: truncated TBSCertificate"))
                            }
                            let serial_result = x509_der_positive_bigint(fields[index])
                            let mutable serial = bigint_from_integer(0)
                            when serial_result is {
                                Result.ok(value: s) => { serial = s }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let tbs_sig_node = fields[index + 1]
                            let tbs_sig_result = x509_parse_algorithm(tbs_sig_node)
                            when tbs_sig_result is {
                                Result.ok(value: a) => {
                                    let tbs_name = x509_signature_algorithm_from_alg(a)
                                    if a.algorithm == "1.2.840.113549.1.1.10" and tbs_name.length() == 0 then {
                                        return Result.error(problem: x509_data_error("x509: unsupported RSASSA-PSS hash algorithm"))
                                    }
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            index += 2
                            let issuer_node = fields[index]
                            let issuer_result = x509_parse_name(issuer_node)
                            let mutable issuer_value = pkix.name_new()
                            when issuer_result is {
                                Result.ok(value: n) => { issuer_value = n }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            index += 1
                            let validity_node = fields[index]
                            index += 1
                            let subject_node = fields[index]
                            let subject_result = x509_parse_name(subject_node)
                            let mutable subject_value = pkix.name_new()
                            when subject_result is {
                                Result.ok(value: n) => { subject_value = n }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            index += 1
                            let spki_node = fields[index]
                            let spki_result = x509_parse_spki(spki_node)
                            let mutable public_key = x509_dummy_public_key()
                            when spki_result is {
                                Result.ok(value: k) => { public_key = k }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            index += 1
                            let mutable not_before = ""
                            let mutable not_after = ""
                            if validity_node.tag_class != 0 or validity_node.tag != 16 or not validity_node.constructed then {
                                return Result.error(problem: x509_data_error("x509: invalid Validity"))
                            }
                            let validity_kids = x509_der_children(validity_node)
                            when validity_kids is {
                                Result.ok(value: v) => {
                                    if v.length() != 2 then {
                                        return Result.error(problem: x509_data_error("x509: invalid Validity"))
                                    }
                                    let nb = x509_der_time(v[0])
                                    when nb is {
                                        Result.ok(value: s) => { not_before = s }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                    let na = x509_der_time(v[1])
                                    when na is {
                                        Result.ok(value: s) => { not_after = s }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let sig_alg_result = x509_parse_algorithm(parts[1])
                            let mutable sig_alg_oid = ""
                            let mutable sig_alg_name = ""
                            when sig_alg_result is {
                                Result.ok(value: a) => {
                                    sig_alg_oid = a.algorithm
                                    sig_alg_name = x509_signature_algorithm_from_alg(a)
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            if sig_alg_oid == "1.2.840.113549.1.1.10" and sig_alg_name.length() == 0 then {
                                return Result.error(problem: x509_data_error("x509: unsupported RSASSA-PSS hash algorithm"))
                            }
                            if not bytes.equal(x509_der_raw(tbs_sig_node), x509_der_raw(parts[1])) then {
                                return Result.error(problem: x509_data_error("x509: signature algorithm mismatch between TBSCertificate and certificate"))
                            }
                            let sig_bits = x509_der_bit_string_aligned(parts[2])
                            let mutable signature = bytes.new()
                            when sig_bits is {
                                Result.ok(value: b) => { signature = b }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let mutable empty_exts: [PkixExtension] = []
                            let mutable dns: [string] = []
                            let mutable emails: [string] = []
                            let mutable ips: [string] = []
                            let mutable uris: [string] = []
                            let mutable dir_names: [PkixName] = []
                            let mutable eku: [integer] = []
                            let mutable unknown_eku: [string] = []
                            let mutable policies: [string] = []
                            let mutable policy_ids: [string] = []
                            let mutable policy_maps: [X509PolicyMapping] = []
                            let mutable permitted_dns: [string] = []
                            let mutable excluded_dns: [string] = []
                            let mutable permitted_email: [string] = []
                            let mutable excluded_email: [string] = []
                            let mutable permitted_uri: [string] = []
                            let mutable excluded_uri: [string] = []
                            let mutable permitted_ip: [string] = []
                            let mutable excluded_ip: [string] = []
                            let mutable permitted_dir: [PkixName] = []
                            let mutable excluded_dir: [PkixName] = []
                            let mutable crl_dp: [string] = []
                            let mutable ocsp: [string] = []
                            let mutable issuing_url: [string] = []
                            let mutable unhandled: [string] = []
                            let mutable cert = X509Certificate(
                                raw: der,
                                raw_tbs: x509_der_raw(tbs),
                                version: version,
                                serial_number: serial,
                                signature_algorithm: sig_alg_name,
                                public_key_algorithm: public_key.algorithm,
                                issuer: issuer_value,
                                subject: subject_value,
                                issuer_raw: x509_der_raw(issuer_node),
                                subject_raw: x509_der_raw(subject_node),
                                not_before: not_before,
                                not_after: not_after,
                                public_key: public_key,
                                raw_spki: x509_der_raw(spki_node),
                                raw_signature_algorithm: x509_der_raw(parts[1]),
                                signature: signature,
                                extensions: empty_exts,
                                extra_extensions: empty_exts,
                                dns_names: dns,
                                is_ca: false,
                                basic_constraints_valid: false,
                                subject_key_id: bytes.new(),
                                authority_key_id: bytes.new(),
                                key_usage: 0,
                                email_addresses: emails,
                                ip_addresses: ips,
                                uris: uris,
                                directory_names: dir_names,
                                ext_key_usage: eku,
                                unknown_ext_key_usage: unknown_eku,
                                policies: policies,
                                policy_identifiers: policy_ids,
                                policy_mappings: policy_maps,
                                inhibit_any_policy: 0,
                                inhibit_any_policy_zero: false,
                                inhibit_policy_mapping: 0,
                                inhibit_policy_mapping_zero: false,
                                require_explicit_policy: 0,
                                require_explicit_policy_zero: false,
                                max_path_len: 0,
                                max_path_len_zero: false,
                                permitted_dns_domains: permitted_dns,
                                excluded_dns_domains: excluded_dns,
                                permitted_email_addresses: permitted_email,
                                excluded_email_addresses: excluded_email,
                                permitted_uri_domains: permitted_uri,
                                excluded_uri_domains: excluded_uri,
                                permitted_ip_ranges: permitted_ip,
                                excluded_ip_ranges: excluded_ip,
                                permitted_dns_domains_critical: false,
                                permitted_directory_names: permitted_dir,
                                excluded_directory_names: excluded_dir,
                                name_constraints_invalid: false,
                                crl_distribution_points: crl_dp,
                                ocsp_server: ocsp,
                                issuing_certificate_url: issuing_url,
                                unhandled_critical_extensions: unhandled)
                            let mutable k = index
                            let mutable seen_issuer_uid = false
                            let mutable seen_subject_uid = false
                            let mutable seen_extensions = false
                            while k < fields.length() {
                                let field = fields[k]
                                if field.tag_class == 2 and field.tag == 1 and not field.constructed and not seen_issuer_uid and not seen_subject_uid and not seen_extensions then {
                                    seen_issuer_uid = true
                                } else if field.tag_class == 2 and field.tag == 2 and not field.constructed and not seen_subject_uid and not seen_extensions then {
                                    seen_subject_uid = true
                                } else if field.tag_class == 2 and field.tag == 3 and field.constructed and not seen_extensions then {
                                    seen_extensions = true
                                    let wrapper = x509_der_children(field)
                                    when wrapper is {
                                        Result.ok(value: w) => {
                                            if w.length() != 1 then {
                                                return Result.error(problem: x509_data_error("x509: invalid extensions wrapper"))
                                            }
                                            let exts = x509_parse_extensions(w[0])
                                            when exts is {
                                                Result.ok(value: list) => {
                                                    cert.extensions = list
                                                    when x509_apply_extensions(cert, list) is {
                                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                                        Result.ok(value: _) => { }
                                                    }
                                                }
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                            }
                                        }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                } else {
                                    return Result.error(problem: x509_data_error("x509: invalid TBSCertificate field"))
                                }
                                k += 1
                            }
                            return Result.ok(value: cert)
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid certificate"))
}

function x509_parse_certificates(der: Bytes) -> Result<[X509Certificate], Error> {
    let mutable certificates: [X509Certificate] = []
    let mutable offset = 0
    while offset < bytes.length(der) {
        let node = x509_der_node(der, offset)
        when node is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: n) => {
                let cert = x509_parse_certificate(bytes.slice(der, n.start, n.end))
                when cert is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: c) => { certificates.push(c) }
                }
                offset = n.end
            }
        }
    }
    return Result.ok(value: certificates)
}

// ------------------------------------------------------------- verification

function x509_ecdsa_verify_digest(curve_name: string, x: BigInt, y: BigInt, digest: Bytes, signature: Bytes) -> boolean {
    let curve = x509_ec_curve_for_name(curve_name)
    if curve.name != curve_name then { return false }
    let point = elliptic.point(x, y)
    if not elliptic.is_on_curve(curve, point) then { return false }
    let pub = ecdsa.public_key_from_point(curve, point)
    return ecdsa.verify_digest_asn1(pub, digest, signature)
}

function x509_hash_data(hash_kind: string, data: Bytes) -> Bytes {
    if hash_kind == "SHA-384" then { return crypto.sha384(data) }
    if hash_kind == "SHA-512" then { return crypto.sha512(data) }
    if hash_kind == "SHA-1" then { return crypto.sha1(data) }
    return crypto.sha256(data)
}

function x509_verify_signature(tbs_raw: Bytes, signature_algorithm: string, signature: Bytes, public_key: X509PublicKey) -> boolean {
    if signature_algorithm == "Ed25519" then {
        if public_key.algorithm != "Ed25519" then { return false }
        return ed25519.verify(public_key.raw, tbs_raw, signature)
    }
    if signature_algorithm == "ECDSA-SHA256" or signature_algorithm == "ECDSA-SHA384" or signature_algorithm == "ECDSA-SHA512" or signature_algorithm == "ECDSA-SHA1" then {
        if public_key.algorithm != "ECDSA" then { return false }
        let mutable hash_kind = "SHA-256"
        if signature_algorithm == "ECDSA-SHA384" then { hash_kind = "SHA-384" }
        if signature_algorithm == "ECDSA-SHA512" then { hash_kind = "SHA-512" }
        if signature_algorithm == "ECDSA-SHA1" then { hash_kind = "SHA-1" }
        let digest = x509_hash_data(hash_kind, tbs_raw)
        return x509_ecdsa_verify_digest(public_key.curve, public_key.ec_x, public_key.ec_y, digest, signature)
    }
    if signature_algorithm == "SHA256-RSA" or signature_algorithm == "SHA384-RSA" or signature_algorithm == "SHA512-RSA" or signature_algorithm == "SHA1-RSA" then {
        if public_key.algorithm != "RSA" then { return false }
        let pub = rsa.public_key(public_key.rsa_n, public_key.rsa_e)
        let mutable kind = "SHA-256"
        if signature_algorithm == "SHA384-RSA" then { kind = "SHA-384" }
        if signature_algorithm == "SHA512-RSA" then { kind = "SHA-512" }
        if signature_algorithm == "SHA1-RSA" then { kind = "SHA-1" }
        let verified = rsa.verify_hash(pub, kind, tbs_raw, signature)
        when verified is {
            Result.ok(value: u) => { return true }
            Result.error(problem: e) => { return false }
        }
    }
    if signature_algorithm == "RSAPSS" or strings.starts_with(signature_algorithm, "PSS-") then {
        if public_key.algorithm != "RSA" then { return false }
        let pss_spec = x509_pss_parse_name(signature_algorithm)
        let (hash_kind, salt_len) = pss_spec
        let pub = rsa.public_key(public_key.rsa_n, public_key.rsa_e)
        let digest = x509_hash_data(hash_kind, tbs_raw)
        let verified = rsa.verify_pss(pub, hash_kind, digest, signature, salt_len)
        when verified is {
            Result.ok(value: u) => { return true }
            Result.error(problem: e) => { return false }
        }
    }
    return false
}

function x509_certificate_check_signature_from(cert: X509Certificate, parent: X509Certificate) -> Result<unit, Error> {
    if not bytes.equal(cert.issuer_raw, parent.subject_raw) then {
        return Result.error(problem: x509_data_error("x509: certificate signed by unknown authority"))
    }
    if not x509_verify_signature(cert.raw_tbs, cert.signature_algorithm, cert.signature, parent.public_key) then {
        return Result.error(problem: x509_data_error("x509: certificate signature verification failed"))
    }
    return Result.ok(value: ())
}

function x509_certificate_check_signature(cert: X509Certificate) -> Result<unit, Error> {
    if not x509_verify_signature(cert.raw_tbs, cert.signature_algorithm, cert.signature, cert.public_key) then {
        return Result.error(problem: x509_data_error("x509: certificate self-signature verification failed"))
    }
    return Result.ok(value: ())
}

function x509_certificate_equal(first: X509Certificate, second: X509Certificate) -> boolean {
    return bytes.equal(first.raw, second.raw)
}

function x509_ascii_lower(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code >= 65 and code <= 90 then {
            out.append_char((code + 32) as character)
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function x509_match_host_pattern(pattern: string, hostname: string) -> boolean {
    if not x509_ascii_only(pattern) or not x509_ascii_only(hostname)  then {
        return false
    }
    let lower_pattern = x509_ascii_lower(pattern)
    let lower_host = x509_ascii_lower(hostname)
    if lower_pattern == lower_host then {
        return true
    }
    if lower_pattern.length() > 2 and lower_pattern[0] == '*' and lower_pattern[1] == '.' then {
        let suffix = lower_pattern[from 1 until lower_pattern.length()]
        if lower_host.length() > suffix.length() then {
            let tail = lower_host[from lower_host.length() - suffix.length() until lower_host.length()]
            if tail == suffix then {
                let prefix = lower_host[from 0 until lower_host.length() - suffix.length()]
                let mutable dots = 0
                let mutable i = 0
                while i < prefix.length() {
                    if prefix[i] == '.' then { dots += 1 }
                    i += 1
                }
                if dots == 0 then {
                    return true
                }
            }
        }
    }
    return false
}

function x509_certificate_verify_hostname(cert: X509Certificate, hostname: string) -> Result<unit, Error> {
    let mutable host = hostname
    if host.length() > 0 and host[host.length() - 1] == '.' then {
        host = host[from 0 until host.length() - 1]
    }
    // Normalize an internationalized requested hostname to its canonical ASCII
    // A-label form.  Invalid IDNA names cannot match any certificate name.
    when x509_idna_to_ascii(host) is {
        Result.ok(value: canonical) => {
            host = canonical
            if host.length() > 0 and host[host.length() - 1] == '.' then {
                host = host[from 0 until host.length() - 1]
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: x509_data_error("x509: certificate is not valid for requested hostname"))
        }
    }
    let mutable i = 0
    while i < cert.dns_names.length() {
        let pattern = cert.dns_names[i]
        when x509_idna_to_ascii_pattern(pattern) is {
            Result.ok(value: canonical_pattern) => {
                if x509_match_host_pattern(canonical_pattern, host) then {
                    return Result.ok(value: ())
                }
            }
            Result.error(problem: e) => { }
        }
        i += 1
    }
    if cert.dns_names.length() == 0 and cert.subject.common_name.length() > 0 then {
        when x509_idna_to_ascii_pattern(cert.subject.common_name) is {
            Result.ok(value: canonical_cn) => {
                if x509_match_host_pattern(canonical_cn, host) then {
                    return Result.ok(value: ())
                }
            }
            Result.error(problem: e) => { }
        }
    }
    return Result.error(problem: x509_data_error("x509: certificate is not valid for requested hostname"))
}

function x509_cert_pool_contains(pool: X509CertPool, cert: X509Certificate) -> boolean {
    let mutable i = 0
    while i < pool.certs.length() {
        if bytes.equal(pool.certs[i].raw, cert.raw) then {
            return true
        }
        i += 1
    }
    return false
}

function x509_ascii_contains(text: string, wanted: character) -> boolean {
    let mutable i = 0
    while i < text.length() {
        if text[i] == wanted then { return true }
        i += 1
    }
    return false
}

function x509_ascii_case_equal(first: string, second: string) -> boolean {
    return x509_ascii_lower(first) == x509_ascii_lower(second)
}

function x509_strip_trailing_dots(text: string) -> string {
    let mutable end = text.length()
    while end > 0 and text[end - 1] == '.' {
        end -= 1
    }
    return text[from 0 until end]
}

function x509_last_at(text: string) -> integer {
    let mutable at = -1
    let mutable i = 0
    while i < text.length() {
        if text[i] == '@'  then { at = i }
        i += 1
    }
    return at
}

// DNS name constraints (RFC 5280 4.2.1.10): adding zero or more labels on the
// left satisfies the constraint.  A leading-dot constraint matches subdomains
// only and never the apex.
// ------------------------------------------------------------ IDNA / Punycode
//
// RFC 3492 Punycode decoding/encoding and an IDNA label/name normalizer used
// by hostname verification.  Certificate name constraints remain strict
// IA5String ASCII (A-labels only, see x509_ascii_only); hostname matching
// accepts internationalized hostnames by converting U-labels to their
// canonical ASCII A-label form before comparing them with certificate SANs.

function x509_idna_digit_value(code: integer) -> integer {
    if code >= 97 and code <= 122 then { return code - 97 }
    if code >= 65 and code <= 90 then { return code - 65 }
    if code >= 48 and code <= 57 then { return code - 48 + 26 }
    return -1
}

function x509_idna_digit_char(digit: integer) -> character {
    if digit < 26 then { return (97 + digit) as character }
    return (48 + digit - 26) as character
}

function x509_idna_adapt(delta_in: integer, num_points: integer, first_time: boolean) -> integer {
    let mutable delta = delta_in
    if first_time then { delta = delta / 700 } else { delta = delta / 2 }
    delta += delta / num_points
    let mutable k = 0
    while delta > 455 {
        delta = delta / 35
        k += 36
    }
    return k + ((36 * delta) / (delta + 38))
}

function x509_idna_is_scalar(code: integer) -> boolean {
    if code < 0 or code > 1114111 then { return false }
    if code >= 55296 and code <= 57343 then { return false }
    return true
}

function x509_punycode_decode(input: string) -> Result<string, Error> {
    let n_input = input.length()
    if n_input == 0 then {
        return Result.error(problem: x509_data_error("x509: empty punycode input"))
    }
    let mutable last_delim = -1
    let mutable i = 0
    while i < n_input {
        if input[i] == '-' then { last_delim = i }
        i += 1
    }
    let mutable output = new_string_builder()
    let mutable pos = 0
    if last_delim >= 0 then {
        let mutable b = 0
        while b < last_delim {
            let code = input[b] as integer
            if code >= 128 then {
                return Result.error(problem: x509_data_error("x509: invalid punycode input"))
            }
            output.append_char(input[b])
            b += 1
        }
        pos = last_delim + 1
    }
    let mutable n = 128
    let mutable i_delta = 0
    let mutable bias = 72
    while pos < n_input {
        let oldi = i_delta
        let mutable w = 1
        let mutable k = 36
        let mutable done = false
        while not done {
            if pos >= n_input then {
                return Result.error(problem: x509_data_error("x509: truncated punycode input"))
            }
            let digit = x509_idna_digit_value(input[pos] as integer)
            if digit < 0 then {
                return Result.error(problem: x509_data_error("x509: invalid punycode digit"))
            }
            pos += 1
            if digit > 1000000 or w > 1000000 or i_delta > 100000000 then {
                return Result.error(problem: x509_data_error("x509: punycode integer overflow"))
            }
            i_delta += digit * w
            if i_delta > 100000000 then {
                return Result.error(problem: x509_data_error("x509: punycode integer overflow"))
            }
            let mutable t = 36 - bias
            if k <= bias then { t = 1 } else if k >= bias + 26 then { t = 26 } else { t = k - bias }
            if digit < t then {
                done = true
            } else {
                w = w * (36 - t)
                if w > 100000000 then {
                    return Result.error(problem: x509_data_error("x509: punycode integer overflow"))
                }
                k += 36
            }
        }
        let current = output.to_string()
        let out_len = current.length() + 1
        bias = x509_idna_adapt(i_delta - oldi, out_len, oldi == 0)
        if i_delta / out_len > 1114111 then {
            return Result.error(problem: x509_data_error("x509: invalid punycode code point"))
        }
        n += i_delta / out_len
        if not x509_idna_is_scalar(n) then {
            return Result.error(problem: x509_data_error("x509: invalid punycode code point"))
        }
        i_delta = i_delta % out_len
        let insert_pos = i_delta
        let mutable rebuilt = new_string_builder()
        let mutable ci = 0
        while ci < insert_pos {
            rebuilt.append_char(current[ci])
            ci += 1
        }
        rebuilt.append_char(n as character)
        while ci < current.length() {
            rebuilt.append_char(current[ci])
            ci += 1
        }
        output = rebuilt
        i_delta = insert_pos + 1
    }
    let decoded_text = output.to_string()
    if decoded_text.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: empty punycode input"))
    }
    return Result.ok(value: decoded_text)
}

function x509_punycode_encode(input: string) -> Result<string, Error> {
    let n_input = input.length()
    if n_input == 0 then {
        return Result.error(problem: x509_data_error("x509: empty punycode input"))
    }
    let mutable output = new_string_builder()
    let mutable basic_count = 0
    let mutable i = 0
    while i < n_input {
        let code = input[i] as integer
        if not x509_idna_is_scalar(code) then {
            return Result.error(problem: x509_data_error("x509: invalid Unicode scalar"))
        }
        if code < 128 then {
            output.append_char(input[i])
            basic_count += 1
        }
        i += 1
    }
    if basic_count > 0 and basic_count < n_input then {
        output.append_char('-')
    }
    let mutable n = 128
    let mutable delta = 0
    let mutable bias = 72
    let mutable h = basic_count
    while h < n_input {
        let mutable m = 1114112
        let mutable j = 0
        while j < n_input {
            let c = input[j] as integer
            if c >= n and c < m then { m = c }
            j += 1
        }
        if m > 1114111 then {
            return Result.error(problem: x509_data_error("x509: punycode encoding failed"))
        }
        if m - n > 100000000 or (m - n) * (h + 1) > 100000000 then {
            return Result.error(problem: x509_data_error("x509: punycode integer overflow"))
        }
        delta += (m - n) * (h + 1)
        if delta > 100000000 then {
            return Result.error(problem: x509_data_error("x509: punycode integer overflow"))
        }
        n = m
        j = 0
        while j < n_input {
            let c = input[j] as integer
            if c < n then {
                delta += 1
                if delta > 100000000 then {
                    return Result.error(problem: x509_data_error("x509: punycode integer overflow"))
                }
            }
            if c == n then {
                let mutable q = delta
                let mutable k = 36
                let mutable encoding = true
                while encoding {
                    let mutable t = 36 - bias
            if k <= bias then { t = 1 } else if k >= bias + 26 then { t = 26 } else { t = k - bias }
                    if q < t then {
                        output.append_char(x509_idna_digit_char(q))
                        encoding = false
                    } else {
                        let digit = t + ((q - t) % (36 - t))
                        output.append_char(x509_idna_digit_char(digit))
                        q = (q - t) / (36 - t)
                        k += 36
                    }
                }
                bias = x509_idna_adapt(delta, h + 1, h == basic_count)
                delta = 0
                h += 1
            }
            j += 1
        }
        delta += 1
        n += 1
    }
    return Result.ok(value: output.to_string())
}

function x509_idna_label_all_ascii(label: string) -> boolean {
    let mutable i = 0
    while i < label.length() {
        if (label[i] as integer) >= 128 then { return false }
        i += 1
    }
    return true
}

function x509_idna_label_to_ascii(label: string) -> Result<string, Error> {
    if label.length() == 0 or label.length() > 63 then {
        return Result.error(problem: x509_data_error("x509: invalid IDNA label length"))
    }
    if x509_idna_label_all_ascii(label) then {
        let lower = x509_ascii_lower(label)
        if lower.length() >= 4 and lower[from 0 until 4] == "xn--" then {
            let tail = lower[from 4 until lower.length()]
            let decoded_result = x509_punycode_decode(tail)
            let mutable decoded = ""
            when decoded_result is {
                Result.ok(value: text) => { decoded = text }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if decoded.length() == 0 then {
                return Result.error(problem: x509_data_error("x509: empty IDNA A-label payload"))
            }
            let mutable has_non_ascii = false
            let mutable di = 0
            while di < decoded.length() {
                let code = decoded[di] as integer
                if not x509_idna_is_scalar(code) then {
                    return Result.error(problem: x509_data_error("x509: invalid IDNA A-label code point"))
                }
                if code >= 128 then { has_non_ascii = true }
                di += 1
            }
            if not has_non_ascii then {
                return Result.error(problem: x509_data_error("x509: IDNA A-label encodes only ASCII"))
            }
            let reencoded_result = x509_punycode_encode(decoded)
            let mutable reencoded = ""
            when reencoded_result is {
                Result.ok(value: text) => { reencoded = text }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if reencoded != tail then {
                return Result.error(problem: x509_data_error("x509: non-canonical IDNA A-label"))
            }
            return Result.ok(value: lower)
        }
        if lower[0] == '-' or lower[lower.length() - 1] == '-' then {
            return Result.error(problem: x509_data_error("x509: invalid IDNA label hyphen"))
        }
        let mutable ai = 0
        while ai < lower.length() {
            let ch = lower[ai]
            let code = ch as integer
            let alnum = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
            if not alnum and ch != '-' then {
                return Result.error(problem: x509_data_error("x509: invalid IDNA label character"))
            }
            ai += 1
        }
        return Result.ok(value: lower)
    }
    let mutable label_ok = true
    let mutable li = 0
    while li < label.length() {
        let ch = label[li]
        let code = ch as integer
        if not x509_idna_is_scalar(code) then { label_ok = false }
        else if code < 128 then {
            let alnum = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
            if not alnum and ch != '-' then { label_ok = false }
        } else {
            let allowed = unicode.is_letter(ch) or unicode.is_number(ch) or unicode.is_mark(ch)
            if not allowed then { label_ok = false }
            if li == 0 and unicode.is_mark(ch) then { label_ok = false }
        }
        if li == 0 and ch == '-' then { label_ok = false }
        if li == label.length() - 1 and ch == '-' then { label_ok = false }
        li += 1
    }
    if not label_ok then {
        return Result.error(problem: x509_data_error("x509: invalid IDNA U-label"))
    }
    let lowered = unicode.to_lower_text(label)
    let encoded_result = x509_punycode_encode(lowered)
    let mutable encoded = ""
    when encoded_result is {
        Result.ok(value: text) => { encoded = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let full = "xn--" + encoded
    if full.length() > 63 then {
        return Result.error(problem: x509_data_error("x509: IDNA A-label is too long"))
    }
    return Result.ok(value: full)
}

function x509_idna_label_to_unicode(label: string) -> Result<string, Error> {
    if label.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: empty IDNA label"))
    }
    if x509_idna_label_all_ascii(label) then {
        let lower = x509_ascii_lower(label)
        if lower.length() >= 4 and lower[from 0 until 4] == "xn--" then {
            return x509_punycode_decode(lower[from 4 until lower.length()])
        }
        return Result.ok(value: lower)
    }
    return Result.ok(value: label)
}

function x509_idna_to_ascii(name: string) -> Result<string, Error> {
    if name.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: empty IDNA name"))
    }
    let mutable working = name
    let mutable trailing_dot = false
    if working[working.length() - 1] == '.' then {
        trailing_dot = true
        working = working[from 0 until working.length() - 1]
    }
    if working.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: empty IDNA name"))
    }
    let labels = strings.split(working, ".")
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < labels.length() {
        let converted = x509_idna_label_to_ascii(labels[i])
        when converted is {
            Result.ok(value: label) => {
                if i > 0 then { out.append(".") }
                out.append(label)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    let mutable result = out.to_string()
    if trailing_dot then { result = result + "." }
    if result.length() > 253 then {
        return Result.error(problem: x509_data_error("x509: IDNA name is too long"))
    }
    return Result.ok(value: result)
}

// Converts a certificate DNS name pattern to canonical ASCII form, preserving
// a single leading wildcard label ("*.").
function x509_idna_to_ascii_pattern(name: string) -> Result<string, Error> {
    if name.length() >= 2 and name[0] == '*' and name[1] == '.' then {
        let rest = name[from 2 until name.length()]
        when x509_idna_to_ascii(rest) is {
            Result.ok(value: canonical) => { return Result.ok(value: "*." + canonical) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return x509_idna_to_ascii(name)
}

function x509_idna_to_unicode(name: string) -> Result<string, Error> {
    if name.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: empty IDNA name"))
    }
    let mutable working = name
    let mutable trailing_dot = false
    if working[working.length() - 1] == '.' then {
        trailing_dot = true
        working = working[from 0 until working.length() - 1]
    }
    if working.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: empty IDNA name"))
    }
    let labels = strings.split(working, ".")
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < labels.length() {
        let converted = x509_idna_label_to_unicode(labels[i])
        when converted is {
            Result.ok(value: label) => {
                if i > 0 then { out.append(".") }
                out.append(label)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    let mutable result = out.to_string()
    if trailing_dot then { result = result + "." }
    return Result.ok(value: result)
}

function x509_domain_constraint_match(constraint: string, name: string) -> boolean {
    if not x509_ascii_only(constraint) or not x509_ascii_only(name)  then {
        return false
    }
    let c = x509_ascii_lower(x509_strip_trailing_dots(constraint))
    let n = x509_ascii_lower(x509_strip_trailing_dots(name))
    if c.length() == 0 or n.length() == 0 then {
        return false
    }
    if c[0] == '.' then {
        if c.length() <= 1 or n.length() <= c.length() then {
            return false
        }
        return n[from n.length() - c.length() until n.length()] == c
    }
    if n == c then {
        return true
    }
    let suffix = "." + c
    if n.length() > suffix.length() and n[from n.length() - suffix.length() until n.length()] == suffix then {
        return true
    }
    return false
}

// URI and email host/domain constraints: a non-leading-dot constraint names an
// exact host; a leading-dot constraint matches one or more labels below it and
// never the apex.
function x509_host_constraint_match(constraint: string, host: string) -> boolean {
    if not x509_ascii_only(constraint) or not x509_ascii_only(host)  then {
        return false
    }
    let c = x509_ascii_lower(x509_strip_trailing_dots(constraint))
    let h = x509_ascii_lower(x509_strip_trailing_dots(host))
    if c.length() == 0 or h.length() == 0 then {
        return false
    }
    if c[0] == '.' then {
        if c.length() <= 1 or h.length() <= c.length() then {
            return false
        }
        return h[from h.length() - c.length() until h.length()] == c
    }
    return h == c
}

function x509_email_address_valid(email: string) -> boolean {
    if not x509_ascii_only(email)  then {
        return false
    }
    let at = x509_last_at(email)
    return at > 0 and at + 1 < email.length()
}

// RFC 822 email constraints: complete mailbox (local part compared
// case-sensitively, domain case-insensitively), exact host, or leading-dot
// domain subtree (never the apex host).
function x509_email_constraint_match(constraint: string, email: string) -> boolean {
    if not x509_ascii_only(constraint) or not x509_ascii_only(email)  then {
        return false
    }
    let c = x509_strip_trailing_dots(constraint)
    if c.length() == 0 or email.length() == 0 then {
        return false
    }
    if x509_ascii_contains(c, '@')  then {
        let cat = x509_last_at(c)
        if cat <= 0 or cat + 1 >= c.length() then {
            return false
        }
        let eat = x509_last_at(email)
        if eat <= 0 or eat + 1 >= email.length() then {
            return false
        }
        if c[from 0 until cat] != email[from 0 until eat] then {
            return false
        }
        let c_domain = x509_ascii_lower(c[from cat + 1 until c.length()])
        let e_domain = x509_ascii_lower(x509_strip_trailing_dots(email[from eat + 1 until email.length()]))
        return c_domain == e_domain
    }
    let eat = x509_last_at(email)
    if eat <= 0 or eat + 1 >= email.length() then {
        return false
    }
    let domain = email[from eat + 1 until email.length()]
    return x509_host_constraint_match(c, domain)
}

// Extracts the host from an absolute hierarchical URI.  Handles scheme
// validation, userinfo (last '@' in the authority), bracketed IPv6 literals,
// port separators, and query/fragment/path delimiters.  Returns "" when no
// authority/host can be extracted.
function x509_uri_host(uri: string) -> string {
    let n = uri.length()
    if n == 0  then {
        return ""
    }
    let first_code = uri[0] as integer
    if not ((first_code >= 65 and first_code <= 90) or (first_code >= 97 and first_code <= 122))  then {
        return ""
    }
    let mutable i = 1
    let mutable scheme_done = false
    while i < n and not scheme_done {
        let ch = uri[i]
        let code = ch as integer
        if ch == ':'  then {
            scheme_done = true
        } else {
            let char_ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or ch == '+' or ch == '-' or ch == '.'
            if not char_ok  then {
                return ""
            }
            i += 1
        }
    }
    if not scheme_done or i + 2 >= n  then {
        return ""
    }
    if uri[i] != ':' or uri[i + 1] != '/' or uri[i + 2] != '/'  then {
        return ""
    }
    let start = i + 3
    if start >= n  then {
        return ""
    }
    let mutable auth_end = start
    while auth_end < n and uri[auth_end] != '/' and uri[auth_end] != '?' and uri[auth_end] != '#' {
        auth_end += 1
    }
    if auth_end <= start  then {
        return ""
    }
    let mutable host_start = start
    let mutable k = start
    while k < auth_end {
        if uri[k] == '@'  then {
            host_start = k + 1
        }
        k += 1
    }
    if host_start >= auth_end  then {
        return ""
    }
    if uri[host_start] == '['  then {
        let mutable close = host_start + 1
        while close < auth_end and uri[close] != ']' {
            close += 1
        }
        if close >= auth_end or close <= host_start + 1  then {
            return ""
        }
        if close + 1 < auth_end  then {
            if uri[close + 1] != ':'  then {
                return ""
            }
            let mutable p = close + 2
            while p < auth_end {
                let pc = uri[p] as integer
                if pc < 48 or pc > 57  then {
                    return ""
                }
                p += 1
            }
        }
        return uri[from host_start + 1 until close]
    }
    let mutable colon = -1
    let mutable j = host_start
    while j < auth_end {
        if uri[j] == ':'  then {
            if colon >= 0  then {
                return ""
            }
            colon = j
        }
        j += 1
    }
    let mutable host_end = auth_end
    if colon >= 0  then {
        host_end = colon
        let mutable p = colon + 1
        while p < auth_end {
            let pc = uri[p] as integer
            if pc < 48 or pc > 57  then {
                return ""
            }
            p += 1
        }
    }
    if host_end <= host_start  then {
        return ""
    }
    return uri[from host_start until host_end]
}

// RFC 5280 URI constraint hosts must be fully qualified domain names (not an
// IPv4/IPv6 address literal and not a single-label name).
function x509_uri_host_valid(host: string) -> boolean {
    if host.length() == 0  then {
        return false
    }
    if not x509_ascii_only(host) then {
        return false
    }
    let h = x509_ascii_lower(x509_strip_trailing_dots(host))
    if h.length() == 0  then {
        return false
    }
    let mutable i = 0
    while i < h.length() {
        if h[i] == ':'  then {
            return false
        }
        i += 1
    }
    when netip.parse_addr(h) is {
        Result.ok(value: _) => { return false }
        Result.error(problem: e) => { }
    }
    let mutable has_dot = false
    let mutable label_len = 0
    let mutable label_start = 0
    i = 0
    while i < h.length() {
        let ch = h[i]
        let code = ch as integer
        if ch == '.'  then {
            if label_len == 0 or label_len > 63  then {
                return false
            }
            if h[label_start] == '-' or h[i - 1] == '-'  then {
                return false
            }
            has_dot = true
            label_len = 0
            label_start = i + 1
        } else {
            let char_ok = (code >= 48 and code <= 57) or (code >= 97 and code <= 122) or ch == '-'
            if not char_ok  then {
                return false
            }
            label_len += 1
        }
        i += 1
    }
    if label_len == 0 or label_len > 63  then {
        return false
    }
    if h[label_start] == '-' or h[h.length() - 1] == '-'  then {
        return false
    }
    return has_dot
}

function x509_uri_constraint_match(constraint: string, uri: string) -> boolean {
    let host = x509_uri_host(uri)
    if not x509_uri_host_valid(host)  then {
        return false
    }
    return x509_host_constraint_match(constraint, host)
}

function x509_ip_constraint_match(ip: string, range: string) -> boolean {
    when netip.parse_addr(ip) is {
        Result.error(problem: e) => { return false }
        Result.ok(value: addr) => {
            if netip.addr_zone(addr).length() > 0  then {
                return false
            }
            when netip.parse_prefix(range) is {
                Result.error(problem: e) => { return false }
                Result.ok(value: prefix) => { return netip.prefix_contains(prefix, addr) }
            }
        }
    }
    return false
}

function x509_constraint_value_valid(kind: integer, value: string) -> boolean {
    if kind == 0 then {
        return value.length() > 0 and x509_ascii_only(value)
    }
    if kind == 1  then {
        return x509_email_address_valid(value)
    }
    if kind == 2  then {
        return x509_uri_host_valid(x509_uri_host(value))
    }
    if kind == 3  then {
        when netip.parse_addr(value) is {
            Result.error(problem: e) => { return false }
            Result.ok(value: addr) => {
                return netip.addr_zone(addr).length() == 0
            }
        }
        return false
    }
    return true
}

function x509_constraint_value_matches(kind: integer, constraint: string, value: string) -> boolean {
    if kind == 0 then { return x509_domain_constraint_match(constraint, value) }
    if kind == 1 then { return x509_email_constraint_match(constraint, value) }
    if kind == 2 then { return x509_uri_constraint_match(constraint, value) }
    return x509_ip_constraint_match(value, constraint)
}

function x509_check_constraint_values(values: [string], permitted: [string], excluded: [string], kind: integer) -> Result<unit, Error> {
    if permitted.length() == 0 and excluded.length() == 0 then {
        return Result.ok(value: ())
    }
    let mutable vi = 0
    while vi < values.length() {
        let value = values[vi]
        if not x509_constraint_value_valid(kind, value) then {
            return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
        }
        let mutable ei = 0
        while ei < excluded.length() {
            if x509_constraint_value_matches(kind, excluded[ei], value) then {
                return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
            }
            ei += 1
        }
        if permitted.length() > 0 then {
            let mutable matched = false
            let mutable pi = 0
            while pi < permitted.length() and not matched {
                if x509_constraint_value_matches(kind, permitted[pi], value) then {
                    matched = true
                }
                pi += 1
            }
            if not matched then {
                return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
            }
        }
        vi += 1
    }
    return Result.ok(value: ())
}

function x509_has_any_name_constraints(cert: X509Certificate) -> boolean {
    if cert.permitted_dns_domains.length() > 0 or cert.excluded_dns_domains.length() > 0 then {
        return true
    }
    if cert.permitted_email_addresses.length() > 0 or cert.excluded_email_addresses.length() > 0 then {
        return true
    }
    if cert.permitted_uri_domains.length() > 0 or cert.excluded_uri_domains.length() > 0 then {
        return true
    }
    if cert.permitted_ip_ranges.length() > 0 or cert.excluded_ip_ranges.length() > 0 then {
        return true
    }
    if cert.permitted_directory_names.length() > 0 or cert.excluded_directory_names.length() > 0 then {
        return true
    }
    return false
}

function x509_has_non_directory_constraints(cert: X509Certificate) -> boolean {
    if cert.permitted_dns_domains.length() > 0 or cert.excluded_dns_domains.length() > 0 then {
        return true
    }
    if cert.permitted_email_addresses.length() > 0 or cert.excluded_email_addresses.length() > 0 then {
        return true
    }
    if cert.permitted_uri_domains.length() > 0 or cert.excluded_uri_domains.length() > 0 then {
        return true
    }
    if cert.permitted_ip_ranges.length() > 0 or cert.excluded_ip_ranges.length() > 0 then {
        return true
    }
    return false
}

function x509_has_subject_alt_names(cert: X509Certificate) -> boolean {
    if cert.dns_names.length() > 0 or cert.email_addresses.length() > 0 then {
        return true
    }
    if cert.uris.length() > 0 or cert.ip_addresses.length() > 0 then {
        return true
    }
    if cert.directory_names.length() > 0 then {
        return true
    }
    return false
}

function x509_has_non_email_non_directory_constraints(cert: X509Certificate) -> boolean {
    if cert.permitted_dns_domains.length() > 0 or cert.excluded_dns_domains.length() > 0 then {
        return true
    }
    if cert.permitted_uri_domains.length() > 0 or cert.excluded_uri_domains.length() > 0 then {
        return true
    }
    if cert.permitted_ip_ranges.length() > 0 or cert.excluded_ip_ranges.length() > 0 then {
        return true
    }
    return false
}

// RFC 5280 legacy rfc822Name fallback: email addresses may be carried as the
// subject DN emailAddress attribute (1.2.840.113549.1.9.1).
function x509_subject_email_addresses(name: PkixName) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < name.names.length() {
        let attr = name.names[i]
        if attr.type == "1.2.840.113549.1.9.1" then {
            out.push(attr.value)
        }
        i += 1
    }
    i = 0
    while i < name.extra_names.length() {
        let attr = name.extra_names[i]
        if attr.type == "1.2.840.113549.1.9.1" then {
            out.push(attr.value)
        }
        i += 1
    }
    return out
}

function x509_oid_is_supported_name_attr(oid: string) -> boolean {
    return oid == pkix.OID_COMMON_NAME or oid == pkix.OID_COUNTRY or oid == pkix.OID_LOCALITY or
        oid == pkix.OID_PROVINCE or oid == pkix.OID_ORGANIZATION or oid == pkix.OID_ORGANIZATIONAL_UNIT or
        oid == pkix.OID_SERIAL_NUMBER or oid == pkix.OID_STREET_ADDRESS or oid == pkix.OID_POSTAL_CODE
}

function x509_canonical_value_equal(first: string, second: string) -> boolean {
    return pkix.canonical_value(first) == pkix.canonical_value(second)
}

function x509_name_supported_fields_canonical_equal(first: PkixName, second: PkixName) -> boolean {
    if not x509_canonical_value_equal(first.common_name, second.common_name) then { return false }
    if not x509_canonical_value_equal(first.country, second.country) then { return false }
    if not x509_canonical_value_equal(first.locality, second.locality) then { return false }
    if not x509_canonical_value_equal(first.province, second.province) then { return false }
    if not x509_canonical_value_equal(first.organization, second.organization) then { return false }
    if not x509_canonical_value_equal(first.organizational_unit, second.organizational_unit) then { return false }
    if not x509_canonical_value_equal(first.serial_number, second.serial_number) then { return false }
    if not x509_canonical_value_equal(first.street_address, second.street_address) then { return false }
    if not x509_canonical_value_equal(first.postal_code, second.postal_code) then { return false }
    return true
}

// RFC 4518-style DN equality: RDN order-insensitive comparison of attributes
// sets (supported fields plus extra OID attributes) after canonicalizing
// each attribute value (ASCII whitespace collapse/trim + ASCII lowercase),
// plus raw DER shortcut.  Two names are equal when they have the same multiset
// of (OID, canonical value) pairs across all parsed RDN attributes.
function x509_attr_canonical_key(attr: PkixAttributeTypeAndValue) -> string {
    return attr.type + "=" + pkix.canonical_value(attr.value)
}

function x509_name_all_attrs(name: PkixName) -> [PkixAttributeTypeAndValue] {
    let mutable attrs: [PkixAttributeTypeAndValue] = []
    let mutable i = 0
    while i < name.names.length() {
        attrs.push(name.names[i])
        i += 1
    }
    i = 0
    while i < name.extra_names.length() {
        attrs.push(name.extra_names[i])
        i += 1
    }
    // Synthesize attributes for the structured fields when the DER-parsed
    // list did not carry them (hand-built PkixName values in tests/APIs).
    x509_name_add_missing_field_attr(name.common_name, pkix.OID_COMMON_NAME, attrs)
    x509_name_add_missing_field_attr(name.country, pkix.OID_COUNTRY, attrs)
    x509_name_add_missing_field_attr(name.locality, pkix.OID_LOCALITY, attrs)
    x509_name_add_missing_field_attr(name.province, pkix.OID_PROVINCE, attrs)
    x509_name_add_missing_field_attr(name.organization, pkix.OID_ORGANIZATION, attrs)
    x509_name_add_missing_field_attr(name.organizational_unit, pkix.OID_ORGANIZATIONAL_UNIT, attrs)
    x509_name_add_missing_field_attr(name.serial_number, pkix.OID_SERIAL_NUMBER, attrs)
    x509_name_add_missing_field_attr(name.street_address, pkix.OID_STREET_ADDRESS, attrs)
    x509_name_add_missing_field_attr(name.postal_code, pkix.OID_POSTAL_CODE, attrs)
    return attrs
}

function x509_attr_list_has_oid(attrs: [PkixAttributeTypeAndValue], oid: string) -> boolean {
    let mutable i = 0
    while i < attrs.length() {
        if attrs[i].type == oid then { return true }
        i += 1
    }
    return false
}

function x509_name_add_missing_field_attr(value: string, oid: string, mutable attrs: [PkixAttributeTypeAndValue]) {
    if value.length() > 0 and not x509_attr_list_has_oid(attrs, oid) then {
        attrs.push(PkixAttributeTypeAndValue(type: oid, value: value))
    }
}

function x509_name_supported_fields_equal(first: PkixName, second: PkixName) -> boolean {
    if not x509_ascii_case_equal(first.common_name, second.common_name)  then { return false }
    if not x509_ascii_case_equal(first.country, second.country)  then { return false }
    if not x509_ascii_case_equal(first.locality, second.locality)  then { return false }
    if not x509_ascii_case_equal(first.province, second.province)  then { return false }
    if not x509_ascii_case_equal(first.organization, second.organization)  then { return false }
    if not x509_ascii_case_equal(first.organizational_unit, second.organizational_unit)  then { return false }
    if not x509_ascii_case_equal(first.serial_number, second.serial_number)  then { return false }
    if not x509_ascii_case_equal(first.street_address, second.street_address)  then { return false }
    if not x509_ascii_case_equal(first.postal_code, second.postal_code)  then { return false }
    return true
}

function x509_name_extra_attrs(name: PkixName) -> [PkixAttributeTypeAndValue] {
    let mutable out: [PkixAttributeTypeAndValue] = []
    let mutable i = 0
    while i < name.names.length() {
        let attr = name.names[i]
        if not x509_oid_is_supported_name_attr(attr.type)  then {
            out.push(attr)
        }
        i += 1
    }
    i = 0
    while i < name.extra_names.length() {
        let attr = name.extra_names[i]
        if not x509_oid_is_supported_name_attr(attr.type)  then {
            out.push(attr)
        }
        i += 1
    }
    return out
}

function x509_attr_list_contains(attrs: [PkixAttributeTypeAndValue], attr_type: string, attr_value: string) -> boolean {
    let mutable i = 0
    while i < attrs.length() {
        if attrs[i].type == attr_type and x509_ascii_case_equal(attrs[i].value, attr_value)  then {
            return true
        }
        i += 1
    }
    return false
}

function x509_extra_attrs_subset(constraint_attrs: [PkixAttributeTypeAndValue], subject_attrs: [PkixAttributeTypeAndValue]) -> boolean {
    let mutable i = 0
    while i < constraint_attrs.length() {
        if not x509_attr_list_contains(subject_attrs, constraint_attrs[i].type, constraint_attrs[i].value)  then {
            return false
        }
        i += 1
    }
    return true
}

function x509_name_is_blank(name: PkixName) -> boolean {
    if name.common_name.length() > 0 or name.country.length() > 0 or name.locality.length() > 0 or
        name.province.length() > 0 or name.organization.length() > 0 or name.organizational_unit.length() > 0 or
        name.serial_number.length() > 0 or name.street_address.length() > 0 or name.postal_code.length() > 0 then {
        return false
    }
    if name.names.length() > 0 or name.extra_names.length() > 0  then {
        return false
    }
    return true
}

// DN equality used for self-issued detection: raw DER equality shortcut plus
// comparison of the supported subject/issuer fields and any extra attributes.
function x509_name_equal(first: PkixName, second: PkixName) -> boolean {
    if first.raw.length() > 0 and second.raw.length() > 0 and bytes.equal(first.raw, second.raw)  then {
        return true
    }
    // Compare canonical (OID, canonical value) attribute multisets so RDN ordering
    // differences and case/whitespace differences compare equal.
    let a = x509_name_all_attrs(first)
    let b = x509_name_all_attrs(second)
    if a.length() != b.length()  then {
        return false
    }
    let mutable used: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        used.push(false)
        i += 1
    }
    let mutable ai = 0
    while ai < a.length() {
        let key = x509_attr_canonical_key(a[ai])
        let mutable found = false
        let mutable bi = 0
        while bi < b.length() and not found {
            if not used[bi] and x509_attr_canonical_key(b[bi]) == key then {
                used[bi] = true
                found = true
            }
            bi += 1
        }
        if not found then {
            return false
        }
        ai += 1
    }
    return true
}

function x509_certificate_self_issued(cert: X509Certificate) -> boolean {
    if x509_name_is_blank(cert.subject) or x509_name_is_blank(cert.issuer)  then {
        return false
    }
    return x509_name_equal(cert.subject, cert.issuer)
}

// DirectoryName constraint containment over the supported DN fields plus any
// unsupported OID attributes present in the parsed name list.  An empty
// constraint DN is the root of the DN subtree; otherwise every populated
// constraint attribute must match the subject attribute (ASCII
// case-insensitive), and the subject may carry additional attributes.
function x509_directory_name_matches(constraint: PkixName, subject: PkixName) -> boolean {
    if x509_name_is_blank(constraint)  then {
        return true
    }
    if x509_name_is_blank(subject)  then {
        return false
    }
    if constraint.common_name.length() > 0 and not x509_canonical_value_equal(constraint.common_name, subject.common_name)  then { return false }
    if constraint.country.length() > 0 and not x509_canonical_value_equal(constraint.country, subject.country)  then { return false }
    if constraint.locality.length() > 0 and not x509_canonical_value_equal(constraint.locality, subject.locality)  then { return false }
    if constraint.province.length() > 0 and not x509_canonical_value_equal(constraint.province, subject.province)  then { return false }
    if constraint.organization.length() > 0 and not x509_canonical_value_equal(constraint.organization, subject.organization)  then { return false }
    if constraint.organizational_unit.length() > 0 and not x509_canonical_value_equal(constraint.organizational_unit, subject.organizational_unit)  then { return false }
    if constraint.serial_number.length() > 0 and not x509_canonical_value_equal(constraint.serial_number, subject.serial_number)  then { return false }
    if constraint.street_address.length() > 0 and not x509_canonical_value_equal(constraint.street_address, subject.street_address)  then { return false }
    if constraint.postal_code.length() > 0 and not x509_canonical_value_equal(constraint.postal_code, subject.postal_code)  then { return false }
    let constraint_extra = x509_name_extra_attrs(constraint)
    let subject_extra = x509_name_extra_attrs(subject)
    return x509_extra_attrs_subset(constraint_extra, subject_extra)
}

function x509_check_name_constraints_for(ca: X509Certificate, subject: X509Certificate, require_sans: boolean) -> Result<unit, Error> {
    if ca.name_constraints_invalid  then {
        return Result.error(problem: x509_data_error("x509: invalid name constraints extension"))
    }
    if not x509_has_any_name_constraints(ca)  then {
        return Result.ok(value: ())
    }
    let legacy_emails = x509_subject_email_addresses(subject.subject)
    let has_san_extension = x509_certificate_has_extension(subject, "2.5.29.17")
    if require_sans and x509_has_non_directory_constraints(ca) and not x509_has_subject_alt_names(subject)  then {
        let only_email_constraints = not x509_has_non_email_non_directory_constraints(ca)
        if not only_email_constraints or legacy_emails.length() == 0 then {
            return Result.error(problem: x509_data_error("x509: issuer has name constraints but leaf doesn't have a SAN extension"))
        }
    }
    when x509_check_constraint_values(subject.dns_names, ca.permitted_dns_domains, ca.excluded_dns_domains, 0) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when x509_check_constraint_values(subject.email_addresses, ca.permitted_email_addresses, ca.excluded_email_addresses, 1) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if not has_san_extension and legacy_emails.length() > 0 then {
        when x509_check_constraint_values(legacy_emails, ca.permitted_email_addresses, ca.excluded_email_addresses, 1) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    when x509_check_constraint_values(subject.uris, ca.permitted_uri_domains, ca.excluded_uri_domains, 2) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when x509_check_constraint_values(subject.ip_addresses, ca.permitted_ip_ranges, ca.excluded_ip_ranges, 3) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let mutable ei = 0
    while ei < ca.excluded_directory_names.length() {
        if x509_directory_name_matches(ca.excluded_directory_names[ei], subject.subject)  then {
            return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
        }
        let mutable di = 0
        while di < subject.directory_names.length() {
            if x509_directory_name_matches(ca.excluded_directory_names[ei], subject.directory_names[di])  then {
                return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
            }
            di += 1
        }
        ei += 1
    }
    if ca.permitted_directory_names.length() > 0  then {
        let subject_blank = x509_name_is_blank(subject.subject)
        let has_directory_sans = subject.directory_names.length() > 0
        let mutable subject_matched = false
        let mutable pi = 0
        while pi < ca.permitted_directory_names.length() and not subject_matched {
            if x509_directory_name_matches(ca.permitted_directory_names[pi], subject.subject)  then {
                subject_matched = true
            }
            pi += 1
        }
        if not (subject_blank and has_directory_sans) and not subject_matched then {
            return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
        }
        let mutable di = 0
        while di < subject.directory_names.length() {
            let mutable matched = false
            let mutable pj = 0
            while pj < ca.permitted_directory_names.length() and not matched {
                if x509_directory_name_matches(ca.permitted_directory_names[pj], subject.directory_names[di])  then {
                    matched = true
                }
                pj += 1
            }
            if not matched then {
                return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized to sign for this name"))
            }
            di += 1
        }
    }
    return Result.ok(value: ())
}

function x509_check_name_constraints(ca: X509Certificate, subject: X509Certificate) -> Result<unit, Error> {
    return x509_check_name_constraints_for(ca, subject, true)
}

function x509_verify_chain_constraints(chain: [X509Certificate], now: string) -> Result<unit, Error> {
    let mutable idx = 0
    while idx < chain.length() {
        let c = chain[idx]
        if c.unhandled_critical_extensions.length() > 0 then {
            return Result.error(problem: x509_data_error("x509: unhandled critical extension"))
        }
        if c.name_constraints_invalid  then {
            return Result.error(problem: x509_data_error("x509: invalid name constraints extension"))
        }
        if now.length() > 0 then {
            if x509_ascii_lower(now) < x509_ascii_lower(c.not_before) or x509_ascii_lower(now) > x509_ascii_lower(c.not_after) then {
                return Result.error(problem: x509_data_error("x509: certificate has expired or is not yet valid"))
            }
        }
        if idx > 0 then {
            if not c.basic_constraints_valid or not c.is_ca then {
                return Result.error(problem: x509_data_error("x509: invalid signature: parent certificate cannot sign this kind of certificate"))
            }
            let mutable has_key_usage = false
            let mutable ei = 0
            while ei < c.extensions.length() {
                if c.extensions[ei].id == "2.5.29.15" then { has_key_usage = true }
                ei += 1
            }
            if has_key_usage and (c.key_usage & 32) == 0 then {
                return Result.error(problem: x509_data_error("x509: invalid signature: parent certificate cannot sign this kind of certificate"))
            }
            let mutable non_self_issued_below = 0
            let mutable mi = 1
            while mi < idx {
                if not x509_certificate_self_issued(chain[mi])  then {
                    non_self_issued_below += 1
                }
                mi += 1
            }
            if c.max_path_len_zero then {
                if non_self_issued_below > 0 then {
                    return Result.error(problem: x509_data_error("x509: too many intermediates for path length constraint"))
                }
            } else if c.max_path_len > 0 and non_self_issued_below > c.max_path_len then {
                return Result.error(problem: x509_data_error("x509: too many intermediates for path length constraint"))
            }
            let mutable subject_idx = 0
            while subject_idx < idx {
                let mutable check_subject = true
                if subject_idx > 0 and x509_certificate_self_issued(chain[subject_idx])  then {
                    check_subject = false
                }
                if check_subject  then {
                    when x509_check_name_constraints_for(c, chain[subject_idx], subject_idx == 0) is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: _) => { }
                    }
                }
                subject_idx += 1
            }
        }
        idx += 1
    }
    return Result.ok(value: ())
}

function x509_certificate_has_extension(cert: X509Certificate, oid: string) -> boolean {
    let mutable i = 0
    while i < cert.extensions.length() {
        if cert.extensions[i].id == oid then { return true }
        i += 1
    }
    i = 0
    while i < cert.extra_extensions.length() {
        if cert.extra_extensions[i].id == oid then { return true }
        i += 1
    }
    return false
}

function x509_string_list_contains(items: [string], wanted: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function x509_string_list_push_unique(mutable items: [string], wanted: string) {
    if not x509_string_list_contains(items, wanted) then {
        items.push(wanted)
    }
}

function x509_certificate_policy_list(cert: X509Certificate) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    if cert.policy_identifiers.length() > 0 then {
        while i < cert.policy_identifiers.length() {
            x509_string_list_push_unique(out, cert.policy_identifiers[i])
            i += 1
        }
    } else {
        while i < cert.policies.length() {
            x509_string_list_push_unique(out, cert.policies[i])
            i += 1
        }
    }
    return out
}

function x509_chain_check_key_usages(chain: [X509Certificate], usages: [integer]) -> Result<unit, Error> {
    if usages.length() == 0 then {
        return Result.ok(value: ())
    }
    let mutable i = 0
    while i < usages.length() {
        if usages[i] == 0 then { return Result.ok(value: ()) }
        i += 1
    }
    let mutable ci = 0
    while ci < chain.length() {
        let cert = chain[ci]
        let has_eku = x509_certificate_has_extension(cert, "2.5.29.37") or cert.ext_key_usage.length() > 0 or cert.unknown_ext_key_usage.length() > 0
        if has_eku then {
            let mutable has_any = false
            let mutable ei = 0
            while ei < cert.ext_key_usage.length() {
                if cert.ext_key_usage[ei] == 0 then { has_any = true }
                ei += 1
            }
            if not has_any then {
                let mutable ui = 0
                while ui < usages.length() {
                    if not x509_int_list_contains(cert.ext_key_usage, usages[ui]) then {
                        if ci == 0 then {
                            return Result.error(problem: x509_data_error("x509: certificate specifies an incompatible key usage"))
                        }
                        return Result.error(problem: x509_data_error("x509: a root or intermediate certificate is not authorized for an extended key usage: " + x509_ext_key_usage_string(usages[ui])))
                    }
                    ui += 1
                }
            }
        }
        ci += 1
    }
    return Result.ok(value: ())
}

function x509_verify_chain_policies(chain: [X509Certificate], requested: [X509OID]) -> Result<unit, Error> {
    let any_policy = "2.5.29.32.0"
    let mutable requested_list: [string] = []
    let mutable ri = 0
    while ri < requested.length() {
        x509_string_list_push_unique(requested_list, requested[ri].dotted)
        ri += 1
    }
    let mutable active_any = false
    let mutable active: [string] = []
    let mutable explicit_state = -1
    let mutable inhibit_any_state = -1
    let mutable mapping_state = -1
    if requested_list.length() == 0 or x509_string_list_contains(requested_list, any_policy) then {
        active_any = true
    } else {
        active = requested_list
        explicit_state = 0
    }
    let n = chain.length()
    let mutable pos = n - 1
    while pos >= 0 {
        let cert = chain[pos]
        let is_trust_anchor = pos == n - 1
        let has_policies_ext = x509_certificate_has_extension(cert, "2.5.29.32")
        let cert_policies = x509_certificate_policy_list(cert)
        let cert_has_any = x509_string_list_contains(cert_policies, any_policy)
        let mutable any_allowed = true
        if inhibit_any_state == 0 then { any_allowed = false }
        if has_policies_ext then {
            if cert_policies.length() == 0 then {
                active = []
                active_any = false
            } else if active_any then {
                let mutable concrete: [string] = []
                let mutable ci = 0
                while ci < cert_policies.length() {
                    if cert_policies[ci] != any_policy then {
                        x509_string_list_push_unique(concrete, cert_policies[ci])
                    }
                    ci += 1
                }
                if concrete.length() > 0 then {
                    active = concrete
                    active_any = false
                } else if cert_has_any and any_allowed then {
                    active_any = true
                    active = []
                } else {
                    active_any = false
                    active = []
                }
            } else {
                let mutable next: [string] = []
                let mutable ai = 0
                while ai < active.length() {
                    let p = active[ai]
                    if x509_string_list_contains(cert_policies, p) or (cert_has_any and any_allowed) then {
                        x509_string_list_push_unique(next, p)
                    }
                    ai += 1
                }
                active = next
            }
        } else {
            if not is_trust_anchor then {
                if explicit_state == 0 then {
                    return Result.error(problem: x509_data_error("x509: certificate does not contain a certificate policies extension"))
                }
                active = []
                active_any = false
            }
        }
        if not active_any and active.length() > 0 and cert.is_ca and mapping_state != 0 and cert.policy_mappings.length() > 0 then {
            let mutable mapped: [string] = []
            let mutable mi = 0
            while mi < active.length() {
                let p = active[mi]
                let mutable found_mapping = false
                let mutable kj = 0
                while kj < cert.policy_mappings.length() {
                    let mapping = cert.policy_mappings[kj]
                    if mapping.issuer_domain_policy == p then {
                        x509_string_list_push_unique(mapped, mapping.subject_domain_policy)
                        found_mapping = true
                    }
                    kj += 1
                }
                if not found_mapping then {
                    x509_string_list_push_unique(mapped, p)
                }
                mi += 1
            }
            active = mapped
        }
        if cert.require_explicit_policy_zero or cert.require_explicit_policy > 0 then {
            let mutable k = cert.require_explicit_policy
            if cert.require_explicit_policy_zero then { k = 0 }
            if explicit_state < 0 or k < explicit_state then { explicit_state = k }
        }
        if cert.inhibit_policy_mapping_zero or cert.inhibit_policy_mapping > 0 then {
            let mutable k = cert.inhibit_policy_mapping
            if cert.inhibit_policy_mapping_zero then { k = 0 }
            if mapping_state < 0 or k < mapping_state then { mapping_state = k }
        }
        if cert.inhibit_any_policy_zero or cert.inhibit_any_policy > 0 then {
            let mutable k = cert.inhibit_any_policy
            if cert.inhibit_any_policy_zero then { k = 0 }
            if inhibit_any_state < 0 or k < inhibit_any_state then { inhibit_any_state = k }
        }
        if not x509_certificate_self_issued(cert) then {
            if explicit_state > 0 then { explicit_state -= 1 }
            if inhibit_any_state > 0 then { inhibit_any_state -= 1 }
            if mapping_state > 0 then { mapping_state -= 1 }
        }
        pos -= 1
    }
    if explicit_state == 0 then {
        if not active_any and active.length() == 0 then {
            return Result.error(problem: x509_data_error("x509: certificate policies do not satisfy policy constraints"))
        }
    }
    return Result.ok(value: ())
}

function x509_validate_complete_chain(chain: [X509Certificate], now: string, usages: [integer], policies: [X509OID]) -> Result<unit, Error> {
    when x509_verify_chain_constraints(chain, now) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let root = chain[chain.length() - 1]
    when x509_check_constraints_for(root, chain) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when x509_chain_check_key_usages(chain, usages) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when x509_verify_chain_policies(chain, policies) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: ())
}

function x509_chain_contains_raw(chain: [X509Certificate], candidate: X509Certificate) -> boolean {
    let mutable i = 0
    while i < chain.length() {
        if bytes.equal(chain[i].raw, candidate.raw) then {
            return true
        }
        i += 1
    }
    return false
}

function x509_candidate_compatible(current: X509Certificate, candidate: X509Certificate, chain: [X509Certificate]) -> boolean {
    if not bytes.equal(current.issuer_raw, candidate.subject_raw) then {
        return false
    }
    if x509_chain_contains_raw(chain, candidate) then {
        return false
    }
    return x509_verify_signature(current.raw_tbs, current.signature_algorithm, current.signature, candidate.public_key)
}

function x509_search_chain(current: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, mutable chain: [X509Certificate], now: string, usages: [integer], policies: [X509OID], mutable state: X509ChainSearchState) {
    if state.found then {
        return
    }
    if chain.length() >= 11 then {
        state.too_long = true
        return
    }
    let mutable ri = 0
    while ri < roots.certs.length() and not state.found {
        let candidate = roots.certs[ri]
        if x509_candidate_compatible(current, candidate, chain) then {
            chain.push(candidate)
            let outcome = x509_validate_complete_chain(chain, now, usages, policies)
            when outcome is {
                Result.ok(value: _) => {
                    state.found = true
                }
                Result.error(problem: e) => {
                    state.saw_complete = true
                    if state.message.length() == 0 then {
                        state.message = e.message
                    }
                }
            }
            chain.pop()
        }
        ri += 1
    }
    if state.found then {
        return
    }
    let mutable ii = 0
    while ii < intermediates.certs.length() and not state.found {
        let candidate = intermediates.certs[ii]
        if not x509_cert_pool_contains(roots, candidate) then {
            if x509_candidate_compatible(current, candidate, chain) then {
                chain.push(candidate)
                x509_search_chain(candidate, roots, intermediates, chain, now, usages, policies, state)
                chain.pop()
            }
        }
        ii += 1
    }
}

function x509_verify_chain_with_options(cert: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, usages: [integer], policies: [X509OID]) -> Result<unit, Error> {
    if dns_name.length() > 0 then {
        let host_result = x509_certificate_verify_hostname(cert, dns_name)
        when host_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    if now.length() > 0 then {
        if x509_ascii_lower(now) < x509_ascii_lower(cert.not_before) or x509_ascii_lower(now) > x509_ascii_lower(cert.not_after) then {
            return Result.error(problem: x509_data_error("x509: certificate has expired or is not yet valid"))
        }
    }
    let mutable chain: [X509Certificate] = []
    chain.push(cert)
    if x509_cert_pool_contains(roots, cert) then {
        return x509_validate_complete_chain(chain, now, usages, policies)
    }
    let mutable state = X509ChainSearchState(found: false, saw_complete: false, message: "", too_long: false)
    x509_search_chain(cert, roots, intermediates, chain, now, usages, policies, state)
    if state.found then {
        return Result.ok(value: ())
    }
    if state.message.length() > 0 then {
        return Result.error(problem: x509_data_error(state.message))
    }
    if state.too_long then {
        return Result.error(problem: x509_data_error("x509: certificate chain too long"))
    }
    return Result.error(problem: x509_data_error("x509: certificate signed by unknown authority"))
}

function x509_verify_chain(cert: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string) -> Result<unit, Error> {
    let mutable usages: [integer] = []
    let mutable policies: [X509OID] = []
    return x509_verify_chain_with_options(cert, roots, intermediates, dns_name, now, usages, policies)
}

// ------------------------------------------------------------- CertPool

function x509_new_cert_pool() -> X509CertPool {
    let mutable certs: [X509Certificate] = []
    return X509CertPool(certs: certs)
}

function x509_cert_pool_add_cert(mutable pool: X509CertPool, cert: X509Certificate) {
    pool.certs.push(cert)
}

function x509_cert_pool_clone(pool: X509CertPool) -> X509CertPool {
    let mutable certs: [X509Certificate] = []
    let mutable i = 0
    while i < pool.certs.length() {
        certs.push(pool.certs[i])
        i += 1
    }
    return X509CertPool(certs: certs)
}

function x509_cert_pool_equal(first: X509CertPool, second: X509CertPool) -> boolean {
    if first.certs.length() != second.certs.length() then {
        return false
    }
    let mutable i = 0
    while i < first.certs.length() {
        if not x509_cert_pool_contains(second, first.certs[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function x509_cert_pool_subjects(pool: X509CertPool) -> [Bytes] {
    let mutable subjects: [Bytes] = []
    let mutable i = 0
    while i < pool.certs.length() {
        subjects.push(pool.certs[i].subject_raw)
        i += 1
    }
    return subjects
}

function x509_cert_pool_append_certs_from_pem(mutable pool: X509CertPool, pem_text: string) -> integer {
    let marker = "-----BEGIN "
    let mutable added = 0
    let mutable search = 0
    while search < pem_text.length() {
        let mutable found = -1
        let mutable i = search
        while i + marker.length() <= pem_text.length() {
            if pem_text[from i until i + marker.length()] == marker then {
                found = i
                i = pem_text.length()
            } else {
                i += 1
            }
        }
        if found < 0 then {
            search = pem_text.length()
        } else {
            let block = x509_pem_decode(pem_text[from found until pem_text.length()])
            when block is {
                Result.ok(value: pem) => {
                    if pem.type_name == "CERTIFICATE" then {
                        let cert = x509_parse_certificate(pem.bytes)
                        when cert is {
                            Result.ok(value: c) => {
                                pool.certs.push(c)
                                added += 1
                            }
                            Result.error(problem: e) => { }
                        }
                    }
                }
                Result.error(problem: e) => { }
            }
            let mutable next = found + marker.length()
            while next < pem_text.length() and pem_text[next] != '-' {
                next += 1
            }
            while next < pem_text.length() and pem_text[next] != '\n' {
                next += 1
            }
            search = next + 1
        }
    }
    return added
}

// ------------------------------------------------------------- keys / CSR / CRL / marshal

function x509_parse_pkcs1_public_key(der: Bytes) -> Result<RsaPublicKey, Error> {
    let node = x509_der_node(der, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: fields) => {
                    if fields.length() < 2 then {
                        return Result.error(problem: x509_data_error("x509: invalid PKCS#1 public key"))
                    }
                    let n_result = x509_der_positive_bigint(fields[0])
                    let e_result = x509_der_positive_bigint(fields[1])
                    when n_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: nv) => {
                            when e_result is {
                                Result.ok(value: ev) => { return Result.ok(value: rsa.public_key(nv, ev)) }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid PKCS#1 public key"))
}

function x509_parse_pkcs1_private_key(der: Bytes) -> Result<RsaPrivateKey, Error> {
    let node = x509_der_node(der, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: fields) => {
                    if fields.length() < 6 then {
                        return Result.error(problem: x509_data_error("x509: invalid PKCS#1 private key"))
                    }
                    let n_res = x509_der_positive_bigint(fields[1])
                    let e_res = x509_der_positive_bigint(fields[2])
                    let d_res = x509_der_positive_bigint(fields[3])
                    let p_res = x509_der_positive_bigint(fields[4])
                    let q_res = x509_der_positive_bigint(fields[5])
                    let mutable n = bigint_from_integer(0)
                    let mutable e = bigint_from_integer(0)
                    let mutable d = bigint_from_integer(0)
                    let mutable p = bigint_from_integer(0)
                    let mutable q = bigint_from_integer(0)
                    when n_res is { Result.ok(value: v) => { n = v }
                                        Result.error(problem: e2) => { } }
                    when e_res is { Result.ok(value: v) => { e = v }
                                        Result.error(problem: e2) => { } }
                    when d_res is { Result.ok(value: v) => { d = v }
                                        Result.error(problem: e2) => { } }
                    when p_res is { Result.ok(value: v) => { p = v }
                                        Result.error(problem: e2) => { } }
                    when q_res is { Result.ok(value: v) => { q = v }
                                        Result.error(problem: e2) => { } }
                    return Result.ok(value: rsa.private_key(rsa.public_key(n, e), d, p, q))
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid PKCS#1 private key"))
}

function x509_parse_ec_private_key(der: Bytes) -> Result<EcdsaPrivateKey, Error> {
    let node = x509_der_node(der, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: fields) => {
                    if fields.length() < 2 then {
                        return Result.error(problem: x509_data_error("x509: invalid EC private key"))
                    }
                    let mutable curve = elliptic.p256()
                    let mutable i = 2
                    while i < fields.length() {
                        let f = fields[i]
                        if f.tag_class == 2 and f.tag == 0 then {
                            let oid_node = x509_der_children(f)
                            when oid_node is {
                                Result.ok(value: oid_children) => {
                                    if oid_children.length() >= 1 then {
                                        let oid = x509_der_oid(oid_children[0])
                                        when oid is {
                                            Result.ok(value: curve_oid) => {
                                                let curve_name = x509_ec_curve_from_oid(curve_oid)
                                                if curve_name.length() > 0 then {
                                                    curve = x509_ec_curve_for_name(curve_name)
                                                }
                                            }
                                            Result.error(problem: e) => { }
                                        }
                                    }
                                }
                                Result.error(problem: e) => { }
                            }
                        }
                        i += 1
                    }
                    let key_bytes = x509_der_octet_string(fields[1])
                    when key_bytes is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: raw) => {
                            let field_len = (curve.bits + 7) / 8
                            let mutable scalar = raw
                            if bytes.length(scalar) < field_len then {
                                let padded = bytes.new(field_len)
                                let mutable pad = field_len - bytes.length(scalar)
                                while pad > 0 { bytes.append(padded, 0); pad -= 1 }
                                bytes.append_bytes(padded, scalar)
                                scalar = padded
                            }
                            if bytes.length(scalar) > field_len then {
                                scalar = bytes.slice(scalar, bytes.length(scalar) - field_len, bytes.length(scalar))
                            }
                            return ecdsa.private_key_from_bytes(curve, scalar)
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid EC private key"))
}

function x509_parse_pkcs8_private_key(der: Bytes) -> Result<X509PrivateKey, Error> {
    let node = x509_der_node(der, 0)
    when node is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let kids = x509_der_children(root)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: fields) => {
                    if fields.length() < 3 then {
                        return Result.error(problem: x509_data_error("x509: invalid PKCS#8 private key"))
                    }
                    let alg_result = x509_parse_algorithm(fields[1])
                    let payload_result = x509_der_octet_string(fields[2])
                    when alg_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: alg) => {
                            when payload_result is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: payload) => {
                                    if alg.algorithm == "1.2.840.113549.1.1.1" then {
                                        let rsa_key = x509_parse_pkcs1_private_key(payload)
                                        when rsa_key is {
                                            Result.ok(value: k) => {
                                                return Result.ok(value: X509PrivateKey(kind: "RSA", rsa_key: k, ec_key: x509_dummy_ec_private(), ed25519_seed: bytes.new()))
                                            }
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                        }
                                    }
                                    if alg.algorithm == "1.2.840.10045.2.1" then {
                                        let ec_key = x509_parse_ec_private_key(payload)
                                        when ec_key is {
                                            Result.ok(value: k) => {
                                                return Result.ok(value: X509PrivateKey(kind: "ECDSA", rsa_key: x509_dummy_rsa_private(), ec_key: k, ed25519_seed: bytes.new()))
                                            }
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                        }
                                    }
                                    if alg.algorithm == "1.3.101.112" then {
                                        let inner = x509_der_node(payload, 0)
                                        when inner is {
                                            Result.ok(value: n) => {
                                                let seed_result = x509_der_octet_string(n)
                                                when seed_result is {
                                                    Result.ok(value: seed) => {
                                                        return Result.ok(value: X509PrivateKey(kind: "Ed25519", rsa_key: x509_dummy_rsa_private(), ec_key: x509_dummy_ec_private(), ed25519_seed: seed))
                                                    }
                                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                                }
                                            }
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                        }
                                    }
                                    return Result.error(problem: x509_data_error("x509: unsupported PKCS#8 key algorithm"))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid PKCS#8 private key"))
}

function x509_parse_certificate_request(der: Bytes) -> Result<X509CertificateRequest, Error> {
    let root = x509_der_node(der, 0)
    when root is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: r) => {
            if r.tag_class != 0 or r.tag != 16 or not r.constructed then {
                return Result.error(problem: x509_data_error("x509: certificate request is not a SEQUENCE"))
            }
            if r.end != bytes.length(der) then {
                return Result.error(problem: x509_data_error("x509: trailing data after certificate request"))
            }
            let kids = x509_der_children(r)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: parts) => {
                    if parts.length() != 3 then {
                        return Result.error(problem: x509_data_error("x509: invalid certificate request"))
                    }
                    let info = parts[0]
                    if info.tag_class != 0 or info.tag != 16 or not info.constructed then {
                        return Result.error(problem: x509_data_error("x509: invalid certificate request"))
                    }
                    let info_kids = x509_der_children(info)
                    when info_kids is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: fields) => {
                            if fields.length() < 3 then {
                                return Result.error(problem: x509_data_error("x509: truncated certificate request"))
                            }
                            let version_result = x509_der_integer_small(fields[0])
                            let mutable version = 0
                            when version_result is {
                                Result.ok(value: v) => { version = v }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let subject_result = x509_parse_name(fields[1])
                            let mutable subject = pkix.name_new()
                            when subject_result is {
                                Result.ok(value: n) => { subject = n }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let spki_result = x509_parse_spki(fields[2])
                            let mutable public_key = x509_dummy_public_key()
                            when spki_result is {
                                Result.ok(value: k) => { public_key = k }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let alg_result = x509_parse_algorithm(parts[1])
                            let mutable sig_oid = ""
                            let mutable sig_name = ""
                            when alg_result is {
                                Result.ok(value: a) => {
                                    sig_oid = a.algorithm
                                    sig_name = x509_signature_algorithm_from_alg(a)
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            if sig_oid == "1.2.840.113549.1.1.10" and sig_name.length() == 0 then {
                                return Result.error(problem: x509_data_error("x509: unsupported RSASSA-PSS hash algorithm"))
                            }
                            let sig_result = x509_der_bit_string_aligned(parts[2])
                            let mutable sig = bytes.new()
                            when sig_result is {
                                Result.ok(value: b) => { sig = b }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let mutable dns: [string] = []
                            let mutable csr_attributes: [PkixAttributeTypeAndValueSET] = []
                            let mutable csr_extensions: [PkixExtension] = []
                            let mutable csr_extra: [PkixExtension] = []
                            let mutable csr_emails: [string] = []
                            let mutable csr_ips: [string] = []
                            let mutable csr_uris: [string] = []
                            if fields.length() > 3 then {
                                let attr_nodes = x509_der_children(fields[3])
                                when attr_nodes is {
                                    Result.ok(value: attrs) => {
                                        let mutable ai = 0
                                        while ai < attrs.length() {
                                            let afields = x509_der_children(attrs[ai])
                                            when afields is {
                                                Result.ok(value: alist) => {
                                                    if alist.length() >= 2 then {
                                                        let aoid_res = x509_der_oid(alist[0])
                                                        let mutable aoid = ""
                                                        when aoid_res is {
                                                            Result.ok(value: o) => { aoid = o }
                                                            Result.error(problem: e) => { }
                                                        }
                                                        let mutable groups: [[PkixAttributeTypeAndValue]] = []
                                                        let val_children = x509_der_children(alist[1])
                                                        when val_children is {
                                                            Result.ok(value: vals) => {
                                                                let mutable vi = 0
                                                                while vi < vals.length() {
                                                                    let mutable group: [PkixAttributeTypeAndValue] = []
                                                                    if aoid == "1.2.840.113549.1.9.14" then {
                                                                        let exts_res = x509_parse_extensions(vals[vi])
                                                                        when exts_res is {
                                                                            Result.ok(value: exts) => {
                                                                                let mutable ei = 0
                                                                                while ei < exts.length() {
                                                                                    csr_extensions.push(exts[ei])
                                                                                    if exts[ei].id == "2.5.29.17" then {
                                                                                        let mutable temp = x509_dummy_certificate()
                                                                                        let applied = x509_apply_san(temp, exts[ei].value)
                                                                                        let mutable k1 = 0
                                                                                        while k1 < temp.dns_names.length() { dns.push(temp.dns_names[k1]); k1 += 1 }
                                                                                        let mutable k2 = 0
                                                                                        while k2 < temp.email_addresses.length() { csr_emails.push(temp.email_addresses[k2]); k2 += 1 }
                                                                                        let mutable k3 = 0
                                                                                        while k3 < temp.ip_addresses.length() { csr_ips.push(temp.ip_addresses[k3]); k3 += 1 }
                                                                                        let mutable k4 = 0
                                                                                        while k4 < temp.uris.length() { csr_uris.push(temp.uris[k4]); k4 += 1 }
                                                                                    }
                                                                                    ei += 1
                                                                                }
                                                                            }
                                                                            Result.error(problem: e) => { }
                                                                        }
                                                                    } else {
                                                                        group.push(PkixAttributeTypeAndValue(type: aoid, value: ""))
                                                                    }
                                                                    groups.push(group)
                                                                    vi += 1
                                                                }
                                                            }
                                                            Result.error(problem: e) => { }
                                                        }
                                                        csr_attributes.push(PkixAttributeTypeAndValueSET(type: aoid, value: groups))
                                                    }
                                                }
                                                Result.error(problem: e) => { }
                                            }
                                            ai += 1
                                        }
                                    }
                                    Result.error(problem: e) => { }
                                }
                            }
                            return Result.ok(value: X509CertificateRequest(
                                raw: der, raw_tbs: x509_der_raw(info), version: version, subject: subject,
                                raw_subject: x509_der_raw(fields[1]), public_key: public_key,
                                raw_spki: x509_der_raw(fields[2]),
                                signature_algorithm: sig_name,
                                signature: sig, dns_names: dns,
                                public_key_algorithm: public_key.algorithm,
                                raw_signature_algorithm: x509_der_raw(parts[1]),
                                attributes: csr_attributes, email_addresses: csr_emails,
                                extensions: csr_extensions, extra_extensions: csr_extra,
                                ip_addresses: csr_ips, uris: csr_uris))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid certificate request"))
}

function x509_parse_crl(der: Bytes) -> Result<X509RevocationList, Error> {
    let root = x509_der_node(der, 0)
    when root is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: r) => {
            if r.tag_class != 0 or r.tag != 16 or not r.constructed then {
                return Result.error(problem: x509_data_error("x509: CRL is not a SEQUENCE"))
            }
            if r.end != bytes.length(der) then {
                return Result.error(problem: x509_data_error("x509: trailing data after CRL"))
            }
            let kids = x509_der_children(r)
            when kids is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: parts) => {
                    if parts.length() != 3 then {
                        return Result.error(problem: x509_data_error("x509: invalid CRL"))
                    }
                    let tbs = parts[0]
                    if tbs.tag_class != 0 or tbs.tag != 16 or not tbs.constructed then {
                        return Result.error(problem: x509_data_error("x509: invalid TBSCertList"))
                    }
                    let tbs_kids = x509_der_children(tbs)
                    when tbs_kids is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: fields) => {
                            if fields.length() < 4 then {
                                return Result.error(problem: x509_data_error("x509: truncated CRL"))
                            }
                            let mutable index = 0
                            if fields[0].tag_class == 0 and fields[0].tag == 2 then {
                                let version = x509_der_integer_small(fields[0])
                                when version is {
                                    Result.ok(value: v) => { }
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                }
                                index = 1
                            }
                            let tbs_sig_node = fields[index]
                            let tbs_alg_result = x509_parse_algorithm(tbs_sig_node)
                            when tbs_alg_result is {
                                Result.ok(value: a) => {
                                    let tbs_name = x509_signature_algorithm_from_alg(a)
                                    if a.algorithm == "1.2.840.113549.1.1.10" and tbs_name.length() == 0 then {
                                        return Result.error(problem: x509_data_error("x509: unsupported RSASSA-PSS hash algorithm"))
                                    }
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let alg_result = x509_parse_algorithm(parts[1])
                            let mutable sig_oid = ""
                            let mutable sig_name = ""
                            when alg_result is {
                                Result.ok(value: a) => {
                                    sig_oid = a.algorithm
                                    sig_name = x509_signature_algorithm_from_alg(a)
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            if sig_oid == "1.2.840.113549.1.1.10" and sig_name.length() == 0 then {
                                return Result.error(problem: x509_data_error("x509: unsupported RSASSA-PSS hash algorithm"))
                            }
                            if not bytes.equal(x509_der_raw(tbs_sig_node), x509_der_raw(parts[1])) then {
                                return Result.error(problem: x509_data_error("x509: signature algorithm mismatch between TBSCertList and CRL"))
                            }
                            let issuer_result = x509_parse_name(fields[index + 1])
                            let mutable issuer = pkix.name_new()
                            when issuer_result is {
                                Result.ok(value: n) => { issuer = n }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let mutable this_update = ""
                            let mutable next_update = ""
                            let mutable revoked: [X509RevocationListEntry] = []
                            let mutable crl_extensions: [PkixExtension] = []
                            let mutable crl_extra: [PkixExtension] = []
                            let mutable crl_authority_key_id = bytes.new()
                            let mutable crl_number = bigint_from_integer(0)
                            let mutable k = index + 2
                            while k < fields.length() {
                                if fields[k].tag_class == 0 and (fields[k].tag == 23 or fields[k].tag == 24) then {
                                    let t = x509_der_time(fields[k])
                                    when t is {
                                        Result.ok(value: s) => {
                                            if this_update.length() == 0 then {
                                                this_update = s
                                            } else if next_update.length() == 0 then {
                                                next_update = s
                                            } else {
                                                return Result.error(problem: x509_data_error("x509: invalid CRL time field"))
                                            }
                                        }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                                if fields[k].tag_class == 2 and fields[k].tag == 0 then {
                                    if not fields[k].constructed then {
                                        return Result.error(problem: x509_data_error("x509: invalid CRL extensions"))
                                    }
                                    let wrapped = x509_der_children(fields[k])
                                    when wrapped is {
                                        Result.ok(value: w) => {
                                            if w.length() != 1 then {
                                                return Result.error(problem: x509_data_error("x509: invalid CRL extensions"))
                                            }
                                            let parsed_exts = x509_parse_extensions(w[0])
                                            when parsed_exts is {
                                                Result.ok(value: ext_list) => {
                                                    crl_extensions = ext_list
                                                    let mutable e = 0
                                                    while e < ext_list.length() {
                                                        let ext = ext_list[e]
                                                        if ext.id == "2.5.29.20" then {
                                                            let n = x509_der_node(ext.value, 0)
                                                            when n is {
                                                                Result.ok(value: node) => {
                                                                    let num = x509_der_positive_bigint(node)
                                                                    when num is {
                                                                        Result.ok(value: v) => { crl_number = v }
                                                                        Result.error(problem: err) => { return Result.error(problem: err) }
                                                                    }
                                                                }
                                                                Result.error(problem: err) => { return Result.error(problem: err) }
                                                            }
                                                        }
                                                        if ext.id == "2.5.29.35" then {
                                                            let n = x509_der_node(ext.value, 0)
                                                            when n is {
                                                                Result.ok(value: root) => {
                                                                    let kids = x509_der_children(root)
                                                                    when kids is {
                                                                        Result.ok(value: key_fields) => {
                                                                            let mutable q = 0
                                                                            while q < key_fields.length() {
                                                                                if key_fields[q].tag_class == 2 and key_fields[q].tag == 0 then {
                                                                                    crl_authority_key_id = x509_der_content(key_fields[q])
                                                                                }
                                                                                q += 1
                                                                            }
                                                                        }
                                                                        Result.error(problem: err) => { return Result.error(problem: err) }
                                                                    }
                                                                }
                                                                Result.error(problem: err) => { return Result.error(problem: err) }
                                                            }
                                                        }
                                                        e += 1
                                                    }
                                                }
                                                Result.error(problem: err) => { return Result.error(problem: err) }
                                            }
                                        }
                                        Result.error(problem: err) => { return Result.error(problem: err) }
                                    }
                                }
                                if fields[k].tag_class == 0 and fields[k].tag == 16 then {
                                    let entries = x509_der_children(fields[k])
                                    when entries is {
                                        Result.ok(value: list) => {
                                            let mutable j = 0
                                            while j < list.length() {
                                                let rk = x509_der_children(list[j])
                                                when rk is {
                                                    Result.ok(value: rfields) => {
                                                        if rfields.length() < 2 or rfields.length() > 3 then {
                                                            return Result.error(problem: x509_data_error("x509: invalid revoked certificate entry"))
                                                        }
                                                        let sres = x509_der_positive_bigint(rfields[0])
                                                        let mutable serial = bigint_from_integer(0)
                                                        when sres is {
                                                            Result.ok(value: s) => { serial = s }
                                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                                        }
                                                        let tres = x509_der_time(rfields[1])
                                                        let mutable rtime = ""
                                                        when tres is {
                                                            Result.ok(value: s) => { rtime = s }
                                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                                        }
                                                        let mutable exts: [PkixExtension] = []
                                                        let mutable reason_code = 0
                                                        if rfields.length() > 2 then {
                                                            let ext_res = x509_parse_extensions(rfields[2])
                                                            when ext_res is {
                                                                Result.ok(value: ext_list) => {
                                                                    exts = ext_list
                                                                    let mutable ei = 0
                                                                    while ei < ext_list.length() {
                                                                        if ext_list[ei].id == "2.5.29.21" then {
                                                                            let n = x509_der_node(ext_list[ei].value, 0)
                                                                            when n is {
                                                                                Result.ok(value: node) => {
                                                                                    let rv = x509_node_integer_content(node)
                                                                                    when rv is {
                                                                                        Result.ok(value: v) => { reason_code = v }
                                                                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                                                                    }
                                                                                }
                                                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                                                            }
                                                                        }
                                                                        ei += 1
                                                                    }
                                                                }
                                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                                            }
                                                        }
                                                        let mutable entry_extra: [PkixExtension] = []
                                                        revoked.push(X509RevocationListEntry(serial_number: serial, revocation_time: rtime, extensions: exts, extra_extensions: entry_extra, raw: x509_der_raw(list[j]), reason_code: reason_code))
                                                    }
                                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                                }
                                                j += 1
                                            }
                                        }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                                k += 1
                            }
                            let sig_result = x509_der_bit_string_aligned(parts[2])
                            let mutable signature = bytes.new()
                            when sig_result is {
                                Result.ok(value: b) => { signature = b }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            return Result.ok(value: X509RevocationList(
                                raw: der, raw_tbs: x509_der_raw(tbs), issuer: issuer,
                                raw_issuer: x509_der_raw(fields[index + 1]),
                                signature_algorithm: sig_name,
                                raw_signature_algorithm: x509_der_raw(parts[1]),
                                signature: signature, this_update: this_update, next_update: next_update, revoked: revoked,
                                extensions: crl_extensions, extra_extensions: crl_extra, authority_key_id: crl_authority_key_id, number: crl_number))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: x509_data_error("x509: invalid CRL"))
}

function x509_marshal_pkix_public_key(key: X509PublicKey) -> Bytes {
    if key.algorithm == "RSA" then {
        let rsa_body = bytes.new()
        bytes.append_bytes(rsa_body, x509_der_integer_encode(key.rsa_n))
        bytes.append_bytes(rsa_body, x509_der_integer_encode(key.rsa_e))
        let rsa_der = x509_der_sequence(rsa_body)
        let bit_content = bytes.new()
        bytes.append(bit_content, 0)
        bytes.append_bytes(bit_content, rsa_der)
        let alg_body = bytes.new()
        bytes.append_bytes(alg_body, x509_der_oid_encode("1.2.840.113549.1.1.1"))
        bytes.append_bytes(alg_body, x509_der_null())
        let body = bytes.new()
        bytes.append_bytes(body, x509_der_sequence(alg_body))
        bytes.append_bytes(body, x509_der_encode(3, bit_content))
        return x509_der_sequence(body)
    }
    if key.algorithm == "ECDSA" then {
        let bit_content = bytes.new()
        bytes.append(bit_content, 0)
        bytes.append_bytes(bit_content, key.raw)
        let alg_body = bytes.new()
        bytes.append_bytes(alg_body, x509_der_oid_encode("1.2.840.10045.2.1"))
        let curve_oid = x509_ec_curve_oid(key.curve)
        if curve_oid.length() == 0 then {
            errors.panic("x509: unknown elliptic curve " + key.curve)
        }
        bytes.append_bytes(alg_body, x509_der_oid_encode(curve_oid))
        let body = bytes.new()
        bytes.append_bytes(body, x509_der_sequence(alg_body))
        bytes.append_bytes(body, x509_der_encode(3, bit_content))
        return x509_der_sequence(body)
    }
    let bit_content = bytes.new()
    bytes.append(bit_content, 0)
    bytes.append_bytes(bit_content, key.raw)
    let alg_body = bytes.new()
    bytes.append_bytes(alg_body, x509_der_oid_encode("1.3.101.112"))
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_sequence(alg_body))
    bytes.append_bytes(body, x509_der_encode(3, bit_content))
    return x509_der_sequence(body)
}

function x509_marshal_pkcs1_public_key(key: RsaPublicKey) -> Bytes {
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(key.n))
    bytes.append_bytes(body, x509_der_integer_encode(key.e))
    return x509_der_sequence(body)
}

function x509_public_key_from_rsa(key: RsaPublicKey) -> X509PublicKey {
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(key.n))
    bytes.append_bytes(body, x509_der_integer_encode(key.e))
    return X509PublicKey(algorithm: "RSA", oid: "1.2.840.113549.1.1.1", curve: "", raw: x509_der_sequence(body), rsa_n: key.n, rsa_e: key.e, ec_x: bigint_from_integer(0), ec_y: bigint_from_integer(0))
}

function x509_public_key_from_ecdsa(key: EcdsaPublicKey) -> X509PublicKey {
    let curve_name = key.curve.name
    return X509PublicKey(algorithm: "ECDSA", oid: "1.2.840.10045.2.1", curve: curve_name, raw: ecdsa.marshal_public_key(key), rsa_n: bigint_from_integer(0), rsa_e: bigint_from_integer(0), ec_x: key.point.x, ec_y: key.point.y)
}

function x509_public_key_from_ecdsa_curve(curve: EllipticCurveParams, x: BigInt, y: BigInt) -> X509PublicKey {
    return X509PublicKey(algorithm: "ECDSA", oid: "1.2.840.10045.2.1", curve: curve.name, raw: elliptic.marshal(curve, elliptic.point(x, y)), rsa_n: bigint_from_integer(0), rsa_e: bigint_from_integer(0), ec_x: x, ec_y: y)
}

function x509_public_key_from_ed25519(public: Bytes) -> X509PublicKey {
    return X509PublicKey(algorithm: "Ed25519", oid: "1.3.101.112", curve: "", raw: public, rsa_n: bigint_from_integer(0), rsa_e: bigint_from_integer(0), ec_x: bigint_from_integer(0), ec_y: bigint_from_integer(0))
}


// ------------------------------------------------------------- OID and enum helpers

function x509_oid_new(dotted: string) -> Result<X509OID, Error> {
    if dotted.length() == 0 then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    let mutable parts: [integer] = []
    let mutable current = 0
    let mutable digits = 0
    let mutable i = 0
    while i < dotted.length() {
        let ch = dotted[i]
        let code = ch as integer
        if code == 46 then {
            if digits == 0 then {
                return Result.error(problem: x509_data_error("x509: invalid OID"))
            }
            parts.push(current)
            current = 0
            digits = 0
        } else {
            if code < 48 or code > 57 then {
                return Result.error(problem: x509_data_error("x509: invalid OID"))
            }
            current = current * 10 + (code - 48)
            digits += 1
        }
        i += 1
    }
    if digits == 0 then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    parts.push(current)
    if parts.length() < 2 then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    if parts[0] > 2 or (parts[0] < 2 and parts[1] >= 40) then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    return Result.ok(value: X509OID(dotted: dotted))
}

function x509_oid_string(oid: X509OID) -> string {
    return oid.dotted
}

function x509_oid_equal(first: X509OID, second: X509OID) -> boolean {
    return first.dotted == second.dotted
}

function x509_oid_equal_asn1_oid(oid: X509OID, other: string) -> boolean {
    return oid.dotted == other
}

function x509_oid_from_ints(parts: [integer]) -> Result<X509OID, Error> {
    if parts.length() < 2 then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    if parts[0] < 0 or parts[1] < 0 then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    if parts[0] > 2 or (parts[0] < 2 and parts[1] >= 40) then {
        return Result.error(problem: x509_data_error("x509: invalid OID"))
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < parts.length() {
        if i > 0 then { out.append(".") }
        out.append(string(parts[i]))
        i += 1
    }
    return Result.ok(value: X509OID(dotted: out.to_string()))
}

function x509_oid_from_asn1_oid(dotted: string) -> Result<X509OID, Error> {
    return x509_oid_new(dotted)
}

function x509_oid_marshal_binary(oid: X509OID) -> Result<Bytes, Error> {
    let encoded = x509_der_oid_encode(oid.dotted)
    let node = x509_der_node(encoded, 0)
    when node is {
        Result.ok(value: n) => { return Result.ok(value: x509_der_content(n)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: x509_data_error("x509: invalid OID"))
}

function x509_oid_marshal_text(oid: X509OID) -> Bytes {
    return bytes.from_string(oid.dotted)
}

function x509_oid_unmarshal_text(data: Bytes) -> Result<X509OID, Error> {
    let text = bytes.to_string(data)
    when text is {
        Result.ok(value: t) => { return x509_oid_new(t) }
        Result.error(problem: e) => { return Result.error(problem: x509_data_error("x509: invalid OID text")) }
    }
    return Result.error(problem: x509_data_error("x509: invalid OID text"))
}

function x509_oid_unmarshal_binary(data: Bytes) -> Result<X509OID, Error> {
    let wrapped = x509_der_encode(6, data)
    let node = x509_der_node(wrapped, 0)
    when node is {
        Result.ok(value: n) => {
            let dotted = x509_der_oid(n)
            when dotted is {
                Result.ok(value: t) => { return x509_oid_new(t) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: x509_data_error("x509: invalid OID"))
}

function x509_oid_append_binary(oid: X509OID, prefix: Bytes) -> Result<Bytes, Error> {
    let data = x509_oid_marshal_binary(oid)
    when data is {
        Result.ok(value: raw) => {
            let out = bytes.new()
            bytes.append_bytes(out, prefix)
            bytes.append_bytes(out, raw)
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: x509_data_error("x509: invalid OID"))
}

function x509_oid_append_text(oid: X509OID, prefix: Bytes) -> Result<Bytes, Error> {
    let out = bytes.new()
    bytes.append_bytes(out, prefix)
    bytes.append_bytes(out, bytes.from_string(oid.dotted))
    return Result.ok(value: out)
}

function x509_key_usage_string(usage: integer) -> string {
    if usage == 1 then { return "digitalSignature" }
    if usage == 2 then { return "contentCommitment" }
    if usage == 4 then { return "keyEncipherment" }
    if usage == 8 then { return "dataEncipherment" }
    if usage == 16 then { return "keyAgreement" }
    if usage == 32 then { return "keyCertSign" }
    if usage == 64 then { return "cRLSign" }
    if usage == 128 then { return "encipherOnly" }
    if usage == 256 then { return "decipherOnly" }
    return "KeyUsage(" + string(usage) + ")"
}

function x509_ext_key_usage_string(eku: integer) -> string {
    if eku == 0 then { return "anyExtendedKeyUsage" }
    if eku == 1 then { return "serverAuth" }
    if eku == 2 then { return "clientAuth" }
    if eku == 3 then { return "codeSigning" }
    if eku == 4 then { return "emailProtection" }
    if eku == 5 then { return "ipsecEndSystem" }
    if eku == 6 then { return "ipsecTunnel" }
    if eku == 7 then { return "ipsecUser" }
    if eku == 8 then { return "timeStamping" }
    if eku == 9 then { return "OCSPSigning" }
    if eku == 10 then { return "msSGC" }
    if eku == 11 then { return "nsSGC" }
    if eku == 12 then { return "msCodeComms" }
    if eku == 13 then { return "kernelCode" }
    return "ExtKeyUsage(" + string(eku) + ")"
}

function x509_ext_key_usage_oid(eku: integer) -> X509OID {
    if eku == 0 then { return X509OID(dotted: "2.5.29.37.0") }
    if eku == 1 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.1") }
    if eku == 2 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.2") }
    if eku == 3 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.3") }
    if eku == 4 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.4") }
    if eku == 5 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.5") }
    if eku == 6 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.6") }
    if eku == 7 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.7") }
    if eku == 8 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.8") }
    if eku == 9 then { return X509OID(dotted: "1.3.6.1.5.5.7.3.9") }
    if eku == 10 then { return X509OID(dotted: "1.3.6.1.4.1.311.10.3.3") }
    if eku == 11 then { return X509OID(dotted: "2.16.840.1.113730.4.1") }
    if eku == 12 then { return X509OID(dotted: "1.3.6.1.4.1.311.2.1.22") }
    if eku == 13 then { return X509OID(dotted: "1.3.6.1.4.1.311.61.1.1") }
    errors.panic("x509: unknown ExtKeyUsage")
    return X509OID(dotted: "")
}

function x509_signature_algorithm_string(name: string) -> string {
    return name
}

function x509_public_key_algorithm_string(name: string) -> string {
    return name
}


// ------------------------------------------------------------- CSR/CRL verification and options

function x509_certificate_request_check_signature(request: X509CertificateRequest) -> Result<unit, Error> {
    if not x509_verify_signature(request.raw_tbs, request.signature_algorithm, request.signature, request.public_key) then {
        return Result.error(problem: x509_data_error("x509: certificate request signature verification failed"))
    }
    return Result.ok(value: ())
}

function x509_revocation_list_check_signature_from(crl: X509RevocationList, issuer: X509Certificate) -> Result<unit, Error> {
    if not bytes.equal(crl.raw_issuer, issuer.subject_raw) then {
        return Result.error(problem: x509_data_error("x509: CRL signed by unknown authority"))
    }
    if not x509_verify_signature(crl.raw_tbs, crl.signature_algorithm, crl.signature, issuer.public_key) then {
        return Result.error(problem: x509_data_error("x509: CRL signature verification failed"))
    }
    return Result.ok(value: ())
}

function x509_verify_options() -> X509VerifyOptions {
    let mutable usages: [integer] = []
    let mutable policies: [X509OID] = []
    return X509VerifyOptions(
        dns_name: "",
        intermediates: x509_new_cert_pool(),
        roots: x509_new_cert_pool(),
        current_time: "",
        key_usages: usages,
        max_constraint_comparisons: 0,
        certificate_policies: policies)
}

function x509_int_list_contains(items: [integer], wanted: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function x509_certificate_verify_with_options(cert: X509Certificate, options: X509VerifyOptions) -> Result<unit, Error> {
    return x509_verify_chain_with_options(cert, options.roots, options.intermediates, options.dns_name, options.current_time, options.key_usages, options.certificate_policies)
}

function x509_certificate_invalid_error_error(e: X509CertificateInvalidError) -> string {
    if e.reason == X509_NOT_AUTHORIZED_TO_SIGN then {
        return "x509: certificate is not authorized to sign other certificates"
    }
    if e.reason == X509_EXPIRED then {
        return "x509: certificate has expired or is not yet valid: " + e.detail
    }
    if e.reason == X509_CA_NOT_AUTHORIZED_FOR_THIS_NAME then {
        return "x509: a root or intermediate certificate is not authorized to sign for this name: " + e.detail
    }
    if e.reason == X509_CA_NOT_AUTHORIZED_FOR_EXT_KEY_USAGE then {
        return "x509: a root or intermediate certificate is not authorized for an extended key usage: " + e.detail
    }
    if e.reason == X509_TOO_MANY_INTERMEDIATES then {
        return "x509: too many intermediates for path length constraint"
    }
    if e.reason == X509_INCOMPATIBLE_USAGE then {
        return "x509: certificate specifies an incompatible key usage"
    }
    if e.reason == X509_NAME_MISMATCH then {
        return "x509: issuer name does not match subject from issuing certificate"
    }
    if e.reason == X509_NAME_CONSTRAINTS_WITHOUT_SANS then {
        return "x509: issuer has name constraints but leaf doesn't have a SAN extension"
    }
    if e.reason == X509_UNCONSTRAINED_NAME then {
        return "x509: issuer has name constraints but leaf contains unknown or unconstrained name: " + e.detail
    }
    if e.reason == X509_NO_VALID_CHAINS then {
        if e.detail.length() > 0 then {
            return "x509: no valid chains built: " + e.detail
        }
        return "x509: no valid chains built"
    }
    return "x509: unknown error"
}

function x509_constraint_violation_error_error(e: X509ConstraintViolationError) -> string {
    return "x509: invalid signature: parent certificate cannot sign this kind of certificate"
}

function x509_hostname_error_error(h: X509HostnameError) -> string {
    let cert = h.certificate
    let mutable valid = ""
    let mutable i = 0
    while i < cert.dns_names.length() {
        if valid.length() > 0 then { valid = valid + ", " }
        valid = valid + cert.dns_names[i]
        i += 1
    }
    let mutable j = 0
    while j < cert.ip_addresses.length() {
        if valid.length() > 0 then { valid = valid + ", " }
        valid = valid + cert.ip_addresses[j]
        j += 1
    }
    if valid.length() == 0 then {
        return "x509: certificate is not valid for any names, but wanted to match " + h.host
    }
    return "x509: certificate is valid for " + valid + ", not " + h.host
}

function x509_insecure_algorithm_error_error(e: X509InsecureAlgorithmError) -> string {
    return "x509: cannot verify signature: insecure algorithm " + e.algorithm
}

function x509_system_roots_error_error(e: X509SystemRootsError) -> string {
    let base = "x509: failed to load system roots and no roots provided"
    when e.err is {
        Option.some(value: inner) => { return base + "; " + inner.message }
        Option.none => { return base }
    }
    return base
}

function x509_system_roots_error_unwrap(e: X509SystemRootsError) -> Option<Error> {
    return e.err
}

function x509_unhandled_critical_extension_error(e: X509UnhandledCriticalExtension) -> string {
    return "x509: unhandled critical extension"
}

function x509_unknown_authority_error_error(e: X509UnknownAuthorityError) -> string {
    return "x509: certificate signed by unknown authority"
}

// ------------------------------------------------------------- PEM encryption (RFC 1423)

function x509_pem_cipher_name(cipher_kind: integer) -> string {
    if cipher_kind == X509_PEMCIPHER_DES then { return "DES-CBC" }
    if cipher_kind == X509_PEMCIPHER_3DES then { return "DES-EDE3-CBC" }
    if cipher_kind == X509_PEMCIPHER_AES128 then { return "AES-128-CBC" }
    if cipher_kind == X509_PEMCIPHER_AES192 then { return "AES-192-CBC" }
    if cipher_kind == X509_PEMCIPHER_AES256 then { return "AES-256-CBC" }
    return ""
}

function x509_pem_cipher_from_name(name: string) -> integer {
    if name == "DES-CBC" then { return X509_PEMCIPHER_DES }
    if name == "DES-EDE3-CBC" then { return X509_PEMCIPHER_3DES }
    if name == "AES-128-CBC" then { return X509_PEMCIPHER_AES128 }
    if name == "AES-192-CBC" then { return X509_PEMCIPHER_AES192 }
    if name == "AES-256-CBC" then { return X509_PEMCIPHER_AES256 }
    return 0
}

function x509_pem_key_size(cipher_kind: integer) -> integer {
    if cipher_kind == X509_PEMCIPHER_DES then { return 8 }
    if cipher_kind == X509_PEMCIPHER_3DES then { return 24 }
    if cipher_kind == X509_PEMCIPHER_AES128 then { return 16 }
    if cipher_kind == X509_PEMCIPHER_AES192 then { return 24 }
    if cipher_kind == X509_PEMCIPHER_AES256 then { return 32 }
    return 0
}

function x509_pem_block_size(cipher_kind: integer) -> integer {
    if cipher_kind == X509_PEMCIPHER_DES or cipher_kind == X509_PEMCIPHER_3DES then { return 8 }
    if cipher_kind == X509_PEMCIPHER_AES128 or cipher_kind == X509_PEMCIPHER_AES192 or cipher_kind == X509_PEMCIPHER_AES256 then { return 16 }
    return 0
}

function x509_pem_derive_key(password: Bytes, salt: Bytes, key_size: integer) -> Bytes {
    let out = bytes.new()
    let mutable digest = bytes.new()
    while bytes.length(out) < key_size {
        let input = bytes.new()
        bytes.append_bytes(input, digest)
        bytes.append_bytes(input, password)
        bytes.append_bytes(input, salt)
        digest = crypto.md5(input)
        bytes.append_bytes(out, digest)
    }
    return bytes.slice(out, 0, key_size)
}

function x509_pem_xor(first: Bytes, second: Bytes, length: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < length {
        bytes.append(out, (bytes.at(first, i) ^ bytes.at(second, i)) & 255)
        i += 1
    }
    return out
}

function x509_pem_cbc8(use_3des: boolean, encrypt: boolean, key: Bytes, iv: Bytes, data: Bytes) -> Result<Bytes, Error> {
    let mutable d1 = des.new_cipher(bytes.new())
    let mutable tdes = des.new_triple_des_cipher(bytes.new())
    let mutable kind_ok = false
    if use_3des then {
        when des.new_triple_des_cipher(key) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: cipher) => { tdes = cipher; kind_ok = true }
        }
    } else {
        when des.new_cipher(key) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: cipher) => { d1 = cipher; kind_ok = true }
        }
    }
    let out = bytes.new()
    let mutable previous = bytes.copy(iv)
    let mutable offset = 0
    let total = bytes.length(data)
    while offset < total {
        let block_in = bytes.slice(data, offset, offset + 8)
        if encrypt then {
            let xored = x509_pem_xor(block_in, previous, 8)
            if use_3des then {
                when des.triple_encrypt_block(tdes, xored) is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: enc) => {
                        bytes.append_bytes(out, enc)
                        previous = enc
                    }
                }
            } else {
                when des.encrypt_block(d1, xored) is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: enc) => {
                        bytes.append_bytes(out, enc)
                        previous = enc
                    }
                }
            }
        } else {
            if use_3des then {
                when des.triple_decrypt_block(tdes, block_in) is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: dec) => {
                        bytes.append_bytes(out, x509_pem_xor(dec, previous, 8))
                        previous = block_in
                    }
                }
            } else {
                when des.decrypt_block(d1, block_in) is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: dec) => {
                        bytes.append_bytes(out, x509_pem_xor(dec, previous, 8))
                        previous = block_in
                    }
                }
            }
        }
        offset += 8
    }
    return Result.ok(value: out)
}

function x509_pem_cbc16(key: Bytes, encrypt: boolean, iv: Bytes, data: Bytes) -> Result<Bytes, Error> {
    let cipher_result = aes.new_cipher(key)
    when cipher_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: cipher) => {
            let out = bytes.new()
            let mutable previous = bytes.copy(iv)
            let mutable offset = 0
            let total = bytes.length(data)
            while offset < total {
                let block_in = bytes.slice(data, offset, offset + 16)
                if encrypt then {
                    let xored = x509_pem_xor(block_in, previous, 16)
                    let enc_result = aes.encrypt_block(cipher, xored)
                    when enc_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: enc) => {
                            bytes.append_bytes(out, enc)
                            previous = enc
                        }
                    }
                } else {
                    let dec_result = aes.decrypt_block(cipher, block_in)
                    when dec_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: dec) => {
                            bytes.append_bytes(out, x509_pem_xor(dec, previous, 16))
                            previous = block_in
                        }
                    }
                }
                offset += 16
            }
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: x509_error("x509: AES cipher initialization failed"))
}

function x509_pem_cbc_crypt(cipher_kind: integer, encrypt: boolean, key: Bytes, iv: Bytes, data: Bytes) -> Result<Bytes, Error> {
    if cipher_kind == X509_PEMCIPHER_DES then {
        return x509_pem_cbc8(false, encrypt, key, iv, data)
    }
    if cipher_kind == X509_PEMCIPHER_3DES then {
        return x509_pem_cbc8(true, encrypt, key, iv, data)
    }
    if cipher_kind == X509_PEMCIPHER_AES128 or cipher_kind == X509_PEMCIPHER_AES192 or cipher_kind == X509_PEMCIPHER_AES256 then {
        return x509_pem_cbc16(key, encrypt, iv, data)
    }
    return Result.error(problem: x509_error("x509: unknown encryption mode"))
}

function x509_pem_header(block: X509PemBlock, key: string) -> Option<string> {
    let mutable i = 0
    while i < block.headers.length() {
        if block.headers[i].length() >= 2 and block.headers[i][0] == key then {
            return Option.some(value: block.headers[i][1])
        }
        i += 1
    }
    return Option.none
}

function x509_is_encrypted_pem_block(block: X509PemBlock) -> boolean {
    when x509_pem_header(block, "DEK-Info") is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function x509_encrypt_pem_block(block_type: string, data: Bytes, password: Bytes, cipher_kind: integer) -> Result<X509PemBlock, Error> {
    let cipher_name = x509_pem_cipher_name(cipher_kind)
    if cipher_name.length() == 0 then {
        return Result.error(problem: x509_error("x509: unknown encryption mode"))
    }
    let key_size = x509_pem_key_size(cipher_kind)
    let block_size = x509_pem_block_size(cipher_kind)
    let random = crypto.random_bytes(block_size)
    let mutable iv = bytes.new()
    when random is {
        Result.error(problem: e) => { return Result.error(problem: x509_error("x509: cannot generate IV: " + e.message)) }
        Result.ok(value: r) => { iv = r }
    }
    let salt = bytes.slice(iv, 0, 8)
    let key = x509_pem_derive_key(password, salt, key_size)
    let pad = block_size - (bytes.length(data) % block_size)
    let padded = bytes.copy(data)
    let mutable pi = 0
    while pi < pad {
        bytes.append(padded, pad)
        pi += 1
    }
    let encrypted = x509_pem_cbc_crypt(cipher_kind, true, key, iv, padded)
    when encrypted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ciphertext) => {
            let mutable headers: [[string]] = []
            headers.push(["Proc-Type", "4,ENCRYPTED"])
            headers.push(["DEK-Info", cipher_name + "," + hex.encode(iv)])
            return Result.ok(value: X509PemBlock(type_name: block_type, bytes: ciphertext, headers: headers))
        }
    }
    return Result.error(problem: x509_error("x509: PEM encryption failed"))
}

function x509_decrypt_pem_block(block: X509PemBlock, password: Bytes) -> Result<Bytes, Error> {
    let dek = x509_pem_header(block, "DEK-Info")
    let mutable dek_text = ""
    when dek is {
        Option.none => { return Result.error(problem: x509_error("x509: no DEK-Info header in block")) }
        Option.some(value: v) => { dek_text = v }
    }
    let comma = strings.find(dek_text, ",")
    let mutable mode = ""
    let mutable hex_iv = ""
    when comma is {
        Option.none => { return Result.error(problem: x509_error("x509: malformed DEK-Info header")) }
        Option.some(value: pos) => {
            mode = dek_text[from 0 until pos]
            hex_iv = strings.trim(dek_text[from pos + 1 until dek_text.length()])
        }
    }
    let cipher_kind = x509_pem_cipher_from_name(mode)
    if cipher_kind == 0 then {
        return Result.error(problem: x509_error("x509: unknown encryption mode"))
    }
    let block_size = x509_pem_block_size(cipher_kind)
    let iv_result = hex.decode(hex_iv)
    let mutable iv = bytes.new()
    when iv_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => { iv = data }
    }
    if bytes.length(iv) != block_size then {
        return Result.error(problem: x509_error("x509: incorrect IV size"))
    }
    if bytes.length(block.bytes) % block_size != 0 then {
        return Result.error(problem: x509_error("x509: encrypted PEM data is not a multiple of the block size"))
    }
    let key = x509_pem_derive_key(password, bytes.slice(iv, 0, 8), x509_pem_key_size(cipher_kind))
    let decrypted = x509_pem_cbc_crypt(cipher_kind, false, key, iv, block.bytes)
    when decrypted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let dlen = bytes.length(data)
            if dlen == 0 or dlen % block_size != 0 then {
                return Result.error(problem: x509_error("x509: invalid padding"))
            }
            let last = bytes.at(data, dlen - 1) & 255
            if dlen < last or last == 0 or last > block_size then {
                return Result.error(problem: x509_error(X509_INCORRECT_PASSWORD_ERROR))
            }
            let mutable idx = dlen - last
            while idx < dlen {
                if (bytes.at(data, idx) & 255) != last then {
                    return Result.error(problem: x509_error(X509_INCORRECT_PASSWORD_ERROR))
                }
                idx += 1
            }
            return Result.ok(value: bytes.slice(data, 0, dlen - last))
        }
    }
    return Result.error(problem: x509_error("x509: PEM decryption failed"))
}

// ------------------------------------------------------------- private key marshaling

function x509_marshal_pkcs1_private_key(key: RsaPrivateKey) -> Bytes {
    let pre = rsa.precomputed_values(key)
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(bigint_from_integer(0)))
    bytes.append_bytes(body, x509_der_integer_encode(key.public_key.n))
    bytes.append_bytes(body, x509_der_integer_encode(key.public_key.e))
    bytes.append_bytes(body, x509_der_integer_encode(key.d))
    bytes.append_bytes(body, x509_der_integer_encode(key.p))
    bytes.append_bytes(body, x509_der_integer_encode(key.q))
    bytes.append_bytes(body, x509_der_integer_encode(pre.dp))
    bytes.append_bytes(body, x509_der_integer_encode(pre.dq))
    bytes.append_bytes(body, x509_der_integer_encode(pre.qinv))
    return x509_der_sequence(body)
}

function x509_ec_curve_oid(curve_name: string) -> string {
    if curve_name == "P-224" then { return "1.3.132.0.33" }
    if curve_name == "P-256" then { return "1.2.840.10045.3.1.7" }
    if curve_name == "P-384" then { return "1.3.132.0.34" }
    if curve_name == "P-521" then { return "1.3.132.0.35" }
    return ""
}

function x509_marshal_ec_private_key(key: EcdsaPrivateKey) -> Result<Bytes, Error> {
    let curve = key.public_key.curve
    let curve_oid = x509_ec_curve_oid(curve.name)
    if curve_oid.length() == 0 then {
        return Result.error(problem: x509_error("x509: unknown elliptic curve"))
    }
    let field_bytes = (curve.bits + 7) / 8
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(bigint_from_integer(1)))
    let scalar = elliptic.to_bytes_be(key.d, field_bytes)
    bytes.append_bytes(body, x509_der_encode(4, scalar))
    bytes.append_bytes(body, x509_der_encode(160, x509_der_oid_encode(curve_oid)))
    let public_point = elliptic.marshal(curve, key.public_key.point)
    let bit_content = bytes.new()
    bytes.append(bit_content, 0)
    bytes.append_bytes(bit_content, public_point)
    bytes.append_bytes(body, x509_der_encode(161, x509_der_encode(3, bit_content)))
    return Result.ok(value: x509_der_sequence(body))
}

function x509_marshal_pkcs8_private_key(key: X509PrivateKey) -> Result<Bytes, Error> {
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(bigint_from_integer(0)))
    if key.kind == "RSA" then {
        let alg_body = bytes.new()
        bytes.append_bytes(alg_body, x509_der_oid_encode("1.2.840.113549.1.1.1"))
        bytes.append_bytes(alg_body, x509_der_null())
        bytes.append_bytes(body, x509_der_sequence(alg_body))
        bytes.append_bytes(body, x509_der_encode(4, x509_marshal_pkcs1_private_key(key.rsa_key)))
        return Result.ok(value: x509_der_sequence(body))
    }
    if key.kind == "ECDSA" then {
        let curve_oid = x509_ec_curve_oid(key.ec_key.public_key.curve.name)
        if curve_oid.length() == 0 then {
            return Result.error(problem: x509_error("x509: unknown elliptic curve"))
        }
        let alg_body = bytes.new()
        bytes.append_bytes(alg_body, x509_der_oid_encode("1.2.840.10045.2.1"))
        bytes.append_bytes(alg_body, x509_der_oid_encode(curve_oid))
        bytes.append_bytes(body, x509_der_sequence(alg_body))
        let inner = x509_marshal_ec_private_key(key.ec_key)
        when inner is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: der) => {
                bytes.append_bytes(body, x509_der_encode(4, der))
                return Result.ok(value: x509_der_sequence(body))
            }
        }
    }
    if key.kind == "Ed25519" then {
        let alg_body = bytes.new()
        bytes.append_bytes(alg_body, x509_der_oid_encode("1.3.101.112"))
        bytes.append_bytes(body, x509_der_sequence(alg_body))
        bytes.append_bytes(body, x509_der_encode(4, x509_der_encode(4, key.ed25519_seed)))
        return Result.ok(value: x509_der_sequence(body))
    }
    return Result.error(problem: x509_error("x509: unsupported private key type"))
}

function x509_certificate_check_crl_signature(cert: X509Certificate, crl: X509RevocationList) -> Result<unit, Error> {
    return x509_revocation_list_check_signature_from(crl, cert)
}


// ------------------------------------------------------ certificate creation

function x509_one_byte(value: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, value & 255)
    return out
}

function x509_digits_only(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code >= 48 and code <= 57 then { out.append_char(text[i]) }
        i += 1
    }
    return out.to_string()
}

function x509_time_encode(text: string) -> Result<Bytes, Error> {
    let digits = x509_digits_only(text)
    if digits.length() < 14 then {
        return Result.error(problem: x509_error("x509: invalid time value"))
    }
    let year = x509_decimal(digits[from 0 until 4])
    let body = digits[from 0 until 14] + "Z"
    if year >= 1950 and year <= 2049 then {
        return Result.ok(value: x509_der_encode(23, bytes.from_string(digits[from 2 until 14] + "Z")))
    }
    return Result.ok(value: x509_der_encode(24, bytes.from_string(body)))
}

function x509_name_is_empty(name: PkixName) -> boolean {
    let rdns = pkix.name_to_rdn_sequence(name)
    return rdns.items.length() == 0
}

function x509_name_encode(name: PkixName) -> Bytes {
    let rdns = pkix.name_to_rdn_sequence(name)
    let body = bytes.new()
    let mutable i = 0
    while i < rdns.items.length() {
        let rdn = rdns.items[i]
        let set_body = bytes.new()
        let mutable j = 0
        while j < rdn.length() {
            let attr = rdn[j]
            let atv_body = bytes.new()
            bytes.append_bytes(atv_body, x509_der_oid_encode(attr.type))
            let mutable value_tag = 12
            if attr.type == pkix.OID_COUNTRY then { value_tag = 19 }
            bytes.append_bytes(atv_body, x509_der_encode(value_tag, bytes.from_string(attr.value)))
            bytes.append_bytes(set_body, x509_der_sequence(atv_body))
            j += 1
        }
        bytes.append_bytes(body, x509_der_encode(49, set_body))
        i += 1
    }
    return x509_der_sequence(body)
}

function x509_sig_algorithm_oid(name: string) -> string {
    if name == "Ed25519" then { return "1.3.101.112" }
    if name == "ECDSA-SHA256" then { return "1.2.840.10045.4.3.2" }
    if name == "ECDSA-SHA384" then { return "1.2.840.10045.4.3.3" }
    if name == "ECDSA-SHA512" then { return "1.2.840.10045.4.3.4" }
    if name == "ECDSA-SHA1" then { return "1.2.840.10045.4.1" }
    if name == "SHA1-RSA" then { return "1.2.840.113549.1.1.5" }
    if name == "SHA256-RSA" then { return "1.2.840.113549.1.1.11" }
    if name == "SHA384-RSA" then { return "1.2.840.113549.1.1.12" }
    if name == "SHA512-RSA" then { return "1.2.840.113549.1.1.13" }
    if name == "SHA256-RSAPSS" then { return "1.2.840.113549.1.1.10" }
    if name == "SHA384-RSAPSS" then { return "1.2.840.113549.1.1.10" }
    if name == "SHA512-RSAPSS" then { return "1.2.840.113549.1.1.10" }
    if name == "RSASSA-PSS" then { return "1.2.840.113549.1.1.10" }
    if name == "RSAPSS" then { return "1.2.840.113549.1.1.10" }
    if strings.starts_with(name, "PSS-") then { return "1.2.840.113549.1.1.10" }
    return ""
}

function x509_pss_parameters_der(hash_name: string, salt_len: integer) -> Bytes {
    let mutable camel = "SHA256"
    if hash_name == "SHA-384" then { camel = "SHA384" }
    if hash_name == "SHA-512" then { camel = "SHA512" }
    if hash_name == "SHA-1" then { camel = "SHA1" }
    let hash_alg = bytes.new()
    bytes.append_bytes(hash_alg, x509_der_oid_encode(x509_sha_name_oid(camel)))
    bytes.append_bytes(hash_alg, x509_der_null())
    let hash_alg_seq = x509_der_sequence(hash_alg)
    let mgf_alg = bytes.new()
    bytes.append_bytes(mgf_alg, x509_der_oid_encode("1.2.840.113549.1.1.8"))
    bytes.append_bytes(mgf_alg, x509_der_sequence(hash_alg_seq))
    let mgf_alg_seq = x509_der_sequence(mgf_alg)
    let params = bytes.new()
    bytes.append_bytes(params, x509_der_encode(0xA0, hash_alg_seq))
    bytes.append_bytes(params, x509_der_encode(0xA1, mgf_alg_seq))
    bytes.append_bytes(params, x509_der_encode(0xA2, x509_der_integer_encode(bigint_from_integer(salt_len))))
    return x509_der_sequence(params)
}

function x509_sig_algorithm_der(name: string) -> Result<Bytes, Error> {
    if name == "SHA256-RSAPSS" or name == "SHA384-RSAPSS" or name == "SHA512-RSAPSS" or name == "RSASSA-PSS" or name == "RSAPSS" or strings.starts_with(name, "PSS-") then {
        let mutable hash_kind = "SHA-256"
        let mutable salt_len = 32
        if name == "SHA384-RSAPSS" or strings.starts_with(name, "PSS-SHA384") then {
            hash_kind = "SHA-384"
            salt_len = 48
        }
        if name == "SHA512-RSAPSS" or strings.starts_with(name, "PSS-SHA512") then {
            hash_kind = "SHA-512"
            salt_len = 64
        }
        let params = x509_pss_parameters_der(hash_kind, salt_len)
        let body = bytes.new()
        bytes.append_bytes(body, x509_der_oid_encode("1.2.840.113549.1.1.10"))
        bytes.append_bytes(body, params)
        return Result.ok(value: x509_der_sequence(body))
    }
    let oid = x509_sig_algorithm_oid(name)
    if oid.length() == 0 then {
        return Result.error(problem: x509_error("x509: unknown signature algorithm " + name))
    }
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_oid_encode(oid))
    if name == "SHA1-RSA" or name == "SHA256-RSA" or name == "SHA384-RSA" or name == "SHA512-RSA" then {
        bytes.append_bytes(body, x509_der_null())
    }
    return Result.ok(value: x509_der_sequence(body))
}

function x509_default_signature_algorithm(priv: X509PrivateKey) -> string {
    if priv.kind == "Ed25519" then { return "Ed25519" }
    if priv.kind == "ECDSA" then {
        let curve_name = priv.ec_key.public_key.curve.name
        if curve_name == "P-384" then { return "ECDSA-SHA384" }
        if curve_name == "P-521" then { return "ECDSA-SHA512" }
        return "ECDSA-SHA256"
    }
    if priv.kind == "RSA" then { return "SHA256-RSA" }
    return ""
}

function x509_sign_bytes(algorithm: string, priv: X509PrivateKey, data: Bytes) -> Result<Bytes, Error> {
    if algorithm == "Ed25519" then {
        if priv.kind != "Ed25519" then {
            return Result.error(problem: x509_error("x509: Ed25519 signature requested with non-Ed25519 key"))
        }
        return ed25519.sign(priv.ed25519_seed, data)
    }
    if algorithm == "ECDSA-SHA256" or algorithm == "ECDSA-SHA384" or algorithm == "ECDSA-SHA512" or algorithm == "ECDSA-SHA1" then {
        if priv.kind != "ECDSA" then {
            return Result.error(problem: x509_error("x509: ECDSA signature requested with non-ECDSA key"))
        }
        let mutable hash_kind = "SHA-256"
        if algorithm == "ECDSA-SHA384" then { hash_kind = "SHA-384" }
        if algorithm == "ECDSA-SHA512" then { hash_kind = "SHA-512" }
        if algorithm == "ECDSA-SHA1" then { hash_kind = "SHA-1" }
        return ecdsa.sign_asn1(priv.ec_key, data, hash_kind)
    }
    if algorithm == "SHA1-RSA" or algorithm == "SHA256-RSA" or algorithm == "SHA384-RSA" or algorithm == "SHA512-RSA" then {
        if priv.kind != "RSA" then {
            return Result.error(problem: x509_error("x509: RSA signature requested with non-RSA key"))
        }
        let mutable hash_kind = "SHA-256"
        if algorithm == "SHA1-RSA" then { hash_kind = "SHA-1" }
        if algorithm == "SHA384-RSA" then { hash_kind = "SHA-384" }
        if algorithm == "SHA512-RSA" then { hash_kind = "SHA-512" }
        return rsa.sign_hash(priv.rsa_key, hash_kind, data)
    }
    if algorithm == "SHA256-RSAPSS" or algorithm == "SHA384-RSAPSS" or algorithm == "SHA512-RSAPSS" or algorithm == "RSASSA-PSS" or algorithm == "RSAPSS" or strings.starts_with(algorithm, "PSS-") then {
        if priv.kind != "RSA" then {
            return Result.error(problem: x509_error("x509: RSA-PSS signature requested with non-RSA key"))
        }
        let mutable hash_kind = "SHA-256"
        if algorithm == "SHA384-RSAPSS" or strings.starts_with(algorithm, "PSS-SHA384") then { hash_kind = "SHA-384" }
        if algorithm == "SHA512-RSAPSS" or strings.starts_with(algorithm, "PSS-SHA512") then { hash_kind = "SHA-512" }
        let digest = x509_hash_data(hash_kind, data)
        return rsa.sign_pss(priv.rsa_key, hash_kind, digest, RSA_PSS_SALT_LENGTH_EQUALS_HASH)
    }
    return Result.error(problem: x509_error("x509: unsupported signature algorithm " + algorithm))
}

function x509_public_key_from_private(priv: X509PrivateKey) -> Result<X509PublicKey, Error> {
    if priv.kind == "RSA" then {
        return Result.ok(value: x509_public_key_from_rsa(rsa.private_key_public(priv.rsa_key)))
    }
    if priv.kind == "ECDSA" then {
        return Result.ok(value: x509_public_key_from_ecdsa(ecdsa.private_key_public(priv.ec_key)))
    }
    if priv.kind == "Ed25519" then {
        when ed25519.public_key(priv.ed25519_seed) is {
            Result.ok(value: pub_raw) => { return Result.ok(value: x509_public_key_from_ed25519(pub_raw)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: x509_error("x509: unknown private key type"))
}

function x509_extension_der(ext: PkixExtension) -> Bytes {
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_oid_encode(ext.id))
    if ext.critical then {
        bytes.append_bytes(body, x509_der_encode(1, x509_one_byte(255)))
    }
    bytes.append_bytes(body, x509_der_encode(4, ext.value))
    return x509_der_sequence(body)
}

function x509_extensions_der(exts: [PkixExtension]) -> Bytes {
    let body = bytes.new()
    let mutable i = 0
    while i < exts.length() {
        bytes.append_bytes(body, x509_extension_der(exts[i]))
        i += 1
    }
    return x509_der_sequence(body)
}

function x509_ip_string_bytes(text: string) -> Result<Bytes, Error> {
    when netip.parse_addr(text) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: address) => {
            if netip.addr_is4(address) then { return Result.ok(value: netip.addr_as4(address)) }
            return Result.ok(value: netip.addr_as16(address))
        }
    }
    return Result.error(problem: x509_error("x509: invalid IP address"))
}

function x509_build_san_extension(dns_names: [string], emails: [string], ips: [string], uris: [string]) -> Result<PkixExtension, Error> {
    let body = bytes.new()
    let mutable i = 0
    while i < dns_names.length() {
        bytes.append_bytes(body, x509_der_encode(0x82, bytes.from_string(dns_names[i])))
        i += 1
    }
    i = 0
    while i < emails.length() {
        bytes.append_bytes(body, x509_der_encode(0x81, bytes.from_string(emails[i])))
        i += 1
    }
    i = 0
    while i < uris.length() {
        bytes.append_bytes(body, x509_der_encode(0x86, bytes.from_string(uris[i])))
        i += 1
    }
    i = 0
    while i < ips.length() {
        when x509_ip_string_bytes(ips[i]) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: raw) => {
                bytes.append_bytes(body, x509_der_encode(0x87, raw))
            }
        }
        i += 1
    }
    return Result.ok(value: PkixExtension(id: "2.5.29.17", critical: false, value: x509_der_sequence(body)))
}

function x509_build_basic_constraints(template: X509Certificate) -> PkixExtension {
    let body = bytes.new()
    if template.is_ca then {
        bytes.append_bytes(body, x509_der_encode(1, x509_one_byte(255)))
    }
    if template.max_path_len > 0 or template.max_path_len_zero then {
        bytes.append_bytes(body, x509_der_integer_encode(bigint_from_integer(template.max_path_len)))
    }
    return PkixExtension(id: "2.5.29.19", critical: template.is_ca or template.basic_constraints_valid, value: x509_der_sequence(body))
}

function x509_build_key_usage(usage: integer) -> PkixExtension {
    let mutable b0 = 0
    if (usage & 1) != 0 then { b0 = b0 | 128 }
    if (usage & 2) != 0 then { b0 = b0 | 64 }
    if (usage & 4) != 0 then { b0 = b0 | 32 }
    if (usage & 8) != 0 then { b0 = b0 | 16 }
    if (usage & 16) != 0 then { b0 = b0 | 8 }
    if (usage & 32) != 0 then { b0 = b0 | 4 }
    if (usage & 64) != 0 then { b0 = b0 | 2 }
    if (usage & 128) != 0 then { b0 = b0 | 1 }
    let mutable b1 = 0
    if (usage & 256) != 0 then { b1 = 128 }
    let data = bytes.new()
    bytes.append(data, b0)
    let mutable last = b0
    if b1 != 0 then {
        bytes.append(data, b1)
        last = b1
    }
    let mutable unused = 0
    if b1 != 0 then {
        unused = 7
    } else {
        if b0 == 0 then { unused = 0 }
        else if (b0 & 1) != 0 then { unused = 0 }
        else if (b0 & 2) != 0 then { unused = 1 }
        else if (b0 & 4) != 0 then { unused = 2 }
        else if (b0 & 8) != 0 then { unused = 3 }
        else if (b0 & 16) != 0 then { unused = 4 }
        else if (b0 & 32) != 0 then { unused = 5 }
        else if (b0 & 64) != 0 then { unused = 6 }
        else { unused = 7 }
    }
    let content = bytes.new()
    bytes.append(content, unused)
    bytes.append_bytes(content, data)
    return PkixExtension(id: "2.5.29.15", critical: true, value: x509_der_encode(3, content))
}

function x509_build_eku_extension(usages: [integer], unknown: [string]) -> PkixExtension {
    let body = bytes.new()
    let mutable i = 0
    while i < usages.length() {
        let oid = x509_ext_key_usage_oid(usages[i])
        bytes.append_bytes(body, x509_der_oid_encode(oid.dotted))
        i += 1
    }
    i = 0
    while i < unknown.length() {
        bytes.append_bytes(body, x509_der_oid_encode(unknown[i]))
        i += 1
    }
    return PkixExtension(id: "2.5.29.37", critical: false, value: x509_der_sequence(body))
}


function x509_dummy_revocation_list() -> X509RevocationList {
    let mutable empty_exts: [PkixExtension] = []
    let mutable empty_entries: [X509RevocationListEntry] = []
    return X509RevocationList(
        raw: bytes.new(),
        raw_tbs: bytes.new(),
        issuer: pkix.name_new(),
        raw_issuer: bytes.new(),
        signature_algorithm: "",
        raw_signature_algorithm: bytes.new(),
        signature: bytes.new(),
        this_update: "",
        next_update: "",
        revoked: empty_entries,
        extensions: empty_exts,
        extra_extensions: empty_exts,
        authority_key_id: bytes.new(),
        number: bigint_from_integer(0))
}

function x509_create_certificate(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey) -> Result<Bytes, Error> {
    let mutable algorithm = template.signature_algorithm
    if algorithm.length() == 0 or algorithm == X509_UNKNOWN_SIGNATURE_ALGORITHM then {
        algorithm = x509_default_signature_algorithm(priv)
    }
    let sig_alg_result = x509_sig_algorithm_der(algorithm)
    let mutable sig_alg_der = bytes.new()
    when sig_alg_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: der_value) => { sig_alg_der = der_value }
    }
    let mutable subject_raw = template.subject_raw
    if subject_raw.length() == 0 then { subject_raw = x509_name_encode(template.subject) }
    let mutable issuer_raw = parent.subject_raw
    if issuer_raw.length() == 0 then {
        if not x509_name_is_empty(parent.subject) then {
            issuer_raw = x509_name_encode(parent.subject)
        } else if template.issuer_raw.length() > 0 then {
            issuer_raw = template.issuer_raw
        } else if not x509_name_is_empty(template.issuer) then {
            issuer_raw = x509_name_encode(template.issuer)
        } else {
            issuer_raw = subject_raw
        }
    }
    let not_before_result = x509_time_encode(template.not_before)
    let not_after_result = x509_time_encode(template.not_after)
    let mutable not_before_der = bytes.new()
    let mutable not_after_der = bytes.new()
    when not_before_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { not_before_der = value }
    }
    when not_after_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { not_after_der = value }
    }
    let validity_body = bytes.new()
    bytes.append_bytes(validity_body, not_before_der)
    bytes.append_bytes(validity_body, not_after_der)
    let validity = x509_der_sequence(validity_body)
    let mutable extensions: [PkixExtension] = []
    if template.basic_constraints_valid or template.is_ca or template.max_path_len > 0 or template.max_path_len_zero then {
        extensions.push(x509_build_basic_constraints(template))
    }
    if template.key_usage != 0 then {
        extensions.push(x509_build_key_usage(template.key_usage))
    }
    if template.ext_key_usage.length() > 0 or template.unknown_ext_key_usage.length() > 0 then {
        extensions.push(x509_build_eku_extension(template.ext_key_usage, template.unknown_ext_key_usage))
    }
    if template.dns_names.length() > 0 or template.email_addresses.length() > 0 or template.ip_addresses.length() > 0 or template.uris.length() > 0 then {
        let san_result = x509_build_san_extension(template.dns_names, template.email_addresses, template.ip_addresses, template.uris)
        when san_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: san_ext) => { extensions.push(san_ext) }
        }
    }
    let mutable subject_key_id = template.subject_key_id
    if subject_key_id.length() == 0 and priv.kind == "Ed25519" then {
        when ed25519.public_key(priv.ed25519_seed) is {
            Result.ok(value: pub_raw) => { subject_key_id = pub_raw }
            Result.error(problem: e) => { }
        }
    }
    if subject_key_id.length() > 0 then {
        let ext_value = x509_der_encode(4, subject_key_id)
        extensions.push(PkixExtension(id: "2.5.29.14", critical: false, value: ext_value))
    }
    let mutable authority_key_id = parent.subject_key_id
    if authority_key_id.length() == 0 and template.authority_key_id.length() > 0 then {
        authority_key_id = template.authority_key_id
    }
    if authority_key_id.length() > 0 then {
        let aki_body = bytes.new()
        bytes.append_bytes(aki_body, x509_der_encode(0x80, authority_key_id))
        extensions.push(PkixExtension(id: "2.5.29.35", critical: false, value: x509_der_sequence(aki_body)))
    }
    let mutable ei = 0
    while ei < template.extra_extensions.length() {
        extensions.push(template.extra_extensions[ei])
        ei += 1
    }
    let tbs_body = bytes.new()
    bytes.append_bytes(tbs_body, x509_der_encode(0xA0, x509_der_integer_encode(bigint_from_integer(2))))
    bytes.append_bytes(tbs_body, x509_der_integer_encode(template.serial_number))
    bytes.append_bytes(tbs_body, sig_alg_der)
    bytes.append_bytes(tbs_body, issuer_raw)
    bytes.append_bytes(tbs_body, validity)
    bytes.append_bytes(tbs_body, subject_raw)
    bytes.append_bytes(tbs_body, x509_marshal_pkix_public_key(pub))
    if extensions.length() > 0 then {
        bytes.append_bytes(tbs_body, x509_der_encode(0xA3, x509_extensions_der(extensions)))
    }
    let tbs = x509_der_sequence(tbs_body)
    let sig_result = x509_sign_bytes(algorithm, priv, tbs)
    let mutable signature = bytes.new()
    when sig_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sig_value) => { signature = sig_value }
    }
    let bit_content = bytes.new()
    bytes.append(bit_content, 0)
    bytes.append_bytes(bit_content, signature)
    let cert_body = bytes.new()
    bytes.append_bytes(cert_body, tbs)
    bytes.append_bytes(cert_body, sig_alg_der)
    bytes.append_bytes(cert_body, x509_der_encode(3, bit_content))
    return Result.ok(value: x509_der_sequence(cert_body))
}

function x509_create_certificate_request(template: X509Certificate, priv: X509PrivateKey) -> Result<Bytes, Error> {
    let mutable algorithm = template.signature_algorithm
    if algorithm.length() == 0 or algorithm == X509_UNKNOWN_SIGNATURE_ALGORITHM then {
        algorithm = x509_default_signature_algorithm(priv)
    }
    let sig_alg_result = x509_sig_algorithm_der(algorithm)
    let mutable sig_alg_der = bytes.new()
    when sig_alg_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: der_value) => { sig_alg_der = der_value }
    }
    let pub_result = x509_public_key_from_private(priv)
    let mutable pub = x509_dummy_public_key()
    when pub_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pub_value) => { pub = pub_value }
    }
    let mutable subject_raw = template.subject_raw
    if subject_raw.length() == 0 then { subject_raw = x509_name_encode(template.subject) }
    let mutable attributes_der = x509_der_encode(0xA0, bytes.new())
    if template.dns_names.length() > 0 or template.email_addresses.length() > 0 or template.ip_addresses.length() > 0 or template.uris.length() > 0 then {
        let san_result = x509_build_san_extension(template.dns_names, template.email_addresses, template.ip_addresses, template.uris)
        let mutable san_ext = PkixExtension(id: "", critical: false, value: bytes.new())
        when san_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { san_ext = value }
        }
        let mutable exts: [PkixExtension] = []
        exts.push(san_ext)
        let mutable xi = 0
        while xi < template.extra_extensions.length() {
            exts.push(template.extra_extensions[xi])
            xi += 1
        }
        let exts_der = x509_extensions_der(exts)
        let attr_body = bytes.new()
        bytes.append_bytes(attr_body, x509_der_oid_encode("1.2.840.113549.1.9.14"))
        let set_body = bytes.new()
        bytes.append_bytes(set_body, exts_der)
        bytes.append_bytes(attr_body, x509_der_encode(49, set_body))
        attributes_der = x509_der_encode(0xA0, x509_der_sequence(attr_body))
    }
    let info_body = bytes.new()
    bytes.append_bytes(info_body, x509_der_integer_encode(bigint_from_integer(0)))
    bytes.append_bytes(info_body, subject_raw)
    bytes.append_bytes(info_body, x509_marshal_pkix_public_key(pub))
    bytes.append_bytes(info_body, attributes_der)
    let info = x509_der_sequence(info_body)
    let sig_result = x509_sign_bytes(algorithm, priv, info)
    let mutable signature = bytes.new()
    when sig_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sig_value) => { signature = sig_value }
    }
    let bit_content = bytes.new()
    bytes.append(bit_content, 0)
    bytes.append_bytes(bit_content, signature)
    let req_body = bytes.new()
    bytes.append_bytes(req_body, info)
    bytes.append_bytes(req_body, sig_alg_der)
    bytes.append_bytes(req_body, x509_der_encode(3, bit_content))
    return Result.ok(value: x509_der_sequence(req_body))
}

function x509_revoked_entry_der(entry: X509RevocationListEntry) -> Result<Bytes, Error> {
    let time_result = x509_time_encode(entry.revocation_time)
    let mutable time_der = bytes.new()
    when time_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { time_der = value }
    }
    let mutable exts: [PkixExtension] = []
    let mutable ei = 0
    while ei < entry.extensions.length() {
        exts.push(entry.extensions[ei])
        ei += 1
    }
    if entry.reason_code > 0 then {
        let mutable has_reason = false
        let mutable rj = 0
        while rj < exts.length() {
            if exts[rj].id == "2.5.29.21" then { has_reason = true }
            rj += 1
        }
        if not has_reason then {
            exts.push(PkixExtension(id: "2.5.29.21", critical: false, value: x509_der_encode(10, x509_one_byte(entry.reason_code))))
        }
    }
    let mutable ex = 0
    while ex < entry.extra_extensions.length() {
        exts.push(entry.extra_extensions[ex])
        ex += 1
    }
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(entry.serial_number))
    bytes.append_bytes(body, time_der)
    if exts.length() > 0 then {
        bytes.append_bytes(body, x509_extensions_der(exts))
    }
    return Result.ok(value: x509_der_sequence(body))
}

function x509_create_revocation_list(template: X509RevocationList, priv: X509PrivateKey) -> Result<Bytes, Error> {
    let mutable algorithm = template.signature_algorithm
    if algorithm.length() == 0 or algorithm == X509_UNKNOWN_SIGNATURE_ALGORITHM then {
        algorithm = x509_default_signature_algorithm(priv)
    }
    let sig_alg_result = x509_sig_algorithm_der(algorithm)
    let mutable sig_alg_der = bytes.new()
    when sig_alg_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: der_value) => { sig_alg_der = der_value }
    }
    let mutable issuer_raw = template.raw_issuer
    if issuer_raw.length() == 0 then {
        if template.issuer.raw.length() > 0 then {
            issuer_raw = template.issuer.raw
        } else {
            issuer_raw = x509_name_encode(template.issuer)
        }
    }
    let this_result = x509_time_encode(template.this_update)
    let mutable this_der = bytes.new()
    when this_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { this_der = value }
    }
    let body = bytes.new()
    bytes.append_bytes(body, x509_der_integer_encode(bigint_from_integer(1)))
    bytes.append_bytes(body, sig_alg_der)
    bytes.append_bytes(body, issuer_raw)
    bytes.append_bytes(body, this_der)
    if template.next_update.length() > 0 then {
        let next_result = x509_time_encode(template.next_update)
        let mutable next_der = bytes.new()
        when next_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { next_der = value }
        }
        bytes.append_bytes(body, next_der)
    }
    if template.revoked.length() > 0 then {
        let entries_body = bytes.new()
        let mutable ri = 0
        while ri < template.revoked.length() {
            let entry_result = x509_revoked_entry_der(template.revoked[ri])
            when entry_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: entry_der) => { bytes.append_bytes(entries_body, entry_der) }
            }
            ri += 1
        }
        bytes.append_bytes(body, x509_der_sequence(entries_body))
    }
    let mutable crl_exts: [PkixExtension] = []
    if not bigint_is_zero(template.number) then {
        crl_exts.push(PkixExtension(id: "2.5.29.20", critical: false, value: x509_der_integer_encode(template.number)))
    }
    if template.authority_key_id.length() > 0 then {
        let aki_body = bytes.new()
        bytes.append_bytes(aki_body, x509_der_encode(0x80, template.authority_key_id))
        crl_exts.push(PkixExtension(id: "2.5.29.35", critical: false, value: x509_der_sequence(aki_body)))
    }
    let mutable cei = 0
    while cei < template.extensions.length() {
        crl_exts.push(template.extensions[cei])
        cei += 1
    }
    cei = 0
    while cei < template.extra_extensions.length() {
        crl_exts.push(template.extra_extensions[cei])
        cei += 1
    }
    if crl_exts.length() > 0 then {
        bytes.append_bytes(body, x509_der_encode(0xA0, x509_extensions_der(crl_exts)))
    }
    let tbs = x509_der_sequence(body)
    let sig_result = x509_sign_bytes(algorithm, priv, tbs)
    let mutable signature = bytes.new()
    when sig_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sig_value) => { signature = sig_value }
    }
    let bit_content = bytes.new()
    bytes.append(bit_content, 0)
    bytes.append_bytes(bit_content, signature)
    let crl_body = bytes.new()
    bytes.append_bytes(crl_body, tbs)
    bytes.append_bytes(crl_body, sig_alg_der)
    bytes.append_bytes(crl_body, x509_der_encode(3, bit_content))
    return Result.ok(value: x509_der_sequence(crl_body))
}

function x509_create_crl(issuer_cert: X509Certificate, priv: X509PrivateKey, revoked: [X509RevocationListEntry], this_update: string, next_update: string) -> Result<Bytes, Error> {
    let mutable copied: [X509RevocationListEntry] = []
    let mutable i = 0
    while i < revoked.length() {
        copied.push(revoked[i])
        i += 1
    }
    let mutable empty_exts: [PkixExtension] = []
    let template = X509RevocationList(
        raw: bytes.new(),
        raw_tbs: bytes.new(),
        issuer: issuer_cert.subject,
        raw_issuer: issuer_cert.subject_raw,
        signature_algorithm: "",
        raw_signature_algorithm: bytes.new(),
        signature: bytes.new(),
        this_update: this_update,
        next_update: next_update,
        revoked: copied,
        extensions: empty_exts,
        extra_extensions: empty_exts,
        authority_key_id: issuer_cert.subject_key_id,
        number: bigint_from_integer(0))
    return x509_create_revocation_list(template, priv)
}

function x509_certificate_create_crl(cert: X509Certificate, priv: X509PrivateKey, revoked: [X509RevocationListEntry], this_update: string, next_update: string) -> Result<Bytes, Error> {
    return x509_create_crl(cert, priv, revoked, this_update, next_update)
}

// --------------------------------------------- fallback roots and constraints

record X509FallbackRootState {
    certs: [X509Certificate],
}

constant X509_FALLBACK_ROOTS_STATE = X509FallbackRootState(certs: [])

function x509_store_fallback_roots(mutable state: X509FallbackRootState, certs: [X509Certificate]) {
    state.certs = certs
}

function x509_set_fallback_roots(pool: X509CertPool) {
    let mutable copied: [X509Certificate] = []
    let mutable i = 0
    while i < pool.certs.length() {
        copied.push(pool.certs[i])
        i += 1
    }
    x509_store_fallback_roots(X509_FALLBACK_ROOTS_STATE, copied)
}

function x509_fallback_roots() -> X509CertPool {
    let mutable certs: [X509Certificate] = []
    let mutable i = 0
    while i < X509_FALLBACK_ROOTS_STATE.certs.length() {
        certs.push(X509_FALLBACK_ROOTS_STATE.certs[i])
        i += 1
    }
    return X509CertPool(certs: certs)
}

record X509CertConstraintEntry {
    cert_raw: Bytes,
    constraint: function([X509Certificate]) -> Result<unit, Error>,
}

record X509CertConstraintList {
    entries: [X509CertConstraintEntry],
}

constant X509_CERT_CONSTRAINTS = X509CertConstraintList(entries: [])

function x509_constraint_add(mutable list: X509CertConstraintList, entry: X509CertConstraintEntry) {
    list.entries.push(entry)
}

function x509_cert_pool_add_cert_with_constraint(mutable pool: X509CertPool, cert: X509Certificate, constraint: function([X509Certificate]) -> Result<unit, Error>) {
    x509_cert_pool_add_cert(pool, cert)
    x509_constraint_add(X509_CERT_CONSTRAINTS, X509CertConstraintEntry(cert_raw: cert.raw, constraint: constraint))
}

function x509_check_constraints_for(cert: X509Certificate, chain: [X509Certificate]) -> Result<unit, Error> {
    let mutable i = 0
    while i < X509_CERT_CONSTRAINTS.entries.length() {
        let entry = X509_CERT_CONSTRAINTS.entries[i]
        if bytes.equal(entry.cert_raw, cert.raw) then {
            let active_constraint = entry.constraint
            let outcome = active_constraint(chain)
            when outcome is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

function x509_try_load_bundle(path: string) -> Result<X509CertPool, Error> {
    let (status, payload) = _runtime_fs_read_all(path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let text_result = bytes.to_string(payload)
    let mutable text = ""
    when text_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { text = value }
    }
    let mutable pool = x509_new_cert_pool()
    let added = x509_cert_pool_append_certs_from_pem(pool, text)
    if added <= 0 then {
        return Result.error(problem: x509_error("x509: no certificates found in " + path))
    }
    return Result.ok(value: pool)
}

// Enumerates DER certificates from the Windows CurrentUser and LocalMachine
// "Root" stores through pure X calls to Crypt32 (CertOpenStore /
// CertEnumCertificatesInStore / CertCloseStore) via the portable winffi
// module.  On Unix the list is empty because trust bundles are read directly
// from well-known file paths by x509_system_cert_pool below.
function x509_runtime_system_root_ders() -> [Bytes] {
    let mutable ders: [Bytes] = []
    if not os.is_windows() then { return ders }
    let mutable lib = 0
    when winffi.load("crypt32.dll") is {
        Result.ok(value: handle) => { lib = handle }
        Result.error(problem: _) => { return ders }
    }
    let mutable open_store = 0
    when winffi.lookup(lib, "CertOpenStore") is {
        Result.ok(value: address) => { open_store = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return ders
        }
    }
    let mutable enum_store = 0
    when winffi.lookup(lib, "CertEnumCertificatesInStore") is {
        Result.ok(value: address) => { enum_store = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return ders
        }
    }
    let mutable close_store = 0
    when winffi.lookup(lib, "CertCloseStore") is {
        Result.ok(value: address) => { close_store = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return ders
        }
    }
    let root = winffi.mem_alloc_wstr("ROOT")
    let locations = [65536, 131072]
    let mutable location_index = 0
    while location_index < 2 {
        let flags = 32768 | 16384 | locations[location_index]
        // CERT_STORE_PROV_SYSTEM_W = 10, X509_ASN_ENCODING | PKCS_7_ASN_ENCODING = 65537.
        let store = winffi.call5(open_store, 10, 65537, 0, flags, root)
        if store != 0 then {
            let mutable done = false
            let mutable context = 0
            while not done {
                let next_context = winffi.call2(enum_store, store, context)
                if next_context == 0 then {
                    done = true
                } else {
                    context = next_context
                    let encoded_pointer = winffi.mem_read_u64(context, 8)
                    let encoded_length = winffi.mem_read_u32(context, 16)
                    if encoded_pointer != 0 and encoded_length > 0 then {
                        ders.push(winffi.mem_read(encoded_pointer, encoded_length))
                    }
                }
            }
            let _ = winffi.call2(close_store, store, 0)
        }
        location_index += 1
    }
    winffi.mem_free(root)
    let _ = winffi.close(lib)
    return ders
}

// Loads system trust roots from the operating system certificate store.
function x509_runtime_system_roots() -> Result<X509CertPool, Error> {
    let payload = x509_runtime_system_root_ders()
    let mutable pool = x509_new_cert_pool()
    let mutable loaded = 0
    let mutable i = 0
    while i < payload.length() {
        let der = payload[i]
        when x509_parse_certificate(der) is {
            Result.ok(value: cert) => {
                x509_cert_pool_add_cert(pool, cert)
                loaded += 1
            }
            Result.error(problem: e) => { }
        }
        i += 1
    }
    if loaded == 0 then {
        return Result.error(problem: x509_error("x509: system certificate store contains no usable roots"))
    }
    return Result.ok(value: pool)
}

function x509_system_cert_pool() -> Result<X509CertPool, Error> {
    // 1. Explicit override via SSL_CERT_FILE.
    let env_file = cstdlib.environment_lookup("SSL_CERT_FILE")
    when env_file is {
        Option.some(value: path) => {
            let loaded = x509_try_load_bundle(path)
            when loaded is {
                Result.ok(value: pool) => { return Result.ok(value: pool) }
                Result.error(problem: _) => { }
            }
        }
        Option.none => { }
    }
    // 2. Common Unix trust bundle locations.
    let mutable paths: [string] = []
    paths.push("/etc/ssl/certs/ca-certificates.crt")
    paths.push("/etc/pki/tls/certs/ca-bundle.crt")
    paths.push("/etc/ssl/cert.pem")
    paths.push("/etc/ssl/certs/ca-bundle.crt")
    paths.push("/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem")
    let mutable i = 0
    while i < paths.length() {
        let loaded = x509_try_load_bundle(paths[i])
        when loaded is {
            Result.ok(value: pool) => { return Result.ok(value: pool) }
            Result.error(problem: _) => { }
        }
        i += 1
    }
    // 3. Operating system certificate store (Windows Crypt32 Root stores).
    if os.is_windows() then {
        let runtime_roots = x509_runtime_system_roots()
        when runtime_roots is {
            Result.ok(value: pool) => { return Result.ok(value: pool) }
            Result.error(problem: _) => { }
        }
    }
    // 4. Fallback roots installed with SetFallbackRoots.
    if X509_FALLBACK_ROOTS_STATE.certs.length() > 0 then {
        return Result.ok(value: x509_fallback_roots())
    }
    return Result.error(problem: x509_error("x509: failed to load system roots and no roots provided"))
}
