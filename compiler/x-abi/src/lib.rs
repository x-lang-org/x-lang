//! X ABI: one source of truth for target layout and runtime constants.
//!
//! XCA2's M5 contract is that backends stop carrying their own layout
//! constants. This crate is the first piece of that contract:
//!
//! - [`TargetSpec`] names an architecture/OS/pointer width.
//! - [`AbiType`] and [`layout_of`] compute sizes, alignment, and field offsets
//!   with C-compatible rules.
//! - [`runtime_layout`] describes the shared runtime's `XValue` and list
//!   header, and derives the `XRT_*` constants used by generated C and Zig.
//! - [`emit_c_header`] and [`emit_zig_constants`] render those constants so
//!   code generation and the runtime header cannot drift.
//!
//! The crate is deliberately dependency-free. Generated layout constants are
//! cross-checked against `library/runtime/xrt.h` by unit tests (the `XRT_*`
//! defines and the `XTag` enum), and the native XIR emitter, the native LIR
//! typed-list fast path, and the Zig typed-list prologue derive their
//! constants from this API. The remaining consumers are migrated in later
//! milestones.

use std::fmt;

/// Architecture a target runs on.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Arch {
    /// x86-64.
    X86_64,
    /// AArch64.
    AArch64,
    /// 32-bit WebAssembly.
    Wasm32,
}

/// Operating environment of a target.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Os {
    /// Linux.
    Linux,
    /// Windows.
    Windows,
    /// macOS.
    Macos,
    /// WebAssembly System Interface.
    Wasi,
}

/// Endianness of a target.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Endian {
    /// Least-significant byte first.
    Little,
    /// Most-significant byte first.
    Big,
}

/// A target ABI configuration.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct TargetSpec {
    /// Target architecture.
    pub arch: Arch,
    /// Target OS/environment.
    pub os: Os,
    /// Pointer width in bits (32 or 64).
    pub pointer_width: u8,
    /// Target endianness.
    pub endian: Endian,
}

impl TargetSpec {
    /// x86-64 Linux with 64-bit pointers.
    #[must_use]
    pub const fn x86_64_linux() -> Self {
        Self {
            arch: Arch::X86_64,
            os: Os::Linux,
            pointer_width: 64,
            endian: Endian::Little,
        }
    }

    /// x86-64 Windows with 64-bit pointers.
    #[must_use]
    pub const fn x86_64_windows() -> Self {
        Self {
            arch: Arch::X86_64,
            os: Os::Windows,
            pointer_width: 64,
            endian: Endian::Little,
        }
    }

    /// AArch64 Linux with 64-bit pointers.
    #[must_use]
    pub const fn aarch64_linux() -> Self {
        Self {
            arch: Arch::AArch64,
            os: Os::Linux,
            pointer_width: 64,
            endian: Endian::Little,
        }
    }

    /// 32-bit WebAssembly on WASI.
    #[must_use]
    pub const fn wasm32_wasi() -> Self {
        Self {
            arch: Arch::Wasm32,
            os: Os::Wasi,
            pointer_width: 32,
            endian: Endian::Little,
        }
    }

    /// Pointer width in bytes.
    #[must_use]
    pub fn pointer_bytes(&self) -> usize {
        usize::from(self.pointer_width) / 8
    }

    /// `true` when the target uses 32-bit pointers.
    #[must_use]
    pub fn is_32_bit(&self) -> bool {
        self.pointer_width == 32
    }
}

impl fmt::Display for TargetSpec {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let arch = match self.arch {
            Arch::X86_64 => "x86_64",
            Arch::AArch64 => "aarch64",
            Arch::Wasm32 => "wasm32",
        };
        let os = match self.os {
            Os::Linux => "linux",
            Os::Windows => "windows",
            Os::Macos => "macos",
            Os::Wasi => "wasi",
        };
        write!(formatter, "{arch}-{os}")
    }
}

/// A name and type pair inside an aggregate.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Field {
    /// Field name.
    pub name: String,
    /// Field type.
    pub ty: AbiType,
}

impl Field {
    /// Creates a named field.
    #[must_use]
    pub fn new(name: impl Into<String>, ty: AbiType) -> Self {
        Self {
            name: name.into(),
            ty,
        }
    }
}

/// A type whose memory layout the ABI defines.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum AbiType {
    /// `bool`, one byte.
    Bool,
    /// Signed 8-bit integer.
    I8,
    /// Unsigned 8-bit integer.
    U8,
    /// Signed 16-bit integer.
    I16,
    /// Unsigned 16-bit integer.
    U16,
    /// Signed 32-bit integer.
    I32,
    /// Unsigned 32-bit integer.
    U32,
    /// Signed 64-bit integer.
    I64,
    /// Unsigned 64-bit integer.
    U64,
    /// IEEE-754 binary32.
    F32,
    /// IEEE-754 binary64.
    F64,
    /// Target-sized pointer.
    Pointer,
    /// Fixed-length array.
    Array {
        /// Element type.
        element: Box<AbiType>,
        /// Number of elements.
        length: usize,
    },
    /// Named aggregate with C field ordering.
    Struct {
        /// Type name.
        name: String,
        /// Fields in declaration order.
        fields: Vec<Field>,
    },
}

impl AbiType {
    /// Builds a named struct type.
    #[must_use]
    pub fn struct_(name: impl Into<String>, fields: Vec<Field>) -> Self {
        Self::Struct {
            name: name.into(),
            fields,
        }
    }

