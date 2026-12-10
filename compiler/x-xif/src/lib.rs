//! X interface files (`.xif`) — minimal M2 skeleton.
//!
//! An interface file carries the public shape of a crate (function signatures,
//! generic parameters, effects, visibility) so dependents can type check
//! without recompiling the crate body. This crate implements the versioned,
//! deterministic binary header and signature table described by XCA2
//! ADR-010; bodies, layouts, instances, and cross-crate invalidation are
//! later milestones.
//!
//! Format (all integers little-endian):
//!
//! ```text
//! magic        4 bytes   "XIF\x1a"
//! version      u16       FORMAT_VERSION
//! payload_len  u64       byte length of the payload
//! hash         32 bytes  SHA-256 of the payload
//! payload:
//!   crate_name    string
//!   function_count u32
//!   functions:
//!     name          string
//!     visibility    u8 (0 private, 1 public, 2 protected, 3 internal)
//!     type_param_count u32, each: name string
//!     param_count   u32, each: name string, mode u8, optional type tree
//!     return type   optional type tree
//!     effect_count  u32, each: rendered effect string
//! ```
//!
//! Strings are UTF-8 with a `u64` byte-length prefix. Optional values use a
//! one-byte presence tag. Types are encoded structurally (not as display
//! strings), so decoding reconstructs the exact AST type, including record
//! fields, union variants, wrappers, and C FFI types. Decoding rejects
//! unknown versions, truncation, trailing bytes, hash mismatches, and
//! excessive type nesting, so a corrupted file fails loudly.

mod sha256;

use std::fmt;

/// File magic; the trailing byte catches text-mode/encoding corruption.
pub const MAGIC: [u8; 4] = *b"XIF\x1a";

/// Current interface format version.
///
/// Version 2 replaced rendered type strings with structural [`TypeRepr`]
/// trees so an interface round-trips every AST type exactly.
pub const FORMAT_VERSION: u16 = 2;

/// Maximum nesting depth accepted when decoding a type tree.
///
/// Encoded types are attacker-controlled input; the cap keeps decoding
/// allocation-bounded and prevents stack exhaustion from pathological trees.
pub const MAX_TYPE_DEPTH: u16 = 128;

/// How a parameter is passed across the interface boundary.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub enum ParamMode {
    /// Caller transfers ownership.
    #[default]
    Owned,
    /// Caller lends an immutable reference.
    Borrow,
    /// Caller lends a mutable reference.
    BorrowMut,
}

impl ParamMode {
    const fn code(self) -> u8 {
        match self {
            Self::Owned => 0,
            Self::Borrow => 1,
            Self::BorrowMut => 2,
        }
    }

    fn from_code(code: u8) -> Result<Self, XifError> {
        match code {
            0 => Ok(Self::Owned),
            1 => Ok(Self::Borrow),
            2 => Ok(Self::BorrowMut),
            other => Err(XifError::InvalidParamMode(other)),
        }
    }
}

impl fmt::Display for ParamMode {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Self::Owned => "owned",
            Self::Borrow => "borrow",
            Self::BorrowMut => "borrow-mut",
        })
    }
}

/// Visibility of an interface item.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub enum Visibility {
    /// Module-private.
    #[default]
    Private,
    /// Exported to other crates.
    Public,
    /// Visible to subclasses.
    Protected,
    /// Visible inside the package.
    Internal,
}

impl Visibility {
    const fn code(self) -> u8 {
        match self {
            Self::Private => 0,
            Self::Public => 1,
            Self::Protected => 2,
            Self::Internal => 3,
        }
    }

    fn from_code(code: u8) -> Result<Self, XifError> {
        match code {
            0 => Ok(Self::Private),
            1 => Ok(Self::Public),
            2 => Ok(Self::Protected),
            3 => Ok(Self::Internal),
            other => Err(XifError::InvalidVisibility(other)),
        }
    }
}

impl fmt::Display for Visibility {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Self::Private => "private",
            Self::Public => "public",
            Self::Protected => "protected",
            Self::Internal => "internal",
        })
    }
}

/// A C FFI type carried by a [`TypeRepr`].
///
/// C types keep their names rather than widths because the width is
/// target-dependent; the backend decides the layout.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum CTypeRepr {
    /// C `int`.
    Int,
    /// C `unsigned int`.
    UInt,
    /// C `long`.
    Long,
    /// C `unsigned long`.
    ULong,
    /// C `long long`.
    LongLong,
    /// C `unsigned long long`.
    ULongLong,
    /// C `float`.
    Float,
    /// C `double`.
    Double,
    /// C `char`.
    Char,
    /// C `size_t`.
    Size,
    /// C `char*`.
    String,
}

impl CTypeRepr {
    const fn code(self) -> u8 {
        match self {
            Self::Int => 0,
            Self::UInt => 1,
            Self::Long => 2,
            Self::ULong => 3,
            Self::LongLong => 4,
            Self::ULongLong => 5,
            Self::Float => 6,
            Self::Double => 7,
            Self::Char => 8,
            Self::Size => 9,
            Self::String => 10,
        }
    }

    fn from_code(code: u8) -> Result<Self, XifError> {
        match code {
            0 => Ok(Self::Int),
            1 => Ok(Self::UInt),
            2 => Ok(Self::Long),
            3 => Ok(Self::ULong),
            4 => Ok(Self::LongLong),
            5 => Ok(Self::ULongLong),
            6 => Ok(Self::Float),
            7 => Ok(Self::Double),
            8 => Ok(Self::Char),
            9 => Ok(Self::Size),
            10 => Ok(Self::String),
            other => Err(XifError::InvalidCType(other)),
        }
    }

