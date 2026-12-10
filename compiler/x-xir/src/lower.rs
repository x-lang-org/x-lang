//! Lowering from legacy SSA MIR to XIR.
//!
//! The lowering is structural: every [`SsaFunction`] becomes an `x.core.func`
//! operation with one region, SSA phis become block arguments (the XIR phi
//! representation), and instructions become `x.core`/`x.mir`/`x.rc`
//! operations. Constants and global references are materialized as values with
//! `x.core.const`/`x.core.global` so every XIR operand is an SSA value.
//!
//! Legacy MIR still carries `MirType::Unknown` and does not type call
//! arguments. Unknown types become `opaque unknown`, and a constant without a
//! surrounding type hint gets a type derived from its literal kind. This is a
//! compatibility lowering, not a substitute for the typed FIR: later MIR 2.0
//! work shrinks the set of unknown types to zero.

use std::collections::HashMap;
use std::fmt;

use x_mir::{
    lower_mir_to_ssa, MirBinOp, MirConstant, MirFunction, MirGlobal, MirModule, MirStruct, MirType,
    MirUnOp, SsaBlock, SsaBlockId, SsaError, SsaFunction, SsaInstruction, SsaModule, SsaOperand,
    SsaTerminator, SsaValueId,
};

use crate::attr::AttrValue;
use crate::context::Context;
use crate::dialect::{DIALECT_CORE, DIALECT_MIR, DIALECT_RC};
use crate::id::{BlockId, LocationId, TypeId, ValueId};
use crate::ir::{Block, Module, Operation, Region, Successor};
use crate::types::Type;

/// MIR-to-XIR lowering failure.
#[derive(Debug)]
pub enum LoweringError {
    /// SSA construction rejected the MIR module.
    Ssa(SsaError),
    /// A function has no blocks.
    EmptyFunction { function: String },
    /// A block's declared id differs from its position.
    BlockIdMismatch {
        function: String,
        index: usize,
        id: usize,
    },
    /// A terminator targets a block outside the function.
    UnknownBlock { function: String, block: usize },
    /// A referenced SSA value id is out of range.
    UnknownValue { function: String, value: SsaValueId },
    /// The entry block has predecessors, so its parameters cannot be SSA args.
    EntryBlockHasPredecessors { function: String },
    /// The entry block has phis (parameters are the entry block arguments).
    EntryBlockPhi { function: String },
    /// A phi has no incoming value for one predecessor edge.
    MissingPhiIncoming {
        function: String,
        block: usize,
        predecessor: usize,
    },
    /// A block already had a terminator while being built.
    BlockHasTerminator { function: String, block: usize },
    /// A switch case constant is not representable as an integer label.
    UnsupportedSwitchCase { function: String },
    /// SSA functions and MIR functions are not in the same order.
    FunctionOrderMismatch { expected: String, actual: String },
    /// A non-extern MIR function has no SSA counterpart.
    MissingSsaFunction { function: String },
    /// An SSA function has no MIR counterpart.
    UnconsumedSsaFunction { function: String },
}

impl fmt::Display for LoweringError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Ssa(error) => write!(f, "{error}"),
            Self::EmptyFunction { function } => {
                write!(f, "function `{function}` has no basic blocks")
            }
            Self::BlockIdMismatch {
                function,
                index,
                id,
            } => write!(
                f,
                "function `{function}` block {index} declares id {id}"
            ),
            Self::UnknownBlock { function, block } => {
                write!(f, "function `{function}` references unknown block {block}")
            }
            Self::UnknownValue { function, value } => {
                write!(f, "function `{function}` references unknown SSA value {value}")
            }
            Self::EntryBlockHasPredecessors { function } => write!(
                f,
                "function `{function}` entry block has predecessors; loop entry must be split first"
            ),
            Self::EntryBlockPhi { function } => write!(
                f,
                "function `{function}` entry block has phis; parameters must be the only entry arguments"
            ),
            Self::MissingPhiIncoming {
                function,
                block,
                predecessor,
            } => write!(
                f,
                "function `{function}` block {block} phi has no value from predecessor {predecessor}"
            ),
            Self::BlockHasTerminator { function, block } => {
                write!(f, "function `{function}` block {block} is already terminated")
            }
            Self::UnsupportedSwitchCase { function } => write!(
                f,
                "function `{function}` switch case is not an integer, bool, or char constant"
            ),
            Self::FunctionOrderMismatch { expected, actual } => write!(
                f,
                "SSA function `{actual}` does not match expected MIR function `{expected}`"
            ),
            Self::MissingSsaFunction { function } => {
                write!(f, "non-extern function `{function}` has no SSA form")
            }
            Self::UnconsumedSsaFunction { function } => {
                write!(f, "SSA function `{function}` has no MIR counterpart")
            }
        }
    }
}