    /// Builds a fixed-length array type.
    #[must_use]
    pub fn array(element: Self, length: usize) -> Self {
        Self::Array {
            element: Box::new(element),
            length,
        }
    }
}

/// Layout of one field within an aggregate.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FieldLayout {
    /// Field name.
    pub name: String,
    /// Byte offset from the aggregate start.
    pub offset: usize,
    /// Layout of the field type.
    pub layout: Layout,
}

/// Size, alignment, and field offsets of a type.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Layout {
    /// Size in bytes, including trailing padding.
    pub size: usize,
    /// Required alignment in bytes (always a power of two).
    pub align: usize,
    /// Field layouts for structs; empty for other types.
    pub fields: Vec<FieldLayout>,
}

impl Layout {
    /// Offset of a named field.
    #[must_use]
    pub fn field_offset(&self, name: &str) -> Option<usize> {
        self.fields
            .iter()
            .find(|field| field.name == name)
            .map(|field| field.offset)
    }
}

/// Rounds `value` up to a multiple of `align`.
const fn align_up(value: usize, align: usize) -> usize {
    let remainder = value % align;
    if remainder == 0 {
        value
    } else {
        value + (align - remainder)
    }
}

/// Computes the C-compatible layout of `ty` for `target`.
///
/// Struct fields are laid out in declaration order; each field is aligned to
/// its own alignment and the struct size is rounded up to the struct
/// alignment. Arrays use the element layout's size rounded to its alignment
/// as the stride.
#[must_use]
pub fn layout_of(ty: &AbiType, target: &TargetSpec) -> Layout {
    match ty {
        AbiType::Bool | AbiType::I8 | AbiType::U8 => Layout {
            size: 1,
            align: 1,
            fields: Vec::new(),
        },
        AbiType::I16 | AbiType::U16 => Layout {
            size: 2,
            align: 2,
            fields: Vec::new(),
        },
        AbiType::I32 | AbiType::U32 | AbiType::F32 => Layout {
            size: 4,
            align: 4,
            fields: Vec::new(),
        },
        AbiType::I64 | AbiType::U64 | AbiType::F64 => Layout {
            size: 8,
            align: 8,
            fields: Vec::new(),
        },
        AbiType::Pointer => {
            let size = target.pointer_bytes();
            Layout {
                size,
                align: size,
                fields: Vec::new(),
            }
        }
        AbiType::Array { element, length } => {
            let element_layout = layout_of(element, target);
            let stride = align_up(element_layout.size, element_layout.align);
            Layout {
                size: stride * length,
                align: element_layout.align,
                fields: Vec::new(),
            }
        }
        AbiType::Struct { fields, .. } => {
            let mut offset = 0usize;
            let mut align = 1usize;
            let mut field_layouts = Vec::with_capacity(fields.len());
            for field in fields {
                let layout = layout_of(&field.ty, target);
                align = align.max(layout.align);
                offset = align_up(offset, layout.align);
                field_layouts.push(FieldLayout {
                    name: field.name.clone(),
                    offset,
                    layout: layout.clone(),
                });
                offset += layout.size;
            }
            Layout {
                size: align_up(offset, align),
                align,
                fields: field_layouts,
            }
        }
    }
}

/// The shared runtime's `XValue`, list-header, and reference-counted object
/// header layouts.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RuntimeLayout {
    /// Boxed dynamic value (`tag: i64`, `payload: 8 bytes`).
    pub xvalue: Layout,
    /// List header (`data`, `len`, `cap`, `kind`).
    pub list_header: Layout,
    /// Reference-counted heap object header (`XrtHeader`).
    pub rc_header: Layout,
    /// Constants generated for C and Zig.
    pub constants: RuntimeConstants,
}

/// `XRT_*` constants shared by generated code and `xrt.c`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RuntimeConstants {
    /// Size of `XValue`.
    pub value_size: usize,
    /// Offset of the `XValue` payload.
    pub value_payload: usize,
    /// Offset of the list data pointer.
    pub list_data: usize,
    /// Offset of the list length.
    pub list_len: usize,
    /// Offset of the list capacity.
    pub list_cap: usize,
    /// Offset of the list element kind.
    pub list_kind: usize,
    /// Size of one typed list slot.
    pub typed_slot: usize,
    /// Size of `XrtHeader`.
    pub rc_header_size: usize,
    /// Minimum alignment of an `xrt_alloc` block (the ABI contract, not the
    /// struct's natural alignment).
    pub rc_header_align: usize,
    /// Offset of the reference count.
    pub rc_offset_rc: usize,
    /// Offset of the header flags.
    pub rc_offset_flags: usize,
    /// Offset of the object kind.
    pub rc_offset_kind: usize,
    /// Offset of the payload length.
    pub rc_offset_len: usize,
    /// Offset of the drop function pointer.
    pub rc_offset_drop: usize,
    /// Offset of the reserved word.
    pub rc_offset_reserved: usize,
}