    const fn name(self) -> &'static str {
        match self {
            Self::Int => "CInt",
            Self::UInt => "CUInt",
            Self::Long => "CLong",
            Self::ULong => "CULong",
            Self::LongLong => "CLongLong",
            Self::ULongLong => "CULongLong",
            Self::Float => "CFloat",
            Self::Double => "CDouble",
            Self::Char => "CChar",
            Self::Size => "CSize",
            Self::String => "CString",
        }
    }
}

impl fmt::Display for CTypeRepr {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.name())
    }
}

/// Structural, lossless encoding of an AST type.
///
/// `.xif` v1 stored `type.to_string()`, which flattened wrappers, dropped
/// record fields and union variants, and could not distinguish an unsized
/// `Int` from an unsized `IntSized`. [`TypeRepr`] keeps every distinction the
/// parser records, so an interface decoded from disk compares equal to one
/// computed from source.
///
/// Integer widths are encoded as bit counts (8, 16, 32, 64, 128); the
/// decoder rejects any other value.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TypeRepr {
    /// Unsized platform integer (`Int`).
    Int,
    /// Unsigned integer; `None` means platform-dependent.
    UnsignedInt(Option<u8>),
    /// Sized signed integer; `None` means platform-dependent.
    IntSized(Option<u8>),
    /// Floating point.
    Float,
    /// Boolean.
    Bool,
    /// Text string.
    String,
    /// Unicode character.
    Char,
    /// Unit / no value.
    Unit,
    /// Uninhabited result type.
    Never,
    /// Dynamically typed slot.
    Dynamic,
    /// C `void`, used at the FFI boundary.
    Void,
    /// Dynamic-length array `[T]`.
    Array(Box<TypeRepr>),
    /// Fixed-length array `[T; N]`; the length is part of the type.
    FixedArray(Box<TypeRepr>, u64),
    /// Key/value dictionary.
    Dictionary(Box<TypeRepr>, Box<TypeRepr>),
    /// Record with named fields.
    Record {
        /// Record type name.
        name: String,
        /// Fields in declaration order.
        fields: Vec<(String, TypeRepr)>,
    },
    /// Sum type with variant payloads.
    Union {
        /// Union type name.
        name: String,
        /// Variants in declaration order.
        variants: Vec<TypeRepr>,
    },
    /// Tuple of element types.
    Tuple(Vec<TypeRepr>),
    /// Function type.
    Function {
        /// Parameter types in declaration order.
        parameters: Vec<TypeRepr>,
        /// Result type.
        return_type: Box<TypeRepr>,
    },
    /// Asynchronous result of `T`.
    Async(Box<TypeRepr>),
    /// Immutable reference `&T`.
    Reference(Box<TypeRepr>),
    /// Mutable reference `&mut T`.
    MutableReference(Box<TypeRepr>),
    /// Raw pointer `*T`.
    Pointer(Box<TypeRepr>),
    /// Constant raw pointer `*const T`.
    ConstPointer(Box<TypeRepr>),
    /// Mutable raw pointer `*mut T`.
    MutPointer(Box<TypeRepr>),
    /// Boxed value wrapper (`Integer`, `Boolean`, ...).
    Wrapper(Box<TypeRepr>),
    /// Generic type name without arguments.
    Generic(String),
    /// Bound type parameter (`T`).
    TypeParam(String),
    /// Applied type constructor (`List<Int>`).
    TypeConstructor {
        /// Constructor name.
        name: String,
        /// Arguments in declaration order.
        arguments: Vec<TypeRepr>,
    },
    /// Inferred type variable.
    Var(String),
    /// C FFI type.
    C(CTypeRepr),
}

impl TypeRepr {
    /// Renders the type in the canonical human-readable form used by JSON.
    ///
    /// Rendering is export-only; the binary encoding is lossless whereas this
    /// string may not be re-parsed.
    #[must_use]
    pub fn render(&self) -> String {
        self.to_string()
    }
}

impl fmt::Display for TypeRepr {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Int => f.write_str("Int"),
            Self::UnsignedInt(None) => f.write_str("UnsignedInt"),
            Self::UnsignedInt(Some(bits)) => write!(f, "u{bits}"),
            Self::IntSized(None) => f.write_str("IntSized"),
            Self::IntSized(Some(bits)) => write!(f, "i{bits}"),
            Self::Float => f.write_str("Float"),
            Self::Bool => f.write_str("Bool"),
            Self::String => f.write_str("String"),
            Self::Char => f.write_str("Char"),
            Self::Unit => f.write_str("Unit"),
            Self::Never => f.write_str("Never"),
            Self::Dynamic => f.write_str("Dynamic"),
            Self::Void => f.write_str("Void"),
            Self::Array(element) => write!(f, "Array<{element}>"),
            Self::FixedArray(element, length) => write!(f, "FixedArray<{element}, {length}>"),
            Self::Dictionary(key, value) => write!(f, "Dictionary<{key}, {value}>"),
            Self::Record { name, fields } => {
                write!(f, "Record<{name}")?;
                for (field_name, field_type) in fields {
                    write!(f, ", {field_name}: {field_type}")?;
                }
                f.write_str(">")
            }
            Self::Union { name, variants } => {
                write!(f, "Union<{name}")?;
                for variant in variants {
                    write!(f, ", {variant}")?;
                }
                f.write_str(">")
            }
            Self::Tuple(elements) => {
                f.write_str("Tuple<")?;
                for (index, element) in elements.iter().enumerate() {
                    if index > 0 {
                        f.write_str(", ")?;
                    }
                    write!(f, "{element}")?;
                }
                f.write_str(">")
            }
            Self::Function {
                parameters,
                return_type,
            } => {
                f.write_str("Function(")?;
                for (index, parameter) in parameters.iter().enumerate() {
                    if index > 0 {
                        f.write_str(", ")?;
                    }
                    write!(f, "{parameter}")?;
                }
                write!(f, ") -> {return_type}")
            }
            Self::Async(value) => write!(f, "Async<{value}>"),
            Self::Reference(value) => write!(f, "&{value}"),
            Self::MutableReference(value) => write!(f, "&mut {value}"),
            Self::Pointer(value) => write!(f, "*{value}"),
            Self::ConstPointer(value) => write!(f, "*const {value}"),
            Self::MutPointer(value) => write!(f, "*mut {value}"),
            Self::Wrapper(value) => write!(f, "Wrapper<{value}>"),
            Self::Generic(name) | Self::TypeParam(name) | Self::Var(name) => f.write_str(name),
            Self::TypeConstructor { name, arguments } => {
                write!(f, "{name}<")?;
                for (index, argument) in arguments.iter().enumerate() {
                    if index > 0 {
                        f.write_str(", ")?;
                    }
                    write!(f, "{argument}")?;
                }
                f.write_str(">")
            }
            Self::C(ty) => write!(f, "{ty}"),
        }
    }
}