impl std::error::Error for LoweringError {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            Self::Ssa(error) => Some(error),
            _ => None,
        }
    }
}

impl From<SsaError> for LoweringError {
    fn from(error: SsaError) -> Self {
        Self::Ssa(error)
    }
}

/// Lowers a complete MIR module through SSA construction into XIR.
///
/// Extern functions become `x.core.func` operations with an `extern` attribute
/// and no body; globals and struct declarations follow the functions.
///
/// # Errors
///
/// Returns [`LoweringError`] when SSA construction fails or the CFG cannot be
/// represented as block-argument SSA (for example an entry block with
/// predecessors).
pub fn lower_mir_module(
    context: &mut Context,
    module: &MirModule,
) -> Result<Module, LoweringError> {
    let ssa = lower_mir_to_ssa(module)?;
    lower_mir_module_with_ssa(context, module, &ssa)
}

/// Lowers a MIR module using an already-built (for example Perceus-inserted)
/// SSA module.
///
/// The SSA functions must correspond, in order, to the non-extern functions of
/// `module`. Globals and struct declarations are taken from `module`.
///
/// # Errors
///
/// Returns [`LoweringError`] when the SSA module does not match `module` or a
/// function cannot be represented as block arguments.
pub fn lower_mir_module_with_ssa(
    context: &mut Context,
    module: &MirModule,
    ssa: &SsaModule,
) -> Result<Module, LoweringError> {
    let signatures = mir_signatures(module);
    let mut output = Module::new();
    let mut ssa_index = 0usize;

    for function in &module.functions {
        if function.is_extern {
            output.add(lower_extern_function(context, function));
            continue;
        }
        let lowered =
            ssa.functions
                .get(ssa_index)
                .ok_or_else(|| LoweringError::MissingSsaFunction {
                    function: function.name.clone(),
                })?;
        if lowered.name != function.name {
            return Err(LoweringError::FunctionOrderMismatch {
                expected: function.name.clone(),
                actual: lowered.name.clone(),
            });
        }
        output.add(lower_ssa_function_with(context, lowered, &signatures)?);
        ssa_index += 1;
    }
    if let Some(unused) = ssa.functions.get(ssa_index) {
        return Err(LoweringError::UnconsumedSsaFunction {
            function: unused.name.clone(),
        });
    }

    for global in &module.globals {
        output.add(lower_global(context, global));
    }
    for structure in &module.structs {
        output.add(lower_struct(context, structure));
    }
    Ok(output)
}

/// Lowers every function of an existing SSA module into XIR.
///
/// # Errors
///
/// Returns [`LoweringError`] when a function cannot be represented as block
/// arguments.
pub fn lower_ssa_module(
    context: &mut Context,
    module: &SsaModule,
) -> Result<Module, LoweringError> {
    let signatures = ssa_signatures(module);
    let mut output = Module::new();
    for function in &module.functions {
        output.add(lower_ssa_function_with(context, function, &signatures)?);
    }
    Ok(output)
}

/// Lowers one SSA function into an `x.core.func` operation.
///
/// # Errors
///
/// Returns [`LoweringError`] when the CFG cannot be represented as block
/// arguments.
pub fn lower_ssa_function(
    context: &mut Context,
    function: &SsaFunction,
) -> Result<Operation, LoweringError> {
    lower_ssa_function_with(context, function, &HashMap::new())
}

fn mir_signatures(module: &MirModule) -> HashMap<String, Vec<MirType>> {
    module
        .functions
        .iter()
        .map(|function| {
            (
                function.name.clone(),
                function
                    .parameters
                    .iter()
                    .map(|parameter| parameter.ty.clone())
                    .collect(),
            )
        })
        .collect()
}

