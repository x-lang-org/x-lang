//! Conversion between parser AST types and lossless `.xif` type trees.
//!
//! [`type_repr`] is total: every [`Type`] variant maps to a [`TypeRepr`]
//! without losing payloads. [`type_from_repr`] is its inverse and only fails
//! on values a validated `.xif` decoder cannot produce (an integer width that
//! is not 8/16/32/64/128, or a fixed-array length that does not fit the host
//! `usize`).
//!
//! Keeping both directions here — rather than inside `x-xif` — preserves the
//! dependency direction: `x-xif` stays independent of the parser AST, and
//! `x-driver` owns the mapping between compiler stages.

use x_parser::ast::{SignedWidth, Type, UnsignedWidth};
use x_xif::{CTypeRepr, TypeRepr};

/// Lowers an AST type into its lossless interface representation.
#[must_use]
pub fn type_repr(ty: &Type) -> TypeRepr {
    match ty {
        Type::Int => TypeRepr::Int,
        Type::UnsignedInt(width) => TypeRepr::UnsignedInt(width.map(unsigned_width_bits)),
        Type::IntSized(width) => TypeRepr::IntSized(width.map(signed_width_bits)),
        Type::Float => TypeRepr::Float,
        Type::Bool => TypeRepr::Bool,
        Type::String => TypeRepr::String,
        Type::Char => TypeRepr::Char,
        Type::Unit => TypeRepr::Unit,
        Type::Never => TypeRepr::Never,
        Type::Dynamic => TypeRepr::Dynamic,
        Type::Void => TypeRepr::Void,
        Type::Array(element) => TypeRepr::Array(Box::new(type_repr(element))),
        Type::FixedArray(element, length) => {
            TypeRepr::FixedArray(Box::new(type_repr(element)), *length as u64)
        }
        Type::Dictionary(key, value) => {
            TypeRepr::Dictionary(Box::new(type_repr(key)), Box::new(type_repr(value)))
        }
        Type::Record(name, fields) => TypeRepr::Record {
            name: name.clone(),
            fields: fields
                .iter()
                .map(|(field_name, field_type)| (field_name.clone(), type_repr(field_type)))
                .collect(),
        },
        Type::Union(name, variants) => TypeRepr::Union {
            name: name.clone(),
            variants: variants.iter().map(type_repr).collect(),
        },
        Type::Tuple(elements) => TypeRepr::Tuple(elements.iter().map(type_repr).collect()),
        Type::Function(parameters, return_type) => TypeRepr::Function {
            parameters: parameters
                .iter()
                .map(|parameter| type_repr(parameter))
                .collect(),
            return_type: Box::new(type_repr(return_type)),
        },
        Type::Async(value) => TypeRepr::Async(Box::new(type_repr(value))),
        Type::Reference(value) => TypeRepr::Reference(Box::new(type_repr(value))),
        Type::MutableReference(value) => TypeRepr::MutableReference(Box::new(type_repr(value))),
        Type::Pointer(value) => TypeRepr::Pointer(Box::new(type_repr(value))),
        Type::ConstPointer(value) => TypeRepr::ConstPointer(Box::new(type_repr(value))),
        Type::MutPointer(value) => TypeRepr::MutPointer(Box::new(type_repr(value))),
        Type::Wrapper(value) => TypeRepr::Wrapper(Box::new(type_repr(value))),
        Type::Generic(name) => TypeRepr::Generic(name.clone()),
        Type::TypeParam(name) => TypeRepr::TypeParam(name.clone()),
        Type::TypeConstructor(name, arguments) => TypeRepr::TypeConstructor {
            name: name.clone(),
            arguments: arguments.iter().map(type_repr).collect(),
        },
        Type::Var(name) => TypeRepr::Var(name.clone()),
        Type::CInt => TypeRepr::C(CTypeRepr::Int),
        Type::CUInt => TypeRepr::C(CTypeRepr::UInt),
        Type::CLong => TypeRepr::C(CTypeRepr::Long),
        Type::CULong => TypeRepr::C(CTypeRepr::ULong),
        Type::CLongLong => TypeRepr::C(CTypeRepr::LongLong),
        Type::CULongLong => TypeRepr::C(CTypeRepr::ULongLong),
        Type::CFloat => TypeRepr::C(CTypeRepr::Float),
        Type::CDouble => TypeRepr::C(CTypeRepr::Double),
        Type::CChar => TypeRepr::C(CTypeRepr::Char),
        Type::CSize => TypeRepr::C(CTypeRepr::Size),
        Type::CString => TypeRepr::C(CTypeRepr::String),
    }
}