/// One parameter of an exported function.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Parameter {
    /// Source-level parameter name.
    pub name: String,
    /// Structured type, `None` when the source omitted the annotation.
    pub ty: Option<TypeRepr>,
    /// Ownership mode across the interface boundary.
    pub mode: ParamMode,
}

/// Signature of one exported function.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FunctionSig {
    /// Function name.
    pub name: String,
    /// Visibility as written in the source.
    pub visibility: Visibility,
    /// Generic parameter names, in declaration order.
    pub type_parameters: Vec<String>,
    /// Parameters, in declaration order.
    pub parameters: Vec<Parameter>,
    /// Structured return type; `None` means unit/inferred.
    pub return_type: Option<TypeRepr>,
    /// Rendered effect annotations (`IO`, `Throws<Error>`, ...).
    pub effects: Vec<String>,
}

/// Public shape of one crate.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Interface {
    /// Crate name written into the header.
    pub crate_name: String,
    /// Function signatures, in source order.
    pub functions: Vec<FunctionSig>,
}

impl Interface {
    /// Creates an empty interface for `crate_name`.
    #[must_use]
    pub fn new(crate_name: impl Into<String>) -> Self {
        Self {
            crate_name: crate_name.into(),
            functions: Vec::new(),
        }
    }

    /// Appends a function signature.
    pub fn push_function(&mut self, function: FunctionSig) {
        self.functions.push(function);
    }

    /// Returns the SHA-256 of the encoded payload.
    ///
    /// Later milestones use this for cross-crate freshness and link checks;
    /// it covers every semantic field and nothing else (no paths or time).
    pub fn content_hash(&self) -> Result<[u8; 32], XifError> {
        Ok(sha256::sha256(&self.encode_payload()?))
    }

    /// Serializes the interface into the canonical `.xif` byte format.
    pub fn encode(&self) -> Result<Vec<u8>, XifError> {
        let payload = self.encode_payload()?;
        let payload_len = u64::try_from(payload.len()).map_err(|_| XifError::TooLarge)?;
        let mut bytes = Vec::with_capacity(4 + 2 + 8 + 32 + payload.len());
        bytes.extend_from_slice(&MAGIC);
        bytes.extend_from_slice(&FORMAT_VERSION.to_le_bytes());
        bytes.extend_from_slice(&payload_len.to_le_bytes());
        bytes.extend_from_slice(&sha256::sha256(&payload));
        bytes.extend_from_slice(&payload);
        Ok(bytes)
    }

    /// Parses and validates a `.xif` byte buffer.
    pub fn decode(bytes: &[u8]) -> Result<Self, XifError> {
        const HEADER: usize = 4 + 2 + 8 + 32;
        if bytes.len() < HEADER {
            return Err(XifError::Truncated);
        }
        if bytes[..4] != MAGIC {
            return Err(XifError::BadMagic);
        }
        let version = u16::from_le_bytes([bytes[4], bytes[5]]);
        if version != FORMAT_VERSION {
            return Err(XifError::UnsupportedVersion(version));
        }
        let payload_len =
            u64::from_le_bytes(bytes[6..14].try_into().map_err(|_| XifError::Truncated)?);
        let payload_len = usize::try_from(payload_len).map_err(|_| XifError::TooLarge)?;
        let expected_hash = &bytes[14..HEADER];
        let payload = &bytes[HEADER..];
        if payload.len() < payload_len {
            return Err(XifError::Truncated);
        }
        if payload.len() > payload_len {
            return Err(XifError::TrailingBytes);
        }
        if sha256::sha256(payload) != expected_hash {
            return Err(XifError::HashMismatch);
        }

        let mut reader = Reader::new(payload);
        let interface = Self::decode_payload(&mut reader)?;
        if !reader.is_empty() {
            return Err(XifError::TrailingBytes);
        }
        Ok(interface)
    }