impl RuntimeConstants {
    /// `XTag::X_INT` — runtime boxed integer.
    pub const XVALUE_TAG_INT: i64 = 0;
    /// `XTag::X_DOUBLE` — runtime boxed float.
    pub const XVALUE_TAG_DOUBLE: i64 = 1;
    /// `XTag::X_BOOL` — runtime boxed boolean.
    pub const XVALUE_TAG_BOOL: i64 = 2;
    /// `XTag::X_CHAR` — runtime boxed character.
    pub const XVALUE_TAG_CHAR: i64 = 3;
    /// `XTag::X_STR` — runtime string.
    pub const XVALUE_TAG_STR: i64 = 4;
    /// `XTag::X_PTR` — runtime raw handle.
    pub const XVALUE_TAG_PTR: i64 = 5;
    /// `XTag::X_LIST` — runtime list.
    pub const XVALUE_TAG_LIST: i64 = 6;
    /// `XTag::X_MAP` — runtime map.
    pub const XVALUE_TAG_MAP: i64 = 7;
    /// `XTag::X_UNIT` — runtime unit.
    pub const XVALUE_TAG_UNIT: i64 = 8;

    /// `XKind::XK_DYN` — boxed 16-byte slots.
    pub const ELEM_KIND_DYN: i64 = 0;
    /// `XKind::XK_INT` — raw 8-byte integer slots.
    pub const ELEM_KIND_INT: i64 = 1;
    /// `XKind::XK_FLOAT` — raw 8-byte float slots.
    pub const ELEM_KIND_FLOAT: i64 = 2;
    /// `XKind::XK_STR` — raw string-pointer slots.
    pub const ELEM_KIND_STR: i64 = 3;
    /// `XKind::XK_PTR` — raw pointer slots.
    pub const ELEM_KIND_PTR: i64 = 4;