fn ssa_signatures(module: &SsaModule) -> HashMap<String, Vec<MirType>> {
    module
        .functions
        .iter()
        .map(|function| (function.name.clone(), function.parameter_types.clone()))
        .collect()
}

fn lower_ssa_function_with(
    context: &mut Context,
    function: &SsaFunction,
    signatures: &HashMap<String, Vec<MirType>>,
) -> Result<Operation, LoweringError> {
    let function_type = {
        let params = function
            .parameter_types
            .iter()
            .map(|ty| lower_type(context, ty))
            .collect();
        let result = lower_type(context, &function.return_type);
        context.types.intern(Type::Function { params, result })
    };

    let mut value_map = Vec::with_capacity(function.values.len());
    let mut type_map = Vec::with_capacity(function.values.len());
    for value in &function.values {
        let ty = lower_type(context, &value.ty);
        type_map.push(ty);
        value_map.push(context.alloc_value(ty));
    }

    let entry = function
        .blocks
        .first()
        .ok_or_else(|| LoweringError::EmptyFunction {
            function: function.name.clone(),
        })?;
    if !entry.predecessors.is_empty() {
        return Err(LoweringError::EntryBlockHasPredecessors {
            function: function.name.clone(),
        });
    }
    if !entry.phis.is_empty() {
        return Err(LoweringError::EntryBlockPhi {
            function: function.name.clone(),
        });
    }

    let mut region = Region::new();
    for (index, ssa_block) in function.blocks.iter().enumerate() {
        if ssa_block.id != index {
            return Err(LoweringError::BlockIdMismatch {
                function: function.name.clone(),
                index,
                id: ssa_block.id,
            });
        }
        let mut args = Vec::new();
        if index == 0 {
            for &value in &function.parameters {
                args.push(mapped_value(&value_map, &function.name, value)?);
            }
        } else {
            for phi in &ssa_block.phis {
                args.push(mapped_value(&value_map, &function.name, phi.dest)?);
            }
        }

        let mut block = Block::new(args);
        let mut lowerer = Lowerer {
            context,
            function,
            value_map: &value_map,
            type_map: &type_map,
            signatures,
        };
        for instruction in &ssa_block.instructions {
            lowerer.lower_instruction(instruction, &mut block)?;
        }
        let mut prefix = Vec::new();
        let terminator = lowerer.lower_terminator(ssa_block, &mut prefix)?;
        for op in prefix {
            let _ = block.push(op);
        }
        if !block.terminate(terminator) {
            return Err(LoweringError::BlockHasTerminator {
                function: function.name.clone(),
                block: index,
            });
        }
        region.push(block);
    }

    let mut op = Operation::new(context.op_name(DIALECT_CORE, "func"), LocationId::default());
    let sym_key = context.intern("sym");
    let sym = context.intern(&function.name);
    op.attrs.set(sym_key, AttrValue::Symbol(sym));
    let type_key = context.intern("type");
    op.attrs.set(type_key, AttrValue::Type(function_type));
    op.regions.push(region);
    Ok(op)
}

fn lower_extern_function(context: &mut Context, function: &MirFunction) -> Operation {
    let params = function
        .parameters
        .iter()
        .map(|parameter| lower_type(context, &parameter.ty))
        .collect();
    let result = lower_type(context, &function.return_type);
    let function_type = context.types.intern(Type::Function { params, result });

    let mut op = Operation::new(context.op_name(DIALECT_CORE, "func"), LocationId::default());
    let sym_key = context.intern("sym");
    let sym = context.intern(&function.name);
    op.attrs.set(sym_key, AttrValue::Symbol(sym));
    let type_key = context.intern("type");
    op.attrs.set(type_key, AttrValue::Type(function_type));
    let extern_key = context.intern("extern");
    op.attrs.set(extern_key, AttrValue::Bool(true));
    op
}