    fn encode_payload(&self) -> Result<Vec<u8>, XifError> {
        let mut out = Vec::new();
        push_string(&mut out, &self.crate_name)?;
        let count = u32::try_from(self.functions.len()).map_err(|_| XifError::TooLarge)?;
        out.extend_from_slice(&count.to_le_bytes());
        for function in &self.functions {
            push_string(&mut out, &function.name)?;
            out.push(function.visibility.code());
            let type_param_count =
                u32::try_from(function.type_parameters.len()).map_err(|_| XifError::TooLarge)?;
            out.extend_from_slice(&type_param_count.to_le_bytes());
            for type_parameter in &function.type_parameters {
                push_string(&mut out, type_parameter)?;
            }
            let param_count =
                u32::try_from(function.parameters.len()).map_err(|_| XifError::TooLarge)?;
            out.extend_from_slice(&param_count.to_le_bytes());
            for parameter in &function.parameters {
                push_string(&mut out, &parameter.name)?;
                out.push(parameter.mode.code());
                push_optional_type(&mut out, parameter.ty.as_ref())?;
            }
            push_optional_type(&mut out, function.return_type.as_ref())?;
            let effect_count =
                u32::try_from(function.effects.len()).map_err(|_| XifError::TooLarge)?;
            out.extend_from_slice(&effect_count.to_le_bytes());
            for effect in &function.effects {
                push_string(&mut out, effect)?;
            }
        }
        Ok(out)
    }

    fn decode_payload(reader: &mut Reader<'_>) -> Result<Self, XifError> {
        let crate_name = reader.string()?;
        let function_count = reader.u32()?;
        let mut functions = Vec::new();
        for _ in 0..function_count {
            let name = reader.string()?;
            let visibility = Visibility::from_code(reader.u8()?)?;
            let type_param_count = reader.u32()?;
            let mut type_parameters = Vec::new();
            for _ in 0..type_param_count {
                type_parameters.push(reader.string()?);
            }
            let param_count = reader.u32()?;
            let mut parameters = Vec::new();
            for _ in 0..param_count {
                let parameter_name = reader.string()?;
                let mode = ParamMode::from_code(reader.u8()?)?;
                let ty = read_optional_type(reader, 0)?;
                parameters.push(Parameter {
                    name: parameter_name,
                    ty,
                    mode,
                });
            }
            let return_type = read_optional_type(reader, 0)?;
            let effect_count = reader.u32()?;
            let mut effects = Vec::new();
            for _ in 0..effect_count {
                effects.push(reader.string()?);
            }
            functions.push(FunctionSig {
                name,
                visibility,
                type_parameters,
                parameters,
                return_type,
                effects,
            });
        }
        Ok(Self {
            crate_name,
            functions,
        })
    }

    /// Renders the interface as JSON for tools and AI consumption.
    ///
    /// JSON is an export format only; the binary encoding remains canonical.
    #[must_use]
    pub fn to_json(&self) -> String {
        let mut out = String::new();
        out.push_str("{\n  \"format_version\": ");
        out.push_str(&FORMAT_VERSION.to_string());
        out.push_str(",\n  \"crate_name\": ");
        push_json_string(&mut out, &self.crate_name);
        out.push_str(",\n  \"functions\": [");
        for (index, function) in self.functions.iter().enumerate() {
            if index > 0 {
                out.push(',');
            }
            out.push_str("\n    {\n      \"name\": ");
            push_json_string(&mut out, &function.name);
            out.push_str(",\n      \"visibility\": ");
            push_json_string(&mut out, &function.visibility.to_string());
            out.push_str(",\n      \"type_parameters\": [");
            for (position, parameter) in function.type_parameters.iter().enumerate() {
                if position > 0 {
                    out.push_str(", ");
                }
                push_json_string(&mut out, parameter);
            }
            out.push_str("],\n      \"parameters\": [");
            for (position, parameter) in function.parameters.iter().enumerate() {
                if position > 0 {
                    out.push(',');
                }
                out.push_str("\n        {\"name\": ");
                push_json_string(&mut out, &parameter.name);
                out.push_str(", \"mode\": ");
                push_json_string(&mut out, &parameter.mode.to_string());
                out.push_str(", \"type\": ");
                match &parameter.ty {
                    Some(ty) => push_json_string(&mut out, &ty.render()),
                    None => out.push_str("null"),
                }
                out.push('}');
            }
            if !function.parameters.is_empty() {
                out.push_str("\n      ");
            }
            out.push_str("],\n      \"return_type\": ");
            match &function.return_type {
                Some(ty) => push_json_string(&mut out, &ty.render()),
                None => out.push_str("null"),
            }
            out.push_str(",\n      \"effects\": [");
            for (position, effect) in function.effects.iter().enumerate() {
                if position > 0 {
                    out.push_str(", ");
                }
                push_json_string(&mut out, effect);
            }
            out.push_str("]\n    }");
        }
        if !self.functions.is_empty() {
            out.push_str("\n  ");
        }
        out.push_str("]\n}\n");
        out
    }
}