/// Rebuilds an AST type from its interface representation.
///
/// # Errors
///
/// Returns a message when the representation cannot be expressed by the AST:
/// an integer width other than 8/16/32/64/128, or a fixed-array length larger
/// than the host `usize`. Decoders reject such widths before they reach here;
/// this guards hand-built values.
pub fn type_from_repr(ty: &TypeRepr) -> Result<Type, String> {
    Ok(match ty {
        TypeRepr::Int => Type::Int,
        TypeRepr::UnsignedInt(width) => {
            Type::UnsignedInt(width.map(unsigned_width_from_bits).transpose()?)
        }
        TypeRepr::IntSized(width) => Type::IntSized(width.map(signed_width_from_bits).transpose()?),
        TypeRepr::Float => Type::Float,
        TypeRepr::Bool => Type::Bool,
        TypeRepr::String => Type::String,
        TypeRepr::Char => Type::Char,
        TypeRepr::Unit => Type::Unit,
        TypeRepr::Never => Type::Never,
        TypeRepr::Dynamic => Type::Dynamic,
        TypeRepr::Void => Type::Void,
        TypeRepr::Array(element) => Type::Array(Box::new(type_from_repr(element)?)),
        TypeRepr::FixedArray(element, length) => Type::FixedArray(
            Box::new(type_from_repr(element)?),
            usize::try_from(*length)
                .map_err(|_| format!("fixed-array length {length} does not fit usize"))?,
        ),
        TypeRepr::Dictionary(key, value) => Type::Dictionary(
            Box::new(type_from_repr(key)?),
            Box::new(type_from_repr(value)?),
        ),
        TypeRepr::Record { name, fields } => Type::Record(
            name.clone(),
            fields
                .iter()
                .map(|(field_name, field_type)| {
                    Ok((field_name.clone(), Box::new(type_from_repr(field_type)?)))
                })
                .collect::<Result<Vec<_>, String>>()?,
        ),
        TypeRepr::Union { name, variants } => Type::Union(
            name.clone(),
            variants
                .iter()
                .map(type_from_repr)
                .collect::<Result<Vec<_>, String>>()?,
        ),
        TypeRepr::Tuple(elements) => Type::Tuple(
            elements
                .iter()
                .map(type_from_repr)
                .collect::<Result<Vec<_>, String>>()?,
        ),
        TypeRepr::Function {
            parameters,
            return_type,
        } => Type::Function(
            parameters
                .iter()
                .map(|parameter| Ok(Box::new(type_from_repr(parameter)?)))
                .collect::<Result<Vec<_>, String>>()?,
            Box::new(type_from_repr(return_type)?),
        ),
        TypeRepr::Async(value) => Type::Async(Box::new(type_from_repr(value)?)),
        TypeRepr::Reference(value) => Type::Reference(Box::new(type_from_repr(value)?)),
        TypeRepr::MutableReference(value) => {
            Type::MutableReference(Box::new(type_from_repr(value)?))
        }
        TypeRepr::Pointer(value) => Type::Pointer(Box::new(type_from_repr(value)?)),
        TypeRepr::ConstPointer(value) => Type::ConstPointer(Box::new(type_from_repr(value)?)),
        TypeRepr::MutPointer(value) => Type::MutPointer(Box::new(type_from_repr(value)?)),
        TypeRepr::Wrapper(value) => Type::Wrapper(Box::new(type_from_repr(value)?)),
        TypeRepr::Generic(name) => Type::Generic(name.clone()),
        TypeRepr::TypeParam(name) => Type::TypeParam(name.clone()),
        TypeRepr::TypeConstructor { name, arguments } => Type::TypeConstructor(
            name.clone(),
            arguments
                .iter()
                .map(type_from_repr)
                .collect::<Result<Vec<_>, String>>()?,
        ),
        TypeRepr::Var(name) => Type::Var(name.clone()),
        TypeRepr::C(c_type) => match c_type {
            CTypeRepr::Int => Type::CInt,
            CTypeRepr::UInt => Type::CUInt,
            CTypeRepr::Long => Type::CLong,
            CTypeRepr::ULong => Type::CULong,
            CTypeRepr::LongLong => Type::CLongLong,
            CTypeRepr::ULongLong => Type::CULongLong,
            CTypeRepr::Float => Type::CFloat,
            CTypeRepr::Double => Type::CDouble,
            CTypeRepr::Char => Type::CChar,
            CTypeRepr::Size => Type::CSize,
            CTypeRepr::String => Type::CString,
        },
    })
}

const fn unsigned_width_bits(width: UnsignedWidth) -> u8 {
    match width {
        UnsignedWidth::W8 => 8,
        UnsignedWidth::W16 => 16,
        UnsignedWidth::W32 => 32,
        UnsignedWidth::W64 => 64,
        UnsignedWidth::W128 => 128,
    }
}

const fn signed_width_bits(width: SignedWidth) -> u8 {
    match width {
        SignedWidth::W8 => 8,
        SignedWidth::W16 => 16,
        SignedWidth::W32 => 32,
        SignedWidth::W64 => 64,
        SignedWidth::W128 => 128,
    }
}