fn lower_global(context: &mut Context, global: &MirGlobal) -> Operation {
    let ty = lower_type(context, &global.ty);
    let mut op = Operation::new(
        context.op_name(DIALECT_CORE, "global"),
        LocationId::default(),
    );
    let name_key = context.intern("name");
    let name = context.intern(&global.name);
    op.attrs.set(name_key, AttrValue::Symbol(name));
    let type_key = context.intern("type");
    op.attrs.set(type_key, AttrValue::Type(ty));
    let mutable_key = context.intern("mutable");
    op.attrs.set(mutable_key, AttrValue::Bool(global.mutable));
    if let Some(abi) = &global.extern_abi {
        let abi_key = context.intern("extern_abi");
        op.attrs.set(abi_key, AttrValue::String(abi.clone()));
    }
    if let Some(initializer) = &global.initializer {
        let init_key = context.intern("init");
        op.attrs.set(init_key, constant_attr(initializer));
    }
    op
}

fn lower_struct(context: &mut Context, structure: &MirStruct) -> Operation {
    let fields = structure
        .fields
        .iter()
        .map(|(_, ty)| lower_type(context, ty))
        .collect();
    let fields_type = context.types.intern(Type::Tuple(fields));
    let names: Vec<String> = structure
        .fields
        .iter()
        .map(|(name, _)| name.clone())
        .collect();

    let mut op = Operation::new(
        context.op_name(DIALECT_CORE, "struct"),
        LocationId::default(),
    );
    let name_key = context.intern("name");
    let name = context.intern(&structure.name);
    op.attrs.set(name_key, AttrValue::Symbol(name));
    let fields_key = context.intern("fields");
    op.attrs.set(fields_key, AttrValue::Type(fields_type));
    let names_key = context.intern("field_names");
    op.attrs.set(names_key, AttrValue::StringArray(names));
    if !structure.variants.is_empty() {
        let variants_key = context.intern("variants");
        op.attrs.set(
            variants_key,
            AttrValue::StringArray(structure.variants.clone()),
        );
    }
    op
}

fn lower_type(context: &mut Context, ty: &MirType) -> TypeId {
    match ty {
        MirType::Int(width) => context.types.intern(Type::Int(*width)),
        MirType::Float(width) => context.types.intern(Type::Float(*width)),
        MirType::Bool => context.types.intern(Type::Bool),
        MirType::Unit => context.types.intern(Type::Unit),
        MirType::String => opaque_type(context, "string"),
        MirType::Char => context.types.intern(Type::Int(32)),
        MirType::Pointer(inner) => {
            let inner = lower_type(context, inner);
            context.types.intern(Type::Pointer(inner))
        }
        MirType::Array(element, length) => {
            let element = lower_type(context, element);
            context.types.intern(Type::Array(element, *length))
        }
        MirType::List(element) => {
            let element = lower_type(context, element);
            context.types.intern(Type::List(element))
        }
        MirType::Struct(name, fields) => {
            let name = context.intern(name);
            let fields = fields
                .iter()
                .map(|field| lower_type(context, field))
                .collect();
            context.types.intern(Type::Struct { name, fields })
        }
        MirType::Function(params, result) => {
            let params = params
                .iter()
                .map(|param| lower_type(context, param))
                .collect();
            let result = lower_type(context, result);
            context.types.intern(Type::Function { params, result })
        }
        MirType::Unknown => opaque_type(context, "unknown"),
    }
}

fn opaque_type(context: &mut Context, name: &str) -> TypeId {
    let name = context.intern(name);
    context.types.intern(Type::Opaque(name))
}

fn mapped_value(
    value_map: &[ValueId],
    function: &str,
    value: SsaValueId,
) -> Result<ValueId, LoweringError> {
    value_map
        .get(value)
        .copied()
        .ok_or_else(|| LoweringError::UnknownValue {
            function: function.to_string(),
            value,
        })
}

struct Lowerer<'a> {
    context: &'a mut Context,
    function: &'a SsaFunction,
    value_map: &'a [ValueId],
    type_map: &'a [TypeId],
    signatures: &'a HashMap<String, Vec<MirType>>,
}