/// Errors from encoding or decoding an interface file.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum XifError {
    /// The buffer does not start with [`MAGIC`].
    #[error("not an XIF file: bad magic")]
    BadMagic,
    /// The file was written by an incompatible format version.
    #[error("unsupported XIF version {0}")]
    UnsupportedVersion(u16),
    /// The buffer ends before the declared payload does.
    #[error("truncated XIF payload")]
    Truncated,
    /// The declared payload length is smaller than the buffer.
    #[error("trailing bytes after XIF payload")]
    TrailingBytes,
    /// The payload does not match its SHA-256 header.
    #[error("XIF content hash mismatch")]
    HashMismatch,
    /// A length or count does not fit its encoding width.
    #[error("XIF section too large")]
    TooLarge,
    /// A string field is not valid UTF-8.
    #[error("invalid UTF-8 in XIF string field")]
    InvalidString,
    /// A visibility tag is not defined by this format version.
    #[error("invalid XIF visibility tag {0}")]
    InvalidVisibility(u8),
    /// A parameter mode tag is not defined by this format version.
    #[error("invalid XIF parameter mode tag {0}")]
    InvalidParamMode(u8),
    /// A type tree tag is not defined by this format version.
    #[error("invalid XIF type tag {0}")]
    InvalidTypeTag(u8),
    /// A C FFI type tag is not defined by this format version.
    #[error("invalid XIF C type tag {0}")]
    InvalidCType(u8),
    /// An integer width is not one of 8, 16, 32, 64, 128.
    #[error("invalid XIF integer width {0}")]
    InvalidTypeWidth(u8),
    /// A type tree nests deeper than [`MAX_TYPE_DEPTH`].
    #[error("XIF type nesting too deep")]
    TypeTooDeep,
}

fn push_string(out: &mut Vec<u8>, text: &str) -> Result<(), XifError> {
    let len = u64::try_from(text.len()).map_err(|_| XifError::TooLarge)?;
    out.extend_from_slice(&len.to_le_bytes());
    out.extend_from_slice(text.as_bytes());
    Ok(())
}

fn push_count(out: &mut Vec<u8>, len: usize) -> Result<(), XifError> {
    let count = u32::try_from(len).map_err(|_| XifError::TooLarge)?;
    out.extend_from_slice(&count.to_le_bytes());
    Ok(())
}

fn push_width(out: &mut Vec<u8>, width: Option<u8>) {
    match width {
        Some(bits) => {
            out.push(1);
            out.push(bits);
        }
        None => out.push(0),
    }
}

fn push_type(out: &mut Vec<u8>, ty: &TypeRepr) -> Result<(), XifError> {
    match ty {
        TypeRepr::Int => out.push(0),
        TypeRepr::UnsignedInt(width) => {
            out.push(1);
            push_width(out, *width);
        }
        TypeRepr::IntSized(width) => {
            out.push(2);
            push_width(out, *width);
        }
        TypeRepr::Float => out.push(3),
        TypeRepr::Bool => out.push(4),
        TypeRepr::String => out.push(5),
        TypeRepr::Char => out.push(6),
        TypeRepr::Unit => out.push(7),
        TypeRepr::Never => out.push(8),
        TypeRepr::Dynamic => out.push(9),
        TypeRepr::Void => out.push(10),
        TypeRepr::Array(element) => {
            out.push(11);
            push_type(out, element)?;
        }
        TypeRepr::FixedArray(element, length) => {
            out.push(12);
            push_type(out, element)?;
            out.extend_from_slice(&length.to_le_bytes());
        }
        TypeRepr::Dictionary(key, value) => {
            out.push(13);
            push_type(out, key)?;
            push_type(out, value)?;
        }
        TypeRepr::Record { name, fields } => {
            out.push(14);
            push_string(out, name)?;
            push_count(out, fields.len())?;
            for (field_name, field_type) in fields {
                push_string(out, field_name)?;
                push_type(out, field_type)?;
            }
        }
        TypeRepr::Union { name, variants } => {
            out.push(15);
            push_string(out, name)?;
            push_count(out, variants.len())?;
            for variant in variants {
                push_type(out, variant)?;
            }
        }
        TypeRepr::Tuple(elements) => {
            out.push(16);
            push_count(out, elements.len())?;
            for element in elements {
                push_type(out, element)?;
            }
        }
        TypeRepr::Function {
            parameters,
            return_type,
        } => {
            out.push(17);
            push_count(out, parameters.len())?;
            for parameter in parameters {
                push_type(out, parameter)?;
            }
            push_type(out, return_type)?;
        }
        TypeRepr::Async(value) => {
            out.push(18);
            push_type(out, value)?;
        }
        TypeRepr::Reference(value) => {
            out.push(19);
            push_type(out, value)?;
        }
        TypeRepr::MutableReference(value) => {
            out.push(20);
            push_type(out, value)?;
        }
        TypeRepr::Pointer(value) => {
            out.push(21);
            push_type(out, value)?;
        }
        TypeRepr::ConstPointer(value) => {
            out.push(22);
            push_type(out, value)?;
        }
        TypeRepr::MutPointer(value) => {
            out.push(23);
            push_type(out, value)?;
        }
        TypeRepr::Wrapper(value) => {
            out.push(24);
            push_type(out, value)?;
        }
        TypeRepr::Generic(name) => {
            out.push(25);
            push_string(out, name)?;
        }
        TypeRepr::TypeParam(name) => {
            out.push(26);
            push_string(out, name)?;
        }
        TypeRepr::TypeConstructor { name, arguments } => {
            out.push(27);
            push_string(out, name)?;
            push_count(out, arguments.len())?;
            for argument in arguments {
                push_type(out, argument)?;
            }
        }
        TypeRepr::Var(name) => {
            out.push(28);
            push_string(out, name)?;
        }
        TypeRepr::C(ty) => {
            out.push(29);
            out.push(ty.code());
        }
    }
    Ok(())
}

fn push_optional_type(out: &mut Vec<u8>, ty: Option<&TypeRepr>) -> Result<(), XifError> {
    match ty {
        Some(ty) => {
            out.push(1);
            push_type(out, ty)
        }
        None => {
            out.push(0);
            Ok(())
        }
    }
}