fn unsigned_width_from_bits(bits: u8) -> Result<UnsignedWidth, String> {
    match bits {
        8 => Ok(UnsignedWidth::W8),
        16 => Ok(UnsignedWidth::W16),
        32 => Ok(UnsignedWidth::W32),
        64 => Ok(UnsignedWidth::W64),
        128 => Ok(UnsignedWidth::W128),
        other => Err(format!("invalid unsigned integer width {other}")),
    }
}

fn signed_width_from_bits(bits: u8) -> Result<SignedWidth, String> {
    match bits {
        8 => Ok(SignedWidth::W8),
        16 => Ok(SignedWidth::W16),
        32 => Ok(SignedWidth::W32),
        64 => Ok(SignedWidth::W64),
        128 => Ok(SignedWidth::W128),
        other => Err(format!("invalid signed integer width {other}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn every_ast_type() -> Vec<Type> {
        vec![
            Type::Int,
            Type::UnsignedInt(None),
            Type::UnsignedInt(Some(UnsignedWidth::W8)),
            Type::UnsignedInt(Some(UnsignedWidth::W128)),
            Type::IntSized(None),
            Type::IntSized(Some(SignedWidth::W64)),
            Type::Float,
            Type::Bool,
            Type::String,
            Type::Char,
            Type::Unit,
            Type::Never,
            Type::Dynamic,
            Type::Array(Box::new(Type::Int)),
            Type::FixedArray(Box::new(Type::UnsignedInt(Some(UnsignedWidth::W16))), 4),
            Type::Dictionary(
                Box::new(Type::String),
                Box::new(Type::Array(Box::new(Type::Int))),
            ),
            Type::Record(
                "Point".to_string(),
                vec![
                    (
                        "x".to_string(),
                        Box::new(Type::IntSized(Some(SignedWidth::W32))),
                    ),
                    (
                        "y".to_string(),
                        Box::new(Type::IntSized(Some(SignedWidth::W32))),
                    ),
                ],
            ),
            Type::Union(
                "Option".to_string(),
                vec![Type::TypeParam("T".to_string()), Type::Unit],
            ),
            Type::Tuple(vec![Type::Int, Type::String, Type::Bool]),
            Type::Function(
                vec![
                    Box::new(Type::Reference(Box::new(Type::Int))),
                    Box::new(Type::MutableReference(Box::new(Type::String))),
                ],
                Box::new(Type::Async(Box::new(Type::Bool))),
            ),
            Type::Async(Box::new(Type::Int)),
            Type::Reference(Box::new(Type::Int)),
            Type::MutableReference(Box::new(Type::Int)),
            Type::Pointer(Box::new(Type::Char)),
            Type::ConstPointer(Box::new(Type::Char)),
            Type::MutPointer(Box::new(Type::Char)),
            Type::Void,
            Type::Wrapper(Box::new(Type::Float)),
            Type::Generic("List".to_string()),
            Type::TypeParam("T".to_string()),
            Type::TypeConstructor("Map".to_string(), vec![Type::String, Type::Int]),
            Type::Var("$1".to_string()),
            Type::CInt,
            Type::CUInt,
            Type::CLong,
            Type::CULong,
            Type::CLongLong,
            Type::CULongLong,
            Type::CFloat,
            Type::CDouble,
            Type::CChar,
            Type::CSize,
            Type::CString,
        ]
    }

    #[test]
    fn every_ast_type_roundtrips_through_its_repr() {
        for ty in every_ast_type() {
            let repr = type_repr(&ty);
            match type_from_repr(&repr) {
                Ok(decoded) => assert_eq!(decoded, ty, "AST type did not roundtrip: {repr:?}"),
                Err(error) => panic!("type_from_repr failed for {ty:?}: {error}"),
            }
        }
    }

    #[test]
    fn ast_types_roundtrip_through_xif_bytes() {
        for ty in every_ast_type() {
            let mut interface = x_xif::Interface::new("types");
            interface.push_function(x_xif::FunctionSig {
                name: "f".to_string(),
                visibility: x_xif::Visibility::Public,
                type_parameters: Vec::new(),
                parameters: vec![x_xif::Parameter {
                    name: "value".to_string(),
                    ty: Some(type_repr(&ty)),
                    mode: x_xif::ParamMode::Owned,
                }],
                return_type: Some(type_repr(&ty)),
                effects: Vec::new(),
            });
            let bytes = interface.encode().expect("encode");
            let decoded = x_xif::Interface::decode(&bytes).expect("decode");
            let parameter_type = decoded.functions[0].parameters[0]
                .ty
                .as_ref()
                .expect("parameter type");
            assert_eq!(
                type_from_repr(parameter_type).expect("convert back"),
                ty,
                "type did not survive the .xif roundtrip"
            );
        }
    }

    #[test]
    fn invalid_widths_are_rejected_by_reverse_conversion() {
        assert_eq!(
            type_from_repr(&TypeRepr::UnsignedInt(Some(7))),
            Err("invalid unsigned integer width 7".to_string())
        );
        assert_eq!(
            type_from_repr(&TypeRepr::IntSized(Some(0))),
            Err("invalid signed integer width 0".to_string())
        );
    }
}
