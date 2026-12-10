//! XIR types to `x-abi` types.
//!
//! `x-abi` is the single source of truth for layouts and calling conventions.
//! Backends legalize XIR by lowering every value type through [`abi_type`] and
//! then asking `x_abi::layout_of` for sizes and offsets; they must not carry
//! their own copies of these rules.
//!
//! The mapping is conservative:
//!
//! - `Int`/`Float` keep their width; unsupported widths are errors rather than
//!   silently rounded;
//! - pointers, functions, lists, and opaque runtime handles become
//!   [`AbiType::Pointer`];
//! - tuples and structs become named C-layout structs with positional field
//!   names (`0`, `1`, ...) because XIR struct types do not carry field names;
//! - `unit` is an empty struct (size 0, alignment 1).

use std::fmt;

use x_abi::{AbiType, Field};

use crate::context::Context;
use crate::id::TypeId;
use crate::types::Type;

/// A type that has no ABI representation.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum AbiLoweringError {
    /// The type id does not belong to the context.
    UnknownType { ty: TypeId },
    /// Integer widths other than 8/16/32/64 have no ABI type.
    UnsupportedIntegerWidth { width: u32 },
    /// Only IEEE-754 binary32/binary64 floats have an ABI type.
    UnsupportedFloatWidth { width: u32 },
}

impl fmt::Display for AbiLoweringError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::UnknownType { ty } => write!(f, "type {ty} is not interned in this context"),
            Self::UnsupportedIntegerWidth { width } => {
                write!(f, "integer width {width} has no ABI representation")
            }
            Self::UnsupportedFloatWidth { width } => {
                write!(f, "float width {width} has no ABI representation")
            }
        }
    }
}

impl std::error::Error for AbiLoweringError {}

/// Lowers an XIR type into its ABI representation.
///
/// # Errors
///
/// Returns [`AbiLoweringError`] for out-of-context ids and widths the ABI does
/// not define.
pub fn abi_type(context: &Context, ty: TypeId) -> Result<AbiType, AbiLoweringError> {
    let Some(declared) = context.types.get(ty) else {
        return Err(AbiLoweringError::UnknownType { ty });
    };
    match declared {
        Type::Unit => Ok(AbiType::struct_("unit", Vec::new())),
        Type::Bool => Ok(AbiType::Bool),
        Type::Int(width) => match width {
            8 => Ok(AbiType::I8),
            16 => Ok(AbiType::I16),
            32 => Ok(AbiType::I32),
            64 => Ok(AbiType::I64),
            width => Err(AbiLoweringError::UnsupportedIntegerWidth { width: *width }),
        },
        Type::Float(width) => match width {
            32 => Ok(AbiType::F32),
            64 => Ok(AbiType::F64),
            width => Err(AbiLoweringError::UnsupportedFloatWidth { width: *width }),
        },
        Type::Pointer(_) | Type::List(_) | Type::Opaque(_) | Type::Function { .. } => {
            Ok(AbiType::Pointer)
        }
        Type::Array(element, length) => {
            let element = abi_type(context, *element)?;
            Ok(AbiType::array(element, *length))
        }
        Type::Tuple(items) => Ok(AbiType::struct_(
            "tuple",
            positional_fields(context, items)?,
        )),
        Type::Struct { name, fields } => {
            let name = context.resolve(*name).unwrap_or("struct").to_string();
            Ok(AbiType::struct_(name, positional_fields(context, fields)?))
        }
    }
}

fn positional_fields(context: &Context, fields: &[TypeId]) -> Result<Vec<Field>, AbiLoweringError> {
    let mut lowered = Vec::with_capacity(fields.len());
    for (index, field) in fields.iter().enumerate() {
        lowered.push(Field::new(index.to_string(), abi_type(context, *field)?));
    }
    Ok(lowered)
}

#[cfg(test)]
mod tests {
    use super::*;
    use x_abi::layout_of;

    #[test]
    fn a_struct_gets_c_layout() {
        let mut context = Context::new();
        let int = context.types.intern(Type::Int(32));
        let boolean = context.types.intern(Type::Bool);
        let name = context.intern("Point");
        let point = context.types.intern(Type::Struct {
            name,
            fields: vec![int, boolean],
        });

        let lowered = abi_type(&context, point).expect("struct has an ABI type");
        let layout = layout_of(&lowered, &x_abi::TargetSpec::x86_64_linux());
        assert_eq!(layout.size, 8);
        assert_eq!(layout.align, 4);
        assert_eq!(layout.field_offset("0"), Some(0));
        assert_eq!(layout.field_offset("1"), Some(4));
    }

    #[test]
    fn pointers_and_handles_share_one_representation() {
        let mut context = Context::new();
        let int = context.types.intern(Type::Int(64));
        let pointer = context.types.intern(Type::Pointer(int));
        let list = context.types.intern(Type::List(int));
        let handle = context.intern("string");
        let opaque = context.types.intern(Type::Opaque(handle));

        for ty in [pointer, list, opaque] {
            assert_eq!(abi_type(&context, ty), Ok(AbiType::Pointer));
        }
    }

    #[test]
    fn arrays_keep_their_length() {
        let mut context = Context::new();
        let int = context.types.intern(Type::Int(64));
        let array = context.types.intern(Type::Array(int, 3));
        assert_eq!(
            abi_type(&context, array),
            Ok(AbiType::array(AbiType::I64, 3))
        );
    }

    #[test]
    fn unsupported_widths_are_errors() {
        let mut context = Context::new();
        let wide = context.types.intern(Type::Int(128));
        assert_eq!(
            abi_type(&context, wide),
            Err(AbiLoweringError::UnsupportedIntegerWidth { width: 128 })
        );
    }
}