impl Lowerer<'_> {
    fn core_op(&mut self, name: &str) -> Operation {
        Operation::new(
            self.context.op_name(DIALECT_CORE, name),
            LocationId::default(),
        )
    }

    fn mir_op(&mut self, name: &str) -> Operation {
        Operation::new(
            self.context.op_name(DIALECT_MIR, name),
            LocationId::default(),
        )
    }

    fn value(&self, value: SsaValueId) -> Result<ValueId, LoweringError> {
        mapped_value(self.value_map, &self.function.name, value)
    }

    fn destination_type(&self, value: SsaValueId) -> Result<TypeId, LoweringError> {
        self.type_map
            .get(value)
            .copied()
            .ok_or_else(|| LoweringError::UnknownValue {
                function: self.function.name.clone(),
                value,
            })
    }

    fn type_of_operand(&self, operand: &SsaOperand) -> Option<TypeId> {
        match operand {
            SsaOperand::Value(value) => self.type_map.get(*value).copied(),
            SsaOperand::Constant(_) | SsaOperand::Global(_) => None,
        }
    }

    fn operand(
        &mut self,
        operand: &SsaOperand,
        hint: Option<TypeId>,
        prefix: &mut Vec<Operation>,
    ) -> Result<ValueId, LoweringError> {
        match operand {
            SsaOperand::Value(value) => self.value(*value),
            SsaOperand::Constant(constant) => {
                let ty = hint.unwrap_or_else(|| self.default_constant_type(constant));
                let result = self.context.alloc_value(ty);
                let mut op = self.core_op("const");
                let value_key = self.context.intern("value");
                op.attrs.set(value_key, constant_attr(constant));
                op.results.push(result);
                prefix.push(op);
                Ok(result)
            }
            SsaOperand::Global(name) => {
                let ty = hint.unwrap_or_else(|| opaque_type(self.context, "global"));
                let result = self.context.alloc_value(ty);
                let mut op = self.core_op("global");
                let name_key = self.context.intern("name");
                let symbol = self.context.intern(name);
                op.attrs.set(name_key, AttrValue::Symbol(symbol));
                op.results.push(result);
                prefix.push(op);
                Ok(result)
            }
        }
    }

    fn default_constant_type(&mut self, constant: &MirConstant) -> TypeId {
        match constant {
            MirConstant::Int(_) => self.context.types.intern(Type::Int(64)),
            MirConstant::Float(_) => self.context.types.intern(Type::Float(64)),
            MirConstant::Bool(_) => self.context.types.intern(Type::Bool),
            MirConstant::String(_) => opaque_type(self.context, "string"),
            MirConstant::Char(_) => self.context.types.intern(Type::Int(32)),
            MirConstant::Null => opaque_type(self.context, "null"),
            MirConstant::Unit => self.context.types.intern(Type::Unit),
        }
    }

    fn bool_type(&mut self) -> TypeId {
        self.context.types.intern(Type::Bool)
    }

    fn mir_type(&mut self, ty: &MirType) -> TypeId {
        lower_type(self.context, ty)
    }

    fn lower_instruction(
        &mut self,
        instruction: &SsaInstruction,
        block: &mut Block,
    ) -> Result<(), LoweringError> {
        let mut prefix = Vec::new();
        let main = match instruction {
            SsaInstruction::Assign { dest, value } => {
                let dest_ty = self.destination_type(*dest)?;
                let source = self.operand(value, Some(dest_ty), &mut prefix)?;
                let mut op = self.core_op("assign");
                op.operands.push(source);
                op.results.push(self.value(*dest)?);
                op
            }
            SsaInstruction::BinaryOp {
                dest,
                op,
                left,
                right,
            } => {
                let dest_ty = self.destination_type(*dest)?;
                let left_hint = self.binary_operand_hint(*op, dest_ty, right);
                let right_hint = self.binary_operand_hint(*op, dest_ty, left);
                let left_value = self.operand(left, left_hint, &mut prefix)?;
                let right_value = self.operand(right, right_hint, &mut prefix)?;
                let (name, predicate) = binary_op_parts(*op);
                let mut main = self.core_op(name);
                if let Some(predicate) = predicate {
                    let key = self.context.intern("predicate");
                    let predicate = self.context.intern(predicate);
                    main.attrs.set(key, AttrValue::Symbol(predicate));
                }
                main.operands.push(left_value);
                main.operands.push(right_value);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::UnaryOp { dest, op, operand } => {
                let dest_ty = self.destination_type(*dest)?;
                let value = self.operand(operand, Some(dest_ty), &mut prefix)?;
                let mut main = self.core_op(unary_op_name(*op));
                main.operands.push(value);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::Call { dest, func, args } => {
                let mut main = self.core_op("call");
                let mut arg_hints: Vec<Option<TypeId>> = Vec::new();
                if let SsaOperand::Global(name) = func {
                    let key = self.context.intern("callee");
                    let symbol = self.context.intern(name);
                    main.attrs.set(key, AttrValue::Symbol(symbol));
                    if let Some(types) = self.signatures.get(name) {
                        arg_hints = types
                            .iter()
                            .map(|ty| Some(lower_type(self.context, ty)))
                            .collect();
                    }
                } else {
                    if let Some(Type::Function { params, .. }) = self
                        .type_of_operand(func)
                        .and_then(|ty| self.context.types.get(ty).cloned())
                    {
                        arg_hints = params.into_iter().map(Some).collect();
                    }
                    let callee = self.operand(func, None, &mut prefix)?;
                    main.operands.push(callee);
                }
                for (index, argument) in args.iter().enumerate() {
                    let hint = arg_hints.get(index).copied().flatten();
                    let value = self.operand(argument, hint, &mut prefix)?;
                    main.operands.push(value);
                }
                if let Some(dest) = dest {
                    main.results.push(self.value(*dest)?);
                }
                main
            }
            SsaInstruction::FieldAccess {
                dest,
                object,
                field,
            } => {
                let object_value = self.operand(object, None, &mut prefix)?;
                let mut main = self.core_op("field");
                let key = self.context.intern("field");
                let field = self.context.intern(field);
                main.attrs.set(key, AttrValue::Symbol(field));
                main.operands.push(object_value);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::SetField {
                object,
                field,
                value,
            } => {
                let object_value = self.operand(object, None, &mut prefix)?;
                let field_value = self.operand(value, None, &mut prefix)?;
                let mut main = self.core_op("set_field");
                let key = self.context.intern("field");
                let field = self.context.intern(field);
                main.attrs.set(key, AttrValue::Symbol(field));
                main.operands.push(object_value);
                main.operands.push(field_value);
                main
            }
            SsaInstruction::ArrayAccess { dest, array, index } => {
                let array_value = self.operand(array, None, &mut prefix)?;
                let index_value = self.operand(index, None, &mut prefix)?;
                let mut main = self.core_op("index");
                main.operands.push(array_value);
                main.operands.push(index_value);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::ArrayStore {
                array,
                index,
                value,
            } => {
                let array_value = self.operand(array, None, &mut prefix)?;
                let index_value = self.operand(index, None, &mut prefix)?;
                let value = self.operand(value, None, &mut prefix)?;
                let mut main = self.core_op("set_index");
                main.operands.push(array_value);
                main.operands.push(index_value);
                main.operands.push(value);
                main
            }
            SsaInstruction::InitArray { dest, elem, elems } => {
                let elem_ty = self.mir_type(elem);
                let mut main = self.core_op("aggregate");
                let kind_key = self.context.intern("kind");
                let kind = self.context.intern("array");
                main.attrs.set(kind_key, AttrValue::Symbol(kind));
                let elem_key = self.context.intern("elem");
                main.attrs.set(elem_key, AttrValue::Type(elem_ty));
                for element in elems {
                    let value = self.operand(element, Some(elem_ty), &mut prefix)?;
                    main.operands.push(value);
                }
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::ArrayBinOp { dest, op, lhs, rhs } => {
                let left_hint = self.type_of_operand(rhs);
                let right_hint = self.type_of_operand(lhs);
                let left_value = self.operand(lhs, left_hint, &mut prefix)?;
                let right_value = self.operand(rhs, right_hint, &mut prefix)?;
                let mut main = self.core_op("array_binop");
                let key = self.context.intern("op");
                let name = self.context.intern(binary_op_parts(*op).0);
                main.attrs.set(key, AttrValue::Symbol(name));
                main.operands.push(left_value);
                main.operands.push(right_value);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::Alloc { dest, ty, size } => {
                let mut main = Operation::new(
                    self.context.op_name(DIALECT_RC, "alloc"),
                    LocationId::default(),
                );
                let type_key = self.context.intern("type");
                let payload = self.mir_type(ty);
                main.attrs.set(type_key, AttrValue::Type(payload));
                let size_key = self.context.intern("size");
                let size = i64::try_from(*size).unwrap_or(i64::MAX);
                main.attrs.set(size_key, AttrValue::Integer(size));
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::Load { dest, ptr } => {
                let pointer = self.operand(ptr, None, &mut prefix)?;
                let mut main = self.core_op("load");
                main.operands.push(pointer);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::Store { ptr, value } => {
                let pointer = self.operand(ptr, None, &mut prefix)?;
                let value = self.operand(value, None, &mut prefix)?;
                let mut main = self.core_op("store");
                main.operands.push(pointer);
                main.operands.push(value);
                main
            }
            SsaInstruction::Cast { dest, value, ty } => {
                let target = self.mir_type(ty);
                let source = self.operand(value, None, &mut prefix)?;
                let mut main = self.core_op("cast");
                let key = self.context.intern("to");
                main.attrs.set(key, AttrValue::Type(target));
                main.operands.push(source);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::Dup { dest, src } => {
                let source = self.operand(src, None, &mut prefix)?;
                let mut main = self.mir_op("dup");
                main.operands.push(source);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::Drop { value } => {
                let value = self.operand(value, None, &mut prefix)?;
                let mut main = self.mir_op("drop");
                main.operands.push(value);
                main
            }
            SsaInstruction::Reuse {
                dest,
                src,
                ty,
                size,
            } => {
                let source = self.operand(src, None, &mut prefix)?;
                let mut main = self.mir_op("reuse");
                let type_key = self.context.intern("type");
                let payload = self.mir_type(ty);
                main.attrs.set(type_key, AttrValue::Type(payload));
                let size_key = self.context.intern("size");
                let size = i64::try_from(*size).unwrap_or(i64::MAX);
                main.attrs.set(size_key, AttrValue::Integer(size));
                main.operands.push(source);
                main.results.push(self.value(*dest)?);
                main
            }
            SsaInstruction::WhenGuard {
                dest,
                condition,
                body,
            } => {
                let hint = self.bool_type();
                let condition = self.operand(condition, Some(hint), &mut prefix)?;
                let body = self.operand(body, None, &mut prefix)?;
                let mut main = self.core_op("when_guard");
                main.operands.push(condition);
                main.operands.push(body);
                main.results.push(self.value(*dest)?);
                main
            }
        };

        for op in prefix {
            let _ = block.push(op);
        }
        let _ = block.push(main);
        Ok(())
    }

    fn binary_operand_hint(
        &self,
        op: MirBinOp,
        destination: TypeId,
        other: &SsaOperand,
    ) -> Option<TypeId> {
        if let Some(ty) = self.type_of_operand(other) {
            return Some(ty);
        }
        if matches!(
            op,
            MirBinOp::Eq | MirBinOp::Ne | MirBinOp::Lt | MirBinOp::Le | MirBinOp::Gt | MirBinOp::Ge
        ) {
            None
        } else {
            Some(destination)
        }
    }

    fn lower_terminator(
        &mut self,
        ssa_block: &SsaBlock,
        prefix: &mut Vec<Operation>,
    ) -> Result<Operation, LoweringError> {
        let from = ssa_block.id;
        match &ssa_block.terminator {
            SsaTerminator::Branch { target } => {
                let mut op = self.core_op("br");
                op.successors.push(self.edge(from, *target)?);
                Ok(op)
            }
            SsaTerminator::CondBranch {
                cond,
                then_block,
                else_block,
            } => {
                let hint = self.bool_type();
                let condition = self.operand(cond, Some(hint), prefix)?;
                let mut op = self.core_op("cond_br");
                op.operands.push(condition);
                op.successors.push(self.edge(from, *then_block)?);
                op.successors.push(self.edge(from, *else_block)?);
                Ok(op)
            }
            SsaTerminator::Return { value } => {
                let mut op = self.core_op("ret");
                if let Some(value) = value {
                    let hint = lower_type(self.context, &self.function.return_type);
                    let lowered = self.operand(value, Some(hint), prefix)?;
                    op.operands.push(lowered);
                }
                Ok(op)
            }
            SsaTerminator::Unreachable => Ok(self.core_op("unreachable")),
            SsaTerminator::Switch {
                value,
                cases,
                default,
            } => {
                let scrutinee = self.operand(value, None, prefix)?;
                let mut op = self.core_op("switch");
                op.operands.push(scrutinee);
                let mut labels = Vec::with_capacity(cases.len());
                for (constant, target) in cases {
                    labels.push(self.switch_case(constant)?);
                    op.successors.push(self.edge(from, *target)?);
                }
                op.successors.push(self.edge(from, *default)?);
                let key = self.context.intern("cases");
                op.attrs.set(key, AttrValue::IntegerArray(labels));
                Ok(op)
            }
        }
    }

    fn switch_case(&self, constant: &MirConstant) -> Result<i64, LoweringError> {
        match constant {
            MirConstant::Int(value) => Ok(*value),
            MirConstant::Bool(value) => Ok(i64::from(*value)),
            MirConstant::Char(value) => Ok(i64::from(u32::from(*value))),
            _ => Err(LoweringError::UnsupportedSwitchCase {
                function: self.function.name.clone(),
            }),
        }
    }

    fn edge(&self, from: usize, target: SsaBlockId) -> Result<Successor, LoweringError> {
        if target == 0 {
            return Err(LoweringError::EntryBlockHasPredecessors {
                function: self.function.name.clone(),
            });
        }
        let target_block =
            self.function
                .blocks
                .get(target)
                .ok_or_else(|| LoweringError::UnknownBlock {
                    function: self.function.name.clone(),
                    block: target,
                })?;
        let mut args = Vec::with_capacity(target_block.phis.len());
        for phi in &target_block.phis {
            let incoming = phi
                .incoming
                .iter()
                .find(|(predecessor, _)| *predecessor == from)
                .map(|(_, value)| *value)
                .ok_or_else(|| LoweringError::MissingPhiIncoming {
                    function: self.function.name.clone(),
                    block: target,
                    predecessor: from,
                })?;
            args.push(self.value(incoming)?);
        }
        let block = BlockId::new(u32::try_from(target).unwrap_or(u32::MAX));
        Ok(Successor::with_args(block, args))
    }
}

fn binary_op_parts(op: MirBinOp) -> (&'static str, Option<&'static str>) {
    match op {
        MirBinOp::Add => ("add", None),
        MirBinOp::Sub => ("sub", None),
        MirBinOp::Mul => ("mul", None),
        MirBinOp::Div => ("div", None),
        MirBinOp::Mod => ("rem", None),
        MirBinOp::Eq => ("cmp", Some("eq")),
        MirBinOp::Ne => ("cmp", Some("ne")),
        MirBinOp::Lt => ("cmp", Some("lt")),
        MirBinOp::Le => ("cmp", Some("le")),
        MirBinOp::Gt => ("cmp", Some("gt")),
        MirBinOp::Ge => ("cmp", Some("ge")),
        MirBinOp::And => ("and", None),
        MirBinOp::Or => ("or", None),
        MirBinOp::BitAnd => ("bitand", None),
        MirBinOp::BitOr => ("bitor", None),
        MirBinOp::BitXor => ("xor", None),
        MirBinOp::Shl => ("shl", None),
        MirBinOp::Shr => ("shr", None),
    }
}

fn unary_op_name(op: MirUnOp) -> &'static str {
    match op {
        MirUnOp::Neg => "neg",
        MirUnOp::Not => "not",
        MirUnOp::BitNot => "bitnot",
        MirUnOp::Reference => "ref",
        MirUnOp::MutableReference => "ref_mut",
    }
}

fn constant_attr(constant: &MirConstant) -> AttrValue {
    match constant {
        MirConstant::Int(value) => AttrValue::Integer(*value),
        MirConstant::Float(value) => AttrValue::Float(*value),
        MirConstant::Bool(value) => AttrValue::Bool(*value),
        MirConstant::String(value) => AttrValue::String(value.clone()),
        MirConstant::Char(value) => AttrValue::Integer(i64::from(u32::from(*value))),
        MirConstant::Null => AttrValue::Null,
        MirConstant::Unit => AttrValue::Unit,
    }
}