fn read_width(reader: &mut Reader<'_>) -> Result<Option<u8>, XifError> {
    match reader.u8()? {
        0 => Ok(None),
        1 => {
            let bits = reader.u8()?;
            if matches!(bits, 8 | 16 | 32 | 64 | 128) {
                Ok(Some(bits))
            } else {
                Err(XifError::InvalidTypeWidth(bits))
            }
        }
        tag => Err(XifError::InvalidTypeTag(tag)),
    }
}

fn read_type(reader: &mut Reader<'_>, depth: u16) -> Result<TypeRepr, XifError> {
    if depth >= MAX_TYPE_DEPTH {
        return Err(XifError::TypeTooDeep);
    }
    let nested = depth + 1;
    let ty = match reader.u8()? {
        0 => TypeRepr::Int,
        1 => TypeRepr::UnsignedInt(read_width(reader)?),
        2 => TypeRepr::IntSized(read_width(reader)?),
        3 => TypeRepr::Float,
        4 => TypeRepr::Bool,
        5 => TypeRepr::String,
        6 => TypeRepr::Char,
        7 => TypeRepr::Unit,
        8 => TypeRepr::Never,
        9 => TypeRepr::Dynamic,
        10 => TypeRepr::Void,
        11 => TypeRepr::Array(Box::new(read_type(reader, nested)?)),
        12 => {
            let element = Box::new(read_type(reader, nested)?);
            TypeRepr::FixedArray(element, reader.u64()?)
        }
        13 => {
            let key = Box::new(read_type(reader, nested)?);
            let value = Box::new(read_type(reader, nested)?);
            TypeRepr::Dictionary(key, value)
        }
        14 => {
            let name = reader.string()?;
            let field_count = reader.u32()?;
            let mut fields = Vec::new();
            for _ in 0..field_count {
                let field_name = reader.string()?;
                let field_type = read_type(reader, nested)?;
                fields.push((field_name, field_type));
            }
            TypeRepr::Record { name, fields }
        }
        15 => {
            let name = reader.string()?;
            let variant_count = reader.u32()?;
            let mut variants = Vec::new();
            for _ in 0..variant_count {
                variants.push(read_type(reader, nested)?);
            }
            TypeRepr::Union { name, variants }
        }
        16 => {
            let element_count = reader.u32()?;
            let mut elements = Vec::new();
            for _ in 0..element_count {
                elements.push(read_type(reader, nested)?);
            }
            TypeRepr::Tuple(elements)
        }
        17 => {
            let parameter_count = reader.u32()?;
            let mut parameters = Vec::new();
            for _ in 0..parameter_count {
                parameters.push(read_type(reader, nested)?);
            }
            let return_type = Box::new(read_type(reader, nested)?);
            TypeRepr::Function {
                parameters,
                return_type,
            }
        }
        18 => TypeRepr::Async(Box::new(read_type(reader, nested)?)),
        19 => TypeRepr::Reference(Box::new(read_type(reader, nested)?)),
        20 => TypeRepr::MutableReference(Box::new(read_type(reader, nested)?)),
        21 => TypeRepr::Pointer(Box::new(read_type(reader, nested)?)),
        22 => TypeRepr::ConstPointer(Box::new(read_type(reader, nested)?)),
        23 => TypeRepr::MutPointer(Box::new(read_type(reader, nested)?)),
        24 => TypeRepr::Wrapper(Box::new(read_type(reader, nested)?)),
        25 => TypeRepr::Generic(reader.string()?),
        26 => TypeRepr::TypeParam(reader.string()?),
        27 => {
            let name = reader.string()?;
            let argument_count = reader.u32()?;
            let mut arguments = Vec::new();
            for _ in 0..argument_count {
                arguments.push(read_type(reader, nested)?);
            }
            TypeRepr::TypeConstructor { name, arguments }
        }
        28 => TypeRepr::Var(reader.string()?),
        29 => TypeRepr::C(CTypeRepr::from_code(reader.u8()?)?),
        tag => return Err(XifError::InvalidTypeTag(tag)),
    };
    Ok(ty)
}

fn read_optional_type(reader: &mut Reader<'_>, depth: u16) -> Result<Option<TypeRepr>, XifError> {
    match reader.u8()? {
        0 => Ok(None),
        1 => read_type(reader, depth).map(Some),
        tag => Err(XifError::InvalidTypeTag(tag)),
    }
}

fn push_json_string(out: &mut String, text: &str) {
    out.push('"');
    for character in text.chars() {
        match character {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            control if control < '\u{20}' => {
                use std::fmt::Write as _;
                // Writing to a String cannot fail; ignore the result.
                let _ = write!(out, "\\u{:04x}", u32::from(control));
            }
            other => out.push(other),
        }
    }
    out.push('"');
}

struct Reader<'a> {
    bytes: &'a [u8],
    position: usize,
}

impl<'a> Reader<'a> {
    const fn new(bytes: &'a [u8]) -> Self {
        Self { bytes, position: 0 }
    }

    fn is_empty(&self) -> bool {
        self.position >= self.bytes.len()
    }