    /// `XKind` enumeration values, in declaration order.
    #[must_use]
    pub const fn kinds() -> [(&'static str, i64); 5] {
        [
            ("XK_DYN", Self::ELEM_KIND_DYN),
            ("XK_INT", Self::ELEM_KIND_INT),
            ("XK_FLOAT", Self::ELEM_KIND_FLOAT),
            ("XK_STR", Self::ELEM_KIND_STR),
            ("XK_PTR", Self::ELEM_KIND_PTR),
        ]
    }

    /// `XTag` enumeration values of the runtime `XValue`, in declaration
    /// order. Distinct from [`WideValueLayout::tags`] (the 40-byte
    /// machine-emitter value): the runtime `XValue` is 16 bytes with its own
    /// tag numbering.
    #[must_use]
    pub const fn value_tags() -> [(&'static str, i64); 9] {
        [
            ("X_INT", Self::XVALUE_TAG_INT),
            ("X_DOUBLE", Self::XVALUE_TAG_DOUBLE),
            ("X_BOOL", Self::XVALUE_TAG_BOOL),
            ("X_CHAR", Self::XVALUE_TAG_CHAR),
            ("X_STR", Self::XVALUE_TAG_STR),
            ("X_PTR", Self::XVALUE_TAG_PTR),
            ("X_LIST", Self::XVALUE_TAG_LIST),
            ("X_MAP", Self::XVALUE_TAG_MAP),
            ("X_UNIT", Self::XVALUE_TAG_UNIT),
        ]
    }

    /// `XRT_RC_FLAG_*` values, in declaration order.
    #[must_use]
    pub const fn rc_flags() -> [(&'static str, u32); 4] {
        [
            ("XRT_RC_FLAG_ATOMIC", 1),
            ("XRT_RC_FLAG_CYCLE_CANDIDATE", 2),
            ("XRT_RC_FLAG_STATIC", 4),
            ("XRT_RC_FLAG_PINNED", 8),
        ]
    }

    /// `XRT_KIND_*` values, in declaration order.
    #[must_use]
    pub const fn rc_kinds() -> [(&'static str, u32); 8] {
        [
            ("XRT_KIND_GENERIC", 0),
            ("XRT_KIND_VALUE", 1),
            ("XRT_KIND_STRING", 2),
            ("XRT_KIND_LIST", 3),
            ("XRT_KIND_STRUCT", 4),
            ("XRT_KIND_CLOSURE", 5),
            ("XRT_KIND_TASK", 6),
            ("XRT_KIND_CHANNEL", 7),
        ]
    }
}

/// Layout of the wide `XValue` used by machine-code emitters: five
/// slots — `tag`, `int`, `float`, `bool` (8 bytes each) and `string`
/// (pointer-sized) — at fixed offsets. Distinct from the runtime's
/// 16-byte `XValue` ([`runtime_layout`]): this is the Tier1 native
/// emitter's calling-convention value representation, described here
/// so the emitter's constants cannot drift from the ABI crate.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct WideValueLayout {
    /// Total size in bytes.
    pub size: usize,
    /// Alignment in bytes.
    pub align: usize,
    /// Offset of the tag slot.
    pub tag: usize,
    /// Offset of the integer payload slot.
    pub int: usize,
    /// Offset of the float payload slot.
    pub float: usize,
    /// Offset of the boolean payload slot.
    pub bool: usize,
    /// Offset of the string payload slot.
    pub string: usize,
}

impl WideValueLayout {
    /// `TAG_*` enumeration values of the wide value, in declaration order.
    #[must_use]
    pub const fn tags() -> [(&'static str, i64); 9] {
        [
            ("TAG_INT", 0),
            ("TAG_FLOAT", 1),
            ("TAG_BOOL", 2),
            ("TAG_STR", 3),
            ("TAG_UNIT", 4),
            ("TAG_LIST", 5),
            ("TAG_MAP", 6),
            ("TAG_CHAR", 7),
            ("TAG_PTR", 8),
        ]
    }

    /// Computes the wide value layout for a pointer width in bits
    /// (32 or 64; other widths fall back to 64-bit slots).
    #[must_use]
    pub const fn for_pointer_width(pointer_width: u32) -> Self {
        let string_size = if pointer_width == 32 { 4 } else { 8 };
        let string = 32;
        Self {
            size: align_up(string + string_size, 8),
            align: 8,
            tag: 0,
            int: 8,
            float: 16,
            bool: 24,
            string,
        }
    }
}

/// Dynamic-collection layout used by the native XIR emitter's runtime
/// helpers (paired with the 40-byte `WideValueLayout`): list header
/// 32 B (len@0, cap@8, data@16, reserved@24) over a wide-value
/// element array; map header 24 B (len@0, cap@8, entries@16) over
/// 80-byte entries (key@0, val@40). Element/entry strides are
/// computed in the emitter with `lea` chains (5*8=40, 10*8=80);
/// this struct pins the sizes, field offsets and initial capacity
/// so those literals have a single source.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CollectionLayout {
    /// List header size in bytes (32).
    pub list_header_size: usize,
    /// Offset of the length field in the list header (0).
    pub list_header_len: usize,
    /// Offset of the capacity field in the list header (8).
    pub list_header_cap: usize,
    /// Offset of the data-pointer field in the list header (16).
    pub list_header_data: usize,
    /// Map header size in bytes (24).
    pub map_header_size: usize,
    /// Offset of the length field in the map header (0).
    pub map_header_len: usize,
    /// Offset of the capacity field in the map header (8).
    pub map_header_cap: usize,
    /// Offset of the entries-pointer field in the map header (16).
    pub map_header_entries: usize,
    /// Map entry size in bytes (80 = two wide values).
    pub map_entry_size: usize,
    /// Offset of the key wide value in an entry (0).
    pub map_entry_key: usize,
    /// Offset of the value wide value in an entry (40).
    pub map_entry_val: usize,
    /// Initial element capacity of a fresh list (16).
    pub initial_capacity: usize,
    /// Initial entry capacity of a fresh map (8).
    pub map_initial_capacity: usize,
}

impl CollectionLayout {
    /// The native emitter's collection layout.
    #[must_use]
    pub const fn native() -> Self {
        Self {
            list_header_size: 32,
            list_header_len: 0,
            list_header_cap: 8,
            list_header_data: 16,
            map_header_size: 24,
            map_header_len: 0,
            map_header_cap: 8,
            map_header_entries: 16,
            map_entry_size: 80,
            map_entry_key: 0,
            map_entry_val: 40,
            initial_capacity: 16,
            map_initial_capacity: 8,
        }
    }
}

/// Computes the runtime layouts and constants for `target`.
#[must_use]
pub fn runtime_layout(target: &TargetSpec) -> RuntimeLayout {
    let xvalue = layout_of(
        &AbiType::struct_(
            "XValue",
            vec![
                Field::new("tag", AbiType::I64),
                Field::new("payload", AbiType::U64),
            ],
        ),
        target,
    );
    let list_header = layout_of(
        &AbiType::struct_(
            "XListHeader",
            vec![
                Field::new("data", AbiType::Pointer),
                Field::new("len", AbiType::I64),
                Field::new("cap", AbiType::I64),
                Field::new("kind", AbiType::I64),
            ],
        ),
        target,
    );
    let rc_header = layout_of(
        &AbiType::struct_(
            "XrtHeader",
            vec![
                Field::new("rc", AbiType::U32),
                Field::new("flags", AbiType::U32),
                Field::new("kind", AbiType::U32),
                Field::new("len", AbiType::U32),
                Field::new("drop", AbiType::Pointer),
                Field::new("reserved", AbiType::U64),
            ],
        ),
        target,
    );
    let constants = RuntimeConstants {
        value_size: xvalue.size,
        value_payload: xvalue.field_offset("payload").unwrap_or_default(),
        list_data: list_header.field_offset("data").unwrap_or_default(),
        list_len: list_header.field_offset("len").unwrap_or_default(),
        list_cap: list_header.field_offset("cap").unwrap_or_default(),
        list_kind: list_header.field_offset("kind").unwrap_or_default(),
        typed_slot: layout_of(&AbiType::I64, target).size,
        rc_header_size: rc_header.size,
        rc_header_align: 16,
        rc_offset_rc: rc_header.field_offset("rc").unwrap_or_default(),
        rc_offset_flags: rc_header.field_offset("flags").unwrap_or_default(),
        rc_offset_kind: rc_header.field_offset("kind").unwrap_or_default(),
        rc_offset_len: rc_header.field_offset("len").unwrap_or_default(),
        rc_offset_drop: rc_header.field_offset("drop").unwrap_or_default(),
        rc_offset_reserved: rc_header.field_offset("reserved").unwrap_or_default(),
    };
    RuntimeLayout {
        xvalue,
        list_header,
        rc_header,
        constants,
    }
}

/// Renders the `XRT_*` constants as a C header.
#[must_use]
pub fn emit_c_header(target: &TargetSpec) -> String {
    let runtime = runtime_layout(target);
    let constants = &runtime.constants;
    let mut out = String::new();
    out.push_str("/* Generated by x-abi. Do not edit. */\n");
    out.push_str(&format!(
        "/* target: {target}, pointer width: {} bits */\n",
        target.pointer_width
    ));
    out.push_str("#ifndef X_ABI_GENERATED_H\n#define X_ABI_GENERATED_H\n\n");
    out.push_str(&format!(
        "#define XRT_VALUE_SIZE {}\n",
        constants.value_size
    ));
    out.push_str(&format!(
        "#define XRT_VALUE_PAYLOAD {}\n",
        constants.value_payload
    ));
    out.push_str(&format!("#define XRT_LIST_DATA {}\n", constants.list_data));
    out.push_str(&format!("#define XRT_LIST_LEN {}\n", constants.list_len));
    out.push_str(&format!("#define XRT_LIST_CAP {}\n", constants.list_cap));
    out.push_str(&format!("#define XRT_LIST_KIND {}\n", constants.list_kind));
    out.push_str(&format!(
        "#define XRT_TYPED_SLOT {}\n\n",
        constants.typed_slot
    ));
    out.push_str(&format!(
        "#define XRT_RC_HEADER_SIZE {}\n",
        constants.rc_header_size
    ));
    out.push_str(&format!(
        "#define XRT_RC_HEADER_ALIGN {}\n",
        constants.rc_header_align
    ));
    out.push_str(&format!(
        "#define XRT_RC_OFFSET_RC {}\n",
        constants.rc_offset_rc
    ));
    out.push_str(&format!(
        "#define XRT_RC_OFFSET_FLAGS {}\n",
        constants.rc_offset_flags
    ));
    out.push_str(&format!(
        "#define XRT_RC_OFFSET_KIND {}\n",
        constants.rc_offset_kind
    ));
    out.push_str(&format!(
        "#define XRT_RC_OFFSET_LEN {}\n",
        constants.rc_offset_len
    ));
    out.push_str(&format!(
        "#define XRT_RC_OFFSET_DROP {}\n",
        constants.rc_offset_drop
    ));
    out.push_str(&format!(
        "#define XRT_RC_OFFSET_RESERVED {}\n\n",
        constants.rc_offset_reserved
    ));
    for (name, value) in RuntimeConstants::rc_flags() {
        out.push_str(&format!("#define {name} {value}\n"));
    }
    out.push('\n');
    for (name, value) in RuntimeConstants::rc_kinds() {
        out.push_str(&format!("#define {name} {value}\n"));
    }
    out.push_str("\ntypedef enum {\n");
    for (name, value) in RuntimeConstants::kinds() {
        out.push_str(&format!("    {name} = {value},\n"));
    }
    out.push_str("} XKind;\n\n#endif /* X_ABI_GENERATED_H */\n");
    out
}

/// Renders the `XRT_*` constants as Zig declarations.
#[must_use]
pub fn emit_zig_constants(target: &TargetSpec) -> String {
    let runtime = runtime_layout(target);
    let constants = &runtime.constants;
    let mut out = String::new();
    out.push_str("// Generated by x-abi. Do not edit.\n");
    out.push_str(&format!(
        "// target: {target}, pointer width: {} bits\n\n",
        target.pointer_width
    ));
    out.push_str(&format!(
        "pub const XRT_VALUE_SIZE: usize = {};\n",
        constants.value_size
    ));
    out.push_str(&format!(
        "pub const XRT_VALUE_PAYLOAD: usize = {};\n",
        constants.value_payload
    ));
    out.push_str(&format!(
        "pub const XRT_LIST_DATA: usize = {};\n",
        constants.list_data
    ));
    out.push_str(&format!(
        "pub const XRT_LIST_LEN: usize = {};\n",
        constants.list_len
    ));
    out.push_str(&format!(
        "pub const XRT_LIST_CAP: usize = {};\n",
        constants.list_cap
    ));
    out.push_str(&format!(
        "pub const XRT_LIST_KIND: usize = {};\n",
        constants.list_kind
    ));
    out.push_str(&format!(
        "pub const XRT_TYPED_SLOT: usize = {};\n\n",
        constants.typed_slot
    ));
    out.push_str(&format!(
        "pub const XRT_RC_HEADER_SIZE: usize = {};\n",
        constants.rc_header_size
    ));
    out.push_str(&format!(
        "pub const XRT_RC_HEADER_ALIGN: usize = {};\n",
        constants.rc_header_align
    ));
    out.push_str(&format!(
        "pub const XRT_RC_OFFSET_RC: usize = {};\n",
        constants.rc_offset_rc
    ));
    out.push_str(&format!(
        "pub const XRT_RC_OFFSET_FLAGS: usize = {};\n",
        constants.rc_offset_flags
    ));
    out.push_str(&format!(
        "pub const XRT_RC_OFFSET_KIND: usize = {};\n",
        constants.rc_offset_kind
    ));
    out.push_str(&format!(
        "pub const XRT_RC_OFFSET_LEN: usize = {};\n",
        constants.rc_offset_len
    ));
    out.push_str(&format!(
        "pub const XRT_RC_OFFSET_DROP: usize = {};\n",
        constants.rc_offset_drop
    ));
    out.push_str(&format!(
        "pub const XRT_RC_OFFSET_RESERVED: usize = {};\n\n",
        constants.rc_offset_reserved
    ));
    for (name, value) in RuntimeConstants::rc_flags() {
        out.push_str(&format!("pub const {name}: u32 = {value};\n"));
    }
    out.push('\n');
    for (name, value) in RuntimeConstants::rc_kinds() {
        out.push_str(&format!("pub const {name}: u32 = {value};\n"));
    }
    out.push('\n');
    for (name, value) in RuntimeConstants::kinds() {
        out.push_str(&format!("pub const {name}: i64 = {value};\n"));
    }
    out
}

/// Renders Zig declarations and compile-time checks for the runtime layouts
/// used by generated typed-list fast paths.
///
/// The field list lives here, next to [`runtime_layout`], so the Zig backend no
/// longer carries its own copy of `XValue`/list-header offsets. On a 32-bit
/// pointer target the structs naturally shrink the pointer field and the
/// comptime checks assert the x-abi-computed offsets.
#[must_use]
pub fn emit_zig_layout_helpers(target: &TargetSpec) -> String {
    let runtime = runtime_layout(target);
    let constants = &runtime.constants;
    format!(
        r#"const __XValueLayout = extern struct {{
    tag: u32,
    payload: u64,
}};

const __XListLayout = extern struct {{
    data: ?*anyopaque,
    len: i64,
    cap: i64,
    kind: u8,
}};

// Runtime XValue tag and element-kind values. Generated here so the typed
// list fast paths in the Zig backend never repeat numeric literals that the
// runtime header also defines.
const __x_tag_list: u32 = {tag_list};
const __x_kind_int: u8 = {kind_int};
const __x_kind_float: u8 = {kind_float};
const __x_kind_str: u8 = {kind_str};
const __x_kind_ptr: u8 = {kind_ptr};

comptime {{
    if (@sizeOf(__XValueLayout) != {value_size} or @offsetOf(__XValueLayout, "payload") != {payload})
        @compileError("xrt XValue layout mismatch");
    if (@sizeOf(__XListLayout) != {list_size} or @offsetOf(__XListLayout, "data") != {list_data})
        @compileError("xrt XList data layout mismatch");
    if (@offsetOf(__XListLayout, "len") != {list_len} or @offsetOf(__XListLayout, "cap") != {list_cap})
        @compileError("xrt XList len/cap layout mismatch");
    if (@offsetOf(__XListLayout, "kind") != {list_kind})
        @compileError("xrt XList kind layout mismatch");
}}
"#,
        value_size = constants.value_size,
        payload = constants.value_payload,
        list_size = runtime.list_header.size,
        list_data = constants.list_data,
        list_len = constants.list_len,
        list_cap = constants.list_cap,
        list_kind = constants.list_kind,
        tag_list = RuntimeConstants::XVALUE_TAG_LIST,
        kind_int = RuntimeConstants::ELEM_KIND_INT,
        kind_float = RuntimeConstants::ELEM_KIND_FLOAT,
        kind_str = RuntimeConstants::ELEM_KIND_STR,
        kind_ptr = RuntimeConstants::ELEM_KIND_PTR,
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    const XRT_HEADER: &str = include_str!("../../../library/runtime/xrt.h");

    fn header_define(name: &str) -> usize {
        let prefix = format!("#define {name} ");
        XRT_HEADER
            .lines()
            .find_map(|line| line.strip_prefix(&prefix))
            .and_then(|value| value.trim().parse().ok())
            .unwrap_or_else(|| panic!("missing #define {name} in xrt.h"))
    }

    /// Parses the first `typedef enum { … } XTag;` block of `xrt.h`.
    fn header_value_tags() -> Vec<(String, i64)> {
        let mut values = Vec::new();
        let mut inside = false;
        for line in XRT_HEADER.lines() {
            let trimmed = line.trim();
            if trimmed == "typedef enum {" {
                inside = true;
                continue;
            }
            if !inside {
                continue;
            }
            if trimmed == "} XTag;" {
                break;
            }
            let entry = trimmed.trim_end_matches(',');
            if let Some((name, value)) = entry.split_once('=') {
                values.push((name.trim().to_string(), value.trim().parse().unwrap()));
            }
        }
        values
    }

    #[test]
    fn runtime_value_tags_match_the_checked_in_header() {
        let expected = header_value_tags();
        assert_eq!(expected.len(), 9, "XTag enum must have nine variants");
        let actual: Vec<(String, i64)> = RuntimeConstants::value_tags()
            .iter()
            .map(|(name, value)| ((*name).to_string(), *value))
            .collect();
        assert_eq!(actual, expected);
    }

    #[test]
    fn primitive_sizes_and_alignments_are_c_compatible() {
        let target = TargetSpec::x86_64_linux();
        for (ty, size, align) in [
            (AbiType::Bool, 1, 1),
            (AbiType::I8, 1, 1),
            (AbiType::U16, 2, 2),
            (AbiType::I32, 4, 4),
            (AbiType::F64, 8, 8),
            (AbiType::Pointer, 8, 8),
        ] {
            let layout = layout_of(&ty, &target);
            assert_eq!((layout.size, layout.align), (size, align), "{ty:?}");
        }
    }

    #[test]
    fn struct_fields_are_aligned_with_trailing_padding() {
        let target = TargetSpec::x86_64_linux();
        let ty = AbiType::struct_(
            "Mixed",
            vec![
                Field::new("a", AbiType::U8),
                Field::new("b", AbiType::I64),
                Field::new("c", AbiType::U8),
            ],
        );
        let layout = layout_of(&ty, &target);
        assert_eq!(layout.field_offset("a"), Some(0));
        assert_eq!(layout.field_offset("b"), Some(8));
        assert_eq!(layout.field_offset("c"), Some(16));
        assert_eq!(layout.align, 8);
        assert_eq!(layout.size, 24);
    }

    #[test]
    fn array_uses_padded_stride() {
        let target = TargetSpec::x86_64_linux();
        let element = AbiType::struct_(
            "Pair",
            vec![
                Field::new("tag", AbiType::U8),
                Field::new("value", AbiType::I64),
            ],
        );
        let layout = layout_of(&AbiType::array(element, 3), &target);
        assert_eq!(layout.align, 8);
        assert_eq!(layout.size, 48);
    }

    #[test]
    fn wasm32_pointer_is_four_bytes() {
        let layout = layout_of(&AbiType::Pointer, &TargetSpec::wasm32_wasi());
        assert_eq!((layout.size, layout.align), (4, 4));
    }

    #[test]
    fn runtime_layout_matches_the_checked_in_header() {
        let target = TargetSpec::x86_64_linux();
        let runtime = runtime_layout(&target);
        assert_eq!(runtime.xvalue.size, 16);
        assert_eq!(
            runtime.constants.value_size,
            header_define("XRT_VALUE_SIZE")
        );
        assert_eq!(
            runtime.constants.value_payload,
            header_define("XRT_VALUE_PAYLOAD")
        );
        assert_eq!(runtime.constants.list_data, header_define("XRT_LIST_DATA"));
        assert_eq!(runtime.constants.list_len, header_define("XRT_LIST_LEN"));
        assert_eq!(runtime.constants.list_cap, header_define("XRT_LIST_CAP"));
        assert_eq!(runtime.constants.list_kind, header_define("XRT_LIST_KIND"));
        assert_eq!(
            runtime.constants.typed_slot,
            header_define("XRT_TYPED_SLOT")
        );
        assert_eq!(runtime.list_header.size, 32);
        assert_eq!(runtime.rc_header.size, 32);
        assert_eq!(
            runtime.constants.rc_header_size,
            header_define("XRT_RC_HEADER_SIZE")
        );
        assert_eq!(
            runtime.constants.rc_header_align,
            header_define("XRT_RC_HEADER_ALIGN")
        );
        for (field, name) in [
            (runtime.constants.rc_offset_rc, "XRT_RC_OFFSET_RC"),
            (runtime.constants.rc_offset_flags, "XRT_RC_OFFSET_FLAGS"),
            (runtime.constants.rc_offset_kind, "XRT_RC_OFFSET_KIND"),
            (runtime.constants.rc_offset_len, "XRT_RC_OFFSET_LEN"),
            (runtime.constants.rc_offset_drop, "XRT_RC_OFFSET_DROP"),
            (
                runtime.constants.rc_offset_reserved,
                "XRT_RC_OFFSET_RESERVED",
            ),
        ] {
            assert_eq!(field, header_define(name), "{name}");
        }
        assert_eq!(runtime.constants.rc_offset_rc, 0);
        assert_eq!(runtime.constants.rc_offset_flags, 4);
        assert_eq!(runtime.constants.rc_offset_kind, 8);
        assert_eq!(runtime.constants.rc_offset_len, 12);
        assert_eq!(runtime.constants.rc_offset_drop, 16);
        assert_eq!(runtime.constants.rc_offset_reserved, 24);
    }

    #[test]
    fn rc_header_layout_is_stable_on_32_bit_targets() {
        let runtime = runtime_layout(&TargetSpec::wasm32_wasi());
        assert_eq!(runtime.rc_header.size, 32);
        assert_eq!(runtime.constants.rc_offset_drop, 16);
        assert_eq!(runtime.constants.rc_offset_reserved, 24);
    }

    #[test]
    fn emitted_c_header_repeats_every_define() {
        let header = emit_c_header(&TargetSpec::x86_64_windows());
        for name in [
            "XRT_VALUE_SIZE",
            "XRT_VALUE_PAYLOAD",
            "XRT_LIST_DATA",
            "XRT_LIST_LEN",
            "XRT_LIST_CAP",
            "XRT_LIST_KIND",
            "XRT_TYPED_SLOT",
            "XRT_RC_HEADER_SIZE",
            "XRT_RC_HEADER_ALIGN",
            "XRT_RC_OFFSET_RC",
            "XRT_RC_OFFSET_FLAGS",
            "XRT_RC_OFFSET_KIND",
            "XRT_RC_OFFSET_LEN",
            "XRT_RC_OFFSET_DROP",
            "XRT_RC_OFFSET_RESERVED",
            "XRT_RC_FLAG_ATOMIC",
            "XRT_RC_FLAG_CYCLE_CANDIDATE",
            "XRT_RC_FLAG_STATIC",
            "XRT_RC_FLAG_PINNED",
            "XRT_KIND_GENERIC",
            "XRT_KIND_VALUE",
            "XRT_KIND_STRING",
            "XRT_KIND_LIST",
            "XRT_KIND_STRUCT",
            "XRT_KIND_CLOSURE",
            "XRT_KIND_TASK",
            "XRT_KIND_CHANNEL",
        ] {
            assert!(
                header.contains(&format!("#define {name} {}\n", header_define(name))),
                "generated header is missing {name}"
            );
        }
        assert!(header.contains("XK_DYN = 0"));
        assert!(header.contains("XK_PTR = 4"));
    }

    #[test]
    fn emitted_zig_constants_match_the_header() {
        let zig = emit_zig_constants(&TargetSpec::aarch64_linux());
        for name in [
            "XRT_VALUE_SIZE",
            "XRT_VALUE_PAYLOAD",
            "XRT_LIST_DATA",
            "XRT_LIST_LEN",
            "XRT_LIST_CAP",
            "XRT_LIST_KIND",
            "XRT_TYPED_SLOT",
            "XRT_RC_HEADER_SIZE",
            "XRT_RC_HEADER_ALIGN",
            "XRT_RC_OFFSET_RC",
            "XRT_RC_OFFSET_FLAGS",
            "XRT_RC_OFFSET_KIND",
            "XRT_RC_OFFSET_LEN",
            "XRT_RC_OFFSET_DROP",
            "XRT_RC_OFFSET_RESERVED",
        ] {
            assert!(
                zig.contains(&format!(
                    "pub const {name}: usize = {};",
                    header_define(name)
                )),
                "generated Zig is missing {name}"
            );
        }
        assert!(zig.contains("pub const XK_INT: i64 = 1;"));
        assert!(zig.contains("pub const XRT_RC_FLAG_ATOMIC: u32 = 1;"));
        assert!(zig.contains("pub const XRT_KIND_CLOSURE: u32 = 5;"));
    }

    #[test]
    fn emitted_zig_layout_helpers_use_abi_offsets() {
        for target in [TargetSpec::x86_64_linux(), TargetSpec::wasm32_wasi()] {
            let zig = emit_zig_layout_helpers(&target);
            assert!(
                zig.contains(&format!(
                    "@sizeOf(__XValueLayout) != {}",
                    header_define("XRT_VALUE_SIZE")
                )),
                "missing XValue size check for {target}"
            );
            assert!(
                zig.contains(&format!(
                    "@offsetOf(__XValueLayout, \"payload\") != {}",
                    header_define("XRT_VALUE_PAYLOAD")
                )),
                "missing payload offset check for {target}"
            );
            for name in [
                "XRT_LIST_DATA",
                "XRT_LIST_LEN",
                "XRT_LIST_CAP",
                "XRT_LIST_KIND",
            ] {
                assert!(
                    zig.contains(&format!("!= {}", header_define(name))),
                    "missing {name} offset check for {target}"
                );
            }
            assert!(zig.contains("@sizeOf(__XListLayout) !="));
            assert!(zig.contains(&format!(
                "const __x_tag_list: u32 = {};",
                RuntimeConstants::XVALUE_TAG_LIST
            )));
            for (name, value) in [
                ("__x_kind_int", RuntimeConstants::ELEM_KIND_INT),
                ("__x_kind_float", RuntimeConstants::ELEM_KIND_FLOAT),
                ("__x_kind_str", RuntimeConstants::ELEM_KIND_STR),
                ("__x_kind_ptr", RuntimeConstants::ELEM_KIND_PTR),
            ] {
                assert!(
                    zig.contains(&format!("const {name}: u8 = {value};")),
                    "missing {name} for {target}"
                );
            }
        }
    }

    #[test]
    fn wide_value_layout_matches_native_emitter() {
        // The native XIR emitter's constants (x-codegen-native) are
        // derived from this layout; pin the 64-bit shape here so the
        // offsets the machine code was written against cannot drift.
        let layout = WideValueLayout::for_pointer_width(64);
        assert_eq!(layout.size, 40);
        assert_eq!(layout.align, 8);
        assert_eq!(layout.tag, 0);
        assert_eq!(layout.int, 8);
        assert_eq!(layout.float, 16);
        assert_eq!(layout.bool, 24);
        assert_eq!(layout.string, 32);
        let tags = WideValueLayout::tags();
        assert_eq!(tags[0], ("TAG_INT", 0));
        assert_eq!(tags[3], ("TAG_STR", 3));
        assert_eq!(tags[8], ("TAG_PTR", 8));
        // 32-bit targets keep the fixed slots; only the string slot
        // shrinks, and the size stays rounded to 8-byte alignment.
        let layout32 = WideValueLayout::for_pointer_width(32);
        assert_eq!(layout32.string, 32);
        assert_eq!(layout32.size, 40);
    }

    #[test]
    fn collection_layout_matches_native_emitter() {
        // The native XIR emitter's collection helpers derive their
        // sizes/offsets from this layout; pin the shape and its
        // relation to the wide value here.
        let layout = CollectionLayout::native();
        let wide = WideValueLayout::for_pointer_width(64);
        assert_eq!(layout.list_header_size, 32);
        assert_eq!(layout.list_header_len, 0);
        assert_eq!(layout.list_header_cap, 8);
        assert_eq!(layout.list_header_data, 16);
        assert_eq!(layout.map_header_size, 24);
        assert_eq!(layout.map_header_len, 0);
        assert_eq!(layout.map_header_cap, 8);
        assert_eq!(layout.map_header_entries, 16);
        assert_eq!(layout.map_entry_size, 2 * wide.size);
        assert_eq!(layout.map_entry_key, 0);
        assert_eq!(layout.map_entry_val, wide.size);
        assert_eq!(layout.initial_capacity, 16);
        assert_eq!(layout.map_initial_capacity, 8);
        // Fresh list data allocation: initial_capacity elements.
        assert_eq!(layout.initial_capacity * wide.size, 640);
    }
}