    fn take(&mut self, len: usize) -> Result<&'a [u8], XifError> {
        let end = self.position.checked_add(len).ok_or(XifError::Truncated)?;
        if end > self.bytes.len() {
            return Err(XifError::Truncated);
        }
        let slice = &self.bytes[self.position..end];
        self.position = end;
        Ok(slice)
    }

    fn u8(&mut self) -> Result<u8, XifError> {
        Ok(self.take(1)?[0])
    }

    fn u32(&mut self) -> Result<u32, XifError> {
        let bytes: [u8; 4] = self.take(4)?.try_into().map_err(|_| XifError::Truncated)?;
        Ok(u32::from_le_bytes(bytes))
    }

    fn u64(&mut self) -> Result<u64, XifError> {
        let bytes: [u8; 8] = self.take(8)?.try_into().map_err(|_| XifError::Truncated)?;
        Ok(u64::from_le_bytes(bytes))
    }

    fn string(&mut self) -> Result<String, XifError> {
        let len = self.u64()?;
        let len = usize::try_from(len).map_err(|_| XifError::TooLarge)?;
        let bytes = self.take(len)?;
        std::str::from_utf8(bytes)
            .map(str::to_owned)
            .map_err(|_| XifError::InvalidString)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> Interface {
        let mut interface = Interface::new("demo");
        interface.push_function(FunctionSig {
            name: "add".to_string(),
            visibility: Visibility::Public,
            type_parameters: Vec::new(),
            parameters: vec![
                Parameter {
                    name: "a".to_string(),
                    ty: Some(TypeRepr::Int),
                    mode: ParamMode::Owned,
                },
                Parameter {
                    name: "b".to_string(),
                    ty: Some(TypeRepr::Int),
                    mode: ParamMode::Borrow,
                },
            ],
            return_type: Some(TypeRepr::Int),
            effects: vec!["IO".to_string()],
        });
        interface.push_function(FunctionSig {
            name: "identity".to_string(),
            visibility: Visibility::Internal,
            type_parameters: vec!["T".to_string()],
            parameters: vec![Parameter {
                name: "value".to_string(),
                ty: None,
                mode: ParamMode::BorrowMut,
            }],
            return_type: None,
            effects: Vec::new(),
        });
        interface
    }

    #[test]
    fn binary_roundtrip_preserves_every_field() {
        let interface = sample();
        let bytes = interface.encode().expect("encode");
        let decoded = Interface::decode(&bytes).expect("decode");
        assert_eq!(decoded, interface);
    }

    #[test]
    fn encoding_is_deterministic_and_hash_matches_payload() {
        let interface = sample();
        let first = interface.encode().expect("encode");
        let second = interface.encode().expect("encode");
        assert_eq!(first, second);
        assert_eq!(
            interface.content_hash().expect("hash"),
            sha256::sha256(&interface.encode_payload().expect("payload"))
        );
    }

    #[test]
    fn decode_rejects_corruption() {
        let bytes = sample().encode().expect("encode");

        let mut bad_magic = bytes.clone();
        bad_magic[0] = b'Y';
        assert_eq!(Interface::decode(&bad_magic), Err(XifError::BadMagic));

        let mut bad_version = bytes.clone();
        bad_version[4] = 0xff;
        assert_eq!(
            Interface::decode(&bad_version),
            Err(XifError::UnsupportedVersion(u16::from_le_bytes([0xff, 0])))
        );

        assert_eq!(Interface::decode(&bytes[..10]), Err(XifError::Truncated));

        let mut tampered = bytes.clone();
        *tampered.last_mut().expect("non-empty") ^= 0x01;
        assert_eq!(Interface::decode(&tampered), Err(XifError::HashMismatch));

        let mut trailing = bytes;
        trailing.push(0);
        assert_eq!(Interface::decode(&trailing), Err(XifError::TrailingBytes));
    }

    #[test]
    fn json_export_contains_signatures() {
        let json = sample().to_json();
        assert!(json.contains("\"crate_name\": \"demo\""));
        assert!(json.contains("\"name\": \"add\""));
        assert!(json.contains("\"effects\": [\"IO\"]"));
        assert!(json.contains("\"type\": \"Int\""));
        assert!(json.contains("\"return_type\": null"));
        assert!(json.contains("\"mode\": \"borrow-mut\""));
    }

    fn every_type() -> Vec<TypeRepr> {
        vec![
            TypeRepr::Int,
            TypeRepr::UnsignedInt(None),
            TypeRepr::UnsignedInt(Some(8)),
            TypeRepr::UnsignedInt(Some(128)),
            TypeRepr::IntSized(None),
            TypeRepr::IntSized(Some(16)),
            TypeRepr::Float,
            TypeRepr::Bool,
            TypeRepr::String,
            TypeRepr::Char,
            TypeRepr::Unit,
            TypeRepr::Never,
            TypeRepr::Dynamic,
            TypeRepr::Void,
            TypeRepr::Array(Box::new(TypeRepr::Int)),
            TypeRepr::FixedArray(Box::new(TypeRepr::UnsignedInt(Some(16))), 4),
            TypeRepr::Dictionary(
                Box::new(TypeRepr::String),
                Box::new(TypeRepr::Array(Box::new(TypeRepr::Int))),
            ),
            TypeRepr::Record {
                name: "Point".to_string(),
                fields: vec![
                    ("x".to_string(), TypeRepr::IntSized(Some(32))),
                    ("y".to_string(), TypeRepr::IntSized(Some(32))),
                ],
            },
            TypeRepr::Union {
                name: "Option".to_string(),
                variants: vec![TypeRepr::TypeParam("T".to_string()), TypeRepr::Unit],
            },
            TypeRepr::Tuple(vec![TypeRepr::Int, TypeRepr::String, TypeRepr::Bool]),
            TypeRepr::Function {
                parameters: vec![
                    TypeRepr::Reference(Box::new(TypeRepr::Int)),
                    TypeRepr::MutableReference(Box::new(TypeRepr::String)),
                ],
                return_type: Box::new(TypeRepr::Async(Box::new(TypeRepr::Bool))),
            },
            TypeRepr::Async(Box::new(TypeRepr::Int)),
            TypeRepr::Reference(Box::new(TypeRepr::Int)),
            TypeRepr::MutableReference(Box::new(TypeRepr::Int)),
            TypeRepr::Pointer(Box::new(TypeRepr::Char)),
            TypeRepr::ConstPointer(Box::new(TypeRepr::Char)),
            TypeRepr::MutPointer(Box::new(TypeRepr::Char)),
            TypeRepr::Wrapper(Box::new(TypeRepr::Float)),
            TypeRepr::Generic("List".to_string()),
            TypeRepr::TypeParam("T".to_string()),
            TypeRepr::TypeConstructor {
                name: "Map".to_string(),
                arguments: vec![TypeRepr::String, TypeRepr::Int],
            },
            TypeRepr::Var("$1".to_string()),
            TypeRepr::C(CTypeRepr::Int),
            TypeRepr::C(CTypeRepr::UInt),
            TypeRepr::C(CTypeRepr::Long),
            TypeRepr::C(CTypeRepr::ULong),
            TypeRepr::C(CTypeRepr::LongLong),
            TypeRepr::C(CTypeRepr::ULongLong),
            TypeRepr::C(CTypeRepr::Float),
            TypeRepr::C(CTypeRepr::Double),
            TypeRepr::C(CTypeRepr::Char),
            TypeRepr::C(CTypeRepr::Size),
            TypeRepr::C(CTypeRepr::String),
        ]
    }

    #[test]
    fn every_type_variant_roundtrips_structurally() {
        for ty in every_type() {
            let mut interface = Interface::new("types");
            interface.push_function(FunctionSig {
                name: "f".to_string(),
                visibility: Visibility::Public,
                type_parameters: Vec::new(),
                parameters: vec![Parameter {
                    name: "value".to_string(),
                    ty: Some(ty.clone()),
                    mode: ParamMode::Owned,
                }],
                return_type: Some(ty.clone()),
                effects: Vec::new(),
            });
            let bytes = interface.encode().expect("encode");
            let decoded = Interface::decode(&bytes).expect("decode");
            assert_eq!(decoded, interface, "type did not roundtrip: {ty:?}");
            assert_eq!(decoded.functions[0].parameters[0].ty, Some(ty));
        }
    }

    #[test]
    fn type_rendering_is_stable_and_explicit() {
        assert_eq!(TypeRepr::Int.render(), "Int");
        assert_eq!(TypeRepr::IntSized(None).render(), "IntSized");
        assert_eq!(TypeRepr::IntSized(Some(64)).render(), "i64");
        assert_eq!(TypeRepr::UnsignedInt(Some(8)).render(), "u8");
        assert_eq!(
            TypeRepr::Record {
                name: "Point".to_string(),
                fields: vec![("x".to_string(), TypeRepr::Int)],
            }
            .render(),
            "Record<Point, x: Int>"
        );
        assert_eq!(
            TypeRepr::Array(Box::new(TypeRepr::Wrapper(Box::new(TypeRepr::Float)))).render(),
            "Array<Wrapper<Float>>"
        );
        for ty in every_type() {
            assert!(!ty.render().is_empty());
        }
    }

    #[test]
    fn decode_rejects_pathological_type_nesting() {
        let mut ty = TypeRepr::Int;
        for _ in 0..(MAX_TYPE_DEPTH + 1) {
            ty = TypeRepr::Array(Box::new(ty));
        }
        let mut interface = Interface::new("deep");
        interface.push_function(FunctionSig {
            name: "deep".to_string(),
            visibility: Visibility::Public,
            type_parameters: Vec::new(),
            parameters: Vec::new(),
            return_type: Some(ty),
            effects: Vec::new(),
        });
        let bytes = interface.encode().expect("encode");
        assert!(matches!(
            Interface::decode(&bytes),
            Err(XifError::TypeTooDeep)
        ));
    }

    #[test]
    fn type_decoder_rejects_undefined_tags_and_widths() {
        let mut reader = Reader::new(&[1, 1, 7]);
        assert_eq!(
            read_type(&mut reader, 0),
            Err(XifError::InvalidTypeWidth(7))
        );

        let mut reader = Reader::new(&[2, 1, 0]);
        assert_eq!(
            read_type(&mut reader, 0),
            Err(XifError::InvalidTypeWidth(0))
        );

        let mut reader = Reader::new(&[200]);
        assert_eq!(
            read_type(&mut reader, 0),
            Err(XifError::InvalidTypeTag(200))
        );

        let mut reader = Reader::new(&[29, 99]);
        assert_eq!(read_type(&mut reader, 0), Err(XifError::InvalidCType(99)));

        let mut reader = Reader::new(&[2]);
        assert_eq!(
            read_optional_type(&mut reader, 0),
            Err(XifError::InvalidTypeTag(2))
        );

        let mut reader = Reader::new(&[0]);
        assert_eq!(read_optional_type(&mut reader, 0), Ok(None));
    }

    #[test]
    fn json_escapes_control_characters() {
        let mut interface = Interface::new("quote\"and\\slash\n");
        interface.push_function(FunctionSig {
            name: "tab\there".to_string(),
            visibility: Visibility::Private,
            type_parameters: Vec::new(),
            parameters: Vec::new(),
            return_type: None,
            effects: Vec::new(),
        });
        let json = interface.to_json();
        assert!(json.contains("quote\\\"and\\\\slash\\n"));
        assert!(json.contains("tab\\there"));
    }
}
