//! XIR executor: the first backend that consumes XIR directly.
//!
//! This is a correctness reference, not a production backend: it executes the
//! structured form ([`crate::structured`]) of `x.core` modules so tests and
//! the conformance suite can run XIR without a native toolchain. The
//! supported subset is the integer/boolean/string core that SSA lowering
//! emits for scalar code:
//!
//! - ops: `const`, `assign`, `add`/`sub`/`mul`/`div`/`rem`, `cmp`,
//!   `and`/`or`/`bitand`/`bitor`/`xor`/`shl`/`shr`, `neg`/`not`/`bitnot`,
//!   direct `call` (plus the `x_from_str`/`x_print`/`puts` conversions that
//!   print lowering emits); `x.mir.drop` is a no-op and `x.mir.dup` a copy.
//!   Dynamic lists/maps and `__index__` follow the C runtime's defaults
//!   (out-of-range reads yield 0 / "" / unit rather than trapping).
//!   Heap aggregates (`x.rc.alloc`, `x.core.field`/`set_field`) use the
//!   interpreter's shared-object model; enums print by variant name.
//! - everything else is a hard [`ExecError`], never a silent mis-execution.
//!
//! Execution is step-limited so a divergent program fails instead of hanging.

use std::cell::RefCell;
use std::collections::HashMap;
use std::fmt;
use std::rc::Rc;

use crate::attr::AttrValue;
use crate::context::Context;
use crate::dialect::DIALECT_CORE;
use crate::id::{TypeId, ValueId};
use crate::ir::{Block, Module, Operation};
use crate::structured::{structure_region, Edge, StructureError, StructuredFlow, Transition};
use crate::types::Type;

/// A runtime value of the executor subset.
#[derive(Clone, Debug, PartialEq)]
pub enum ExecValue {
    /// Signed 64-bit integer.
    Int(i64),
    /// Boolean.
    Bool(bool),
    /// 64-bit float.
    Float(f64),
    /// UTF-8 string.
    Str(String),
    /// Unicode scalar (string indexing yields this, like the interpreter).
    Char(char),
    /// Heap list; shared through `Rc` so `x_list_push` mutations are
    /// visible through every alias (interpreter `Rc<RefCell<Vec>>` model).
    List(Rc<RefCell<Vec<ExecValue>>>),
    /// Heap map as insertion-ordered entries (shared like `List`).
    Map(Rc<RefCell<Vec<(ExecValue, ExecValue)>>>),
    /// Heap aggregate (`x.rc.alloc`): enum/class/record instance shared
    /// through `Rc` so `set_field` writes are visible through every alias.
    Struct(Rc<RefCell<StructObj>>),
    /// Unit.
    Unit,
}

/// A heap aggregate instance: type name, declared field names in layout
/// order, field values, and (for enums) variant names in tag order.
#[derive(Clone, Debug, PartialEq)]
pub struct StructObj {
    /// Declared type name (e.g. `Option`, `Point`).
    pub type_name: String,
    /// Enum variant names (tag order); empty for class/record aggregates.
    pub variants: Vec<String>,
    /// Field names in layout order.
    pub field_names: Vec<String>,
    /// Field values in layout order.
    pub fields: Vec<ExecValue>,
}

impl fmt::Display for ExecValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Int(value) => write!(f, "{value}"),
            Self::Bool(value) => write!(f, "{value}"),
            Self::Float(value) => {
                if value.fract() == 0.0 && value.is_finite() {
                    write!(f, "{value:.1}")
                } else {
                    write!(f, "{value}")
                }
            }
            Self::Str(value) => write!(f, "{value}"),
            Self::Char(ch) => write!(f, "{ch}"),
            Self::List(items) => {
                let items = items.borrow();
                let parts: Vec<String> = items.iter().map(ToString::to_string).collect();
                write!(f, "[{}]", parts.join(", "))
            }
            Self::Map(entries) => {
                let entries = entries.borrow();
                let parts: Vec<String> = entries
                    .iter()
                    .map(|(key, value)| format!("{key}: {value}"))
                    .collect();
                write!(f, "{{{}}}", parts.join(", "))
            }
            Self::Struct(obj) => {
                let obj = obj.borrow();
                if obj.variants.is_empty() {
                    // Class/record objects print like the interpreter:
                    // `Type{field: value, ...}`.
                    let parts: Vec<String> = obj
                        .field_names
                        .iter()
                        .zip(obj.fields.iter())
                        .map(|(name, value)| format!("{name}: {value}"))
                        .collect();
                    write!(f, "{}{{{}}}", obj.type_name, parts.join(", "))
                } else {
                    // Enums print like the interpreter: `Type.Variant`
                    // with payloads in parentheses when any payload
                    // field is set (unset payload slots read as unit).
                    let tag = as_int(obj.fields.first());
                    let variant = usize::try_from(tag)
                        .ok()
                        .and_then(|index| obj.variants.get(index))
                        .map_or("?", String::as_str);
                    let payloads: Vec<String> = obj
                        .fields
                        .get(1..)
                        .unwrap_or_default()
                        .iter()
                        .filter(|value| !matches!(value, Self::Unit))
                        .map(ToString::to_string)
                        .collect();
                    if payloads.is_empty() {
                        write!(f, "{}.{}", obj.type_name, variant)
                    } else {
                        write!(f, "{}.{}({})", obj.type_name, variant, payloads.join(", "))
                    }
                }
            }
            Self::Unit => write!(f, "()"),
        }
    }
}

/// Why execution failed.
#[derive(Clone, Debug, PartialEq)]
pub enum ExecError {
    /// No function with this name exists in the module.
    UnknownFunction(String),
    /// Wrong number of arguments.
    Arity {
        /// Function name.
        function: String,
        /// Expected argument count.
        expected: usize,
        /// Actual argument count.
        actual: usize,
    },
    /// An operand had the wrong value kind.
    TypeMismatch {
        /// Operation that consumed the operand.
        op: String,
        /// Expected kind description.
        expected: &'static str,
    },
    /// Integer division or remainder by zero.
    DivisionByZero {
        /// Operation (`div` or `rem`).
        op: &'static str,
    },
    /// Checked integer overflow.
    Overflow {
        /// Operation that overflowed.
        op: &'static str,
    },
    /// An operation outside the executor subset.
    UnsupportedOp(String),
    /// A call to a callee with no executable body (extern or unknown).
    UnsupportedCallee(String),
    /// A value was read before being defined on this path.
    UndefinedValue(u32),
    /// Execution reached an `unreachable` terminator (or a bad block index).
    UnreachableBlock(u32),
    /// The step limit was exceeded.
    StepLimit(u64),
    /// The function could not be structured.
    Structure(StructureError),
}

impl fmt::Display for ExecError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::UnknownFunction(name) => write!(f, "unknown function `{name}`"),
            Self::Arity {
                function,
                expected,
                actual,
            } => write!(f, "`{function}` takes {expected} argument(s), got {actual}"),
            Self::TypeMismatch { op, expected } => write!(f, "`{op}` operand must be {expected}"),
            Self::DivisionByZero { op } => write!(f, "`{op}` by zero"),
            Self::Overflow { op } => write!(f, "`{op}` overflow"),
            Self::UnsupportedOp(op) => write!(f, "unsupported operation `{op}`"),
            Self::UnsupportedCallee(name) => write!(f, "unsupported callee `{name}`"),
            Self::UndefinedValue(value) => write!(f, "undefined value %{value}"),
            Self::UnreachableBlock(block) => write!(f, "reached unreachable block {block}"),
            Self::StepLimit(limit) => write!(f, "step limit {limit} exceeded"),
            Self::Structure(error) => write!(f, "cannot structure function: {error}"),
        }
    }
}

impl std::error::Error for ExecError {}

impl From<StructureError> for ExecError {
    fn from(error: StructureError) -> Self {
        Self::Structure(error)
    }
}

/// A parsed `x.core.struct` declaration: field names/types in layout
/// order plus enum variant names (tag order, empty for class/record).
#[derive(Clone, Debug)]
struct StructDecl {
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// One executable function: its structured flow plus its region blocks.
struct ExecutableFunction<'m> {
    flow: StructuredFlow,
    blocks: &'m [Block],
}

/// Executes XIR modules from [`structured`](crate::structured) flows.
#[derive(Clone, Debug)]
pub struct XirExecutor {
    /// Captured print output.
    pub output: Vec<u8>,
    /// Maximum number of executed operations/transitions per run.
    pub step_limit: u64,
    steps: u64,
    /// Module-global storage (`x.core.global` definitions), seeded from
    /// the module at the start of every [`run`](Self::run).
    globals: HashMap<String, ExecValue>,
    /// Aggregate declarations (`x.core.struct`), parsed in every `run`.
    decls: HashMap<String, StructDecl>,
}

impl Default for XirExecutor {
    fn default() -> Self {
        Self {
            output: Vec::new(),
            step_limit: 10_000_000,
            steps: 0,
            globals: HashMap::new(),
            decls: HashMap::new(),
        }
    }
}

impl XirExecutor {
    /// Creates an executor with empty output and the default step limit.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Runs `function` in `module` with `args`, returning its result value.
    ///
    /// Output produced by print conversions accumulates in
    /// [`output`](Self::output). Steps reset on every top-level run.
    ///
    /// # Errors
    ///
    /// Returns [`ExecError`] for unknown functions, arity/type errors,
    /// unsupported operations, division by zero, overflow, and step-limit
    /// exhaustion.
    pub fn run(
        &mut self,
        context: &mut Context,
        module: &Module,
        function: &str,
        args: &[ExecValue],
    ) -> Result<ExecValue, ExecError> {
        self.steps = 0;
        self.globals.clear();
        self.decls.clear();
        let mut functions: HashMap<String, ExecutableFunction<'_>> = HashMap::new();
        for op in &module.ops {
            // Aggregate declarations feed `x.rc.alloc` zero-initialization
            // and enum printing.
            if op.regions.is_empty()
                && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
                && context.resolve(op.name.op) == Some("struct")
            {
                if let (Some(name), Some(decl)) =
                    (attr_symbol(context, op, "name"), struct_decl(context, op))
                {
                    self.decls.insert(name.to_string(), decl);
                }
                continue;
            }
            // Module-level mutable globals seed their storage here
            // (literal `init`, else the declared type's zero value).
            if op.regions.is_empty()
                && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
                && context.resolve(op.name.op) == Some("global")
            {
                if let Some(name) = attr_symbol(context, op, "name") {
                    let name = name.to_string();
                    let value = global_init_value(context, op)?;
                    self.globals.insert(name, value);
                }
                continue;
            }
            let sym = attr_symbol(context, op, "sym");
            let (Some(name), Some(region)) = (sym, op.regions.first()) else {
                continue;
            };
            let name = name.to_string();
            let flow = structure_region(context, region)?;
            functions.insert(
                name,
                ExecutableFunction {
                    flow,
                    blocks: &region.blocks,
                },
            );
        }
        if function == "main" && args.is_empty() && !functions.contains_key("main") {
            // A module without an entry point executes nothing (the
            // emitters synthesize an empty main for it).
            return Ok(ExecValue::Unit);
        }
        self.call(context, &functions, function, args)
    }

    fn tick(&mut self) -> Result<(), ExecError> {
        self.steps += 1;
        if self.steps > self.step_limit {
            return Err(ExecError::StepLimit(self.step_limit));
        }
        Ok(())
    }

    fn call(
        &mut self,
        context: &Context,
        functions: &HashMap<String, ExecutableFunction<'_>>,
        name: &str,
        args: &[ExecValue],
    ) -> Result<ExecValue, ExecError> {
        let function = functions
            .get(name)
            .ok_or_else(|| ExecError::UnknownFunction(name.to_string()))?;
        self.execute(context, functions, name, function, args)
    }

    fn execute(
        &mut self,
        context: &Context,
        functions: &HashMap<String, ExecutableFunction<'_>>,
        name: &str,
        function: &ExecutableFunction<'_>,
        args: &[ExecValue],
    ) -> Result<ExecValue, ExecError> {
        let entry_args = &function.blocks[0].args;
        if entry_args.len() != args.len() {
            return Err(ExecError::Arity {
                function: name.to_string(),
                expected: entry_args.len(),
                actual: args.len(),
            });
        }
        let mut env: HashMap<ValueId, ExecValue> = HashMap::new();
        for (&arg, value) in entry_args.iter().zip(args.iter()) {
            env.insert(arg, value.clone());
        }
        // In-function global references: value -> global name (the
        // reference's env value is just a snapshot, so `x.core.store`
        // needs this side table to find the storage slot).
        let mut global_refs: HashMap<ValueId, String> = HashMap::new();
        for block in function.blocks {
            for op in &block.ops {
                if context.resolve(op.name.dialect) == Some(DIALECT_CORE)
                    && context.resolve(op.name.op) == Some("global")
                {
                    if let (Some(result), Some(name)) =
                        (op.results.first(), attr_symbol(context, op, "name"))
                    {
                        global_refs.insert(*result, name.to_string());
                    }
                }
            }
        }

        let mut current = function.flow.entry.index();
        loop {
            self.tick()?;
            let state = function
                .flow
                .states
                .get(current)
                .ok_or(ExecError::UnreachableBlock(current as u32))?;
            for op in &function.blocks[current].ops {
                self.execute_op(context, functions, op, &mut env, &global_refs)?;
            }
            match &state.transition {
                Transition::Goto(edge) => {
                    current = apply_edge(function.blocks, edge, &mut env)?;
                }
                Transition::CondBranch {
                    condition,
                    then_edge,
                    else_edge,
                } => {
                    self.tick()?;
                    let taken = match lookup(&env, *condition)? {
                        ExecValue::Bool(flag) => flag,
                        _ => {
                            return Err(ExecError::TypeMismatch {
                                op: "cond_br".to_string(),
                                expected: "a boolean",
                            });
                        }
                    };
                    let edge = if taken { then_edge } else { else_edge };
                    current = apply_edge(function.blocks, edge, &mut env)?;
                }
                Transition::Switch {
                    value,
                    cases,
                    default,
                } => {
                    self.tick()?;
                    let ExecValue::Int(label) = lookup(&env, *value)? else {
                        return Err(ExecError::TypeMismatch {
                            op: "switch".to_string(),
                            expected: "an integer",
                        });
                    };
                    let edge = cases
                        .iter()
                        .find(|(case_label, _)| *case_label == label)
                        .map_or(default, |(_, edge)| edge);
                    current = apply_edge(function.blocks, edge, &mut env)?;
                }
                Transition::Return { value } => {
                    return Ok(match value {
                        Some(value) => lookup(&env, *value)?,
                        None => ExecValue::Unit,
                    });
                }
                Transition::Unreachable => {
                    return Err(ExecError::UnreachableBlock(current as u32));
                }
            }
        }
    }

    fn execute_op(
        &mut self,
        context: &Context,
        functions: &HashMap<String, ExecutableFunction<'_>>,
        op: &Operation,
        env: &mut HashMap<ValueId, ExecValue>,
        global_refs: &HashMap<ValueId, String>,
    ) -> Result<(), ExecError> {
        self.tick()?;
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let name = context.resolve(op.name.op).unwrap_or("");
        if dialect == "x.mir" && name == "drop" {
            return Ok(());
        }
        if dialect == "x.mir" && name == "dup" {
            // Perceus dup: without reference counting a copy is
            // observationally identical (list/map clones share the handle,
            // matching the interpreter's Rc semantics).
            if let (Some(&result), Some(&source)) = (op.results.first(), op.operands.first()) {
                let value = lookup(env, source)?;
                env.insert(result, value);
            }
            return Ok(());
        }
        if dialect == "x.rc" && name == "alloc" {
            let result = op
                .results
                .first()
                .copied()
                .ok_or_else(|| ExecError::TypeMismatch {
                    op: "x.rc.alloc".to_string(),
                    expected: "a result",
                })?;
            let value = self.alloc_value(context, op)?;
            env.insert(result, value);
            return Ok(());
        }
        if dialect == "x.target" {
            // Selected narrowing casts (legalize::select_target_casts):
            // x.target.<arch>.trunc{8,16,32} wraps exactly like
            // x.core.cast to Int(8|16|32).
            let short = name.rsplit('.').next().unwrap_or(name);
            if short == "cmp" {
                // Selected comparison (legalize::select_target_cmps):
                // x.target.<arch>.cmp keeps the predicate attribute and
                // executes exactly like x.core.cmp.
                let result =
                    op.results
                        .first()
                        .copied()
                        .ok_or_else(|| ExecError::TypeMismatch {
                            op: format!("{dialect}.{name}"),
                            expected: "a result",
                        })?;
                let value = compare(
                    context,
                    op,
                    operand(env, op, 0, name)?,
                    operand(env, op, 1, name)?,
                )?;
                env.insert(result, value);
                return Ok(());
            }
            let bits = match short {
                "trunc8" => 8,
                "trunc16" => 16,
                "trunc32" => 32,
                _ => {
                    return Err(ExecError::UnsupportedOp(format!("{dialect}.{name}")));
                }
            };
            let result = op
                .results
                .first()
                .copied()
                .ok_or_else(|| ExecError::TypeMismatch {
                    op: format!("{dialect}.{name}"),
                    expected: "a result",
                })?;
            let value = wrap_int(as_int(Some(&operand(env, op, 0, name)?)), bits);
            env.insert(result, ExecValue::Int(value));
            return Ok(());
        }
        if dialect != DIALECT_CORE {
            return Err(ExecError::UnsupportedOp(format!("{dialect}.{name}")));
        }
        let result = op.results.first().copied();
        let value: Option<ExecValue> = match name {
            "const" => Some(const_value(context, op)?),
            "assign" => Some(operand(env, op, 0, name)?),
            "cast" => Some(cast_value(context, op, operand(env, op, 0, name)?)?),
            "global" => {
                let result_id =
                    op.results
                        .first()
                        .copied()
                        .ok_or_else(|| ExecError::TypeMismatch {
                            op: "x.core.global".to_string(),
                            expected: "a result",
                        })?;
                let gname = global_refs.get(&result_id).ok_or_else(|| {
                    ExecError::UnsupportedOp("x.core.global (undeclared global)".to_string())
                })?;
                Some(self.globals.get(gname).cloned().ok_or_else(|| {
                    ExecError::UnsupportedOp("x.core.global (undeclared global)".to_string())
                })?)
            }
            "store" => {
                let reference =
                    op.operands
                        .first()
                        .copied()
                        .ok_or_else(|| ExecError::TypeMismatch {
                            op: "x.core.store".to_string(),
                            expected: "2 operands",
                        })?;
                let gname = global_refs.get(&reference).cloned().ok_or_else(|| {
                    ExecError::UnsupportedOp("x.core.store (non-global target)".to_string())
                })?;
                let value = operand(env, op, 1, name)?;
                self.globals.insert(gname, value);
                None
            }
            "set_field" => {
                let base = operand(env, op, 0, name)?;
                let value = operand(env, op, 1, name)?;
                let field = attr_symbol(context, op, "field").ok_or_else(|| {
                    ExecError::UnsupportedOp("x.core.set_field (missing field)".to_string())
                })?;
                match &base {
                    ExecValue::Struct(instance) => {
                        let mut instance = instance.borrow_mut();
                        let index = instance
                            .field_names
                            .iter()
                            .position(|field_name| field_name == field)
                            .ok_or_else(|| {
                                ExecError::UnsupportedOp(format!(
                                    "x.core.set_field (unknown field `{field}`)"
                                ))
                            })?;
                        if let Some(slot) = instance.fields.get_mut(index) {
                            *slot = value;
                        }
                    }
                    _ => {
                        return Err(ExecError::TypeMismatch {
                            op: "set_field".to_string(),
                            expected: "a struct",
                        });
                    }
                }
                None
            }
            "field" => {
                let base = operand(env, op, 0, name)?;
                let field = attr_symbol(context, op, "field").ok_or_else(|| {
                    ExecError::UnsupportedOp("x.core.field (missing field)".to_string())
                })?;
                match &base {
                    ExecValue::Struct(instance) => {
                        let instance = instance.borrow();
                        let value = instance
                            .field_names
                            .iter()
                            .position(|field_name| field_name == field)
                            .and_then(|index| instance.fields.get(index))
                            .cloned()
                            .ok_or_else(|| {
                                ExecError::UnsupportedOp(format!(
                                    "x.core.field (unknown field `{field}`)"
                                ))
                            })?;
                        Some(value)
                    }
                    _ => {
                        return Err(ExecError::TypeMismatch {
                            op: "field".to_string(),
                            expected: "a struct",
                        });
                    }
                }
            }
            "add" | "sub" | "mul" | "div" | "rem" | "bitand" | "bitor" | "xor" | "shl" | "shr" => {
                Some(int_binary(
                    name,
                    operand(env, op, 0, name)?,
                    operand(env, op, 1, name)?,
                )?)
            }
            "and" | "or" => {
                let left = operand(env, op, 0, name)?;
                let right = operand(env, op, 1, name)?;
                match (left, right) {
                    (ExecValue::Bool(a), ExecValue::Bool(b)) => {
                        Some(ExecValue::Bool(if name == "and" { a && b } else { a || b }))
                    }
                    _ => {
                        return Err(ExecError::TypeMismatch {
                            op: name.to_string(),
                            expected: "booleans",
                        });
                    }
                }
            }
            "cmp" => Some(compare(
                context,
                op,
                operand(env, op, 0, name)?,
                operand(env, op, 1, name)?,
            )?),
            "neg" => match operand(env, op, 0, name)? {
                ExecValue::Int(value) => value
                    .checked_neg()
                    .map(ExecValue::Int)
                    .ok_or(ExecError::Overflow { op: "neg" })
                    .map(Some)?,
                _ => {
                    return Err(ExecError::TypeMismatch {
                        op: "neg".to_string(),
                        expected: "an integer",
                    });
                }
            },
            "not" => match operand(env, op, 0, name)? {
                ExecValue::Bool(value) => Some(ExecValue::Bool(!value)),
                _ => {
                    return Err(ExecError::TypeMismatch {
                        op: "not".to_string(),
                        expected: "a boolean",
                    });
                }
            },
            "bitnot" => match operand(env, op, 0, name)? {
                ExecValue::Int(value) => Some(ExecValue::Int(!value)),
                _ => {
                    return Err(ExecError::TypeMismatch {
                        op: "bitnot".to_string(),
                        expected: "an integer",
                    });
                }
            },
            "call" => Some(self.call_op(context, functions, op, env)?),
            other => return Err(ExecError::UnsupportedOp(format!("x.core.{other}"))),
        };
        if let (Some(slot), Some(value)) = (result, value) {
            env.insert(slot, value);
        }
        Ok(())
    }

    /// 间接调用的被调名与完整实参：闭包结构体名即提升函数名，捕获取
    /// `__fn_id` 头字之后的字段（构造时快照的值）。
    fn indirect_call_args(
        &self,
        op: &Operation,
        env: &HashMap<ValueId, ExecValue>,
    ) -> Result<(String, Vec<ExecValue>), ExecError> {
        let closure = operand(env, op, 0, "call")?;
        let ExecValue::Struct(instance) = &closure else {
            return Err(ExecError::UnsupportedCallee(
                "indirect call (callee is not a closure)".to_string(),
            ));
        };
        let (type_name, captures) = {
            let instance = instance.borrow();
            if !instance.type_name.starts_with("__Closure") {
                return Err(ExecError::UnsupportedCallee(format!(
                    "indirect call (callee `{}` is not a closure)",
                    instance.type_name
                )));
            }
            (
                instance.type_name.clone(),
                instance.fields.iter().skip(1).cloned().collect::<Vec<_>>(),
            )
        };
        let mut args = vec![closure];
        args.extend(captures);
        for &operand_id in op.operands.iter().skip(1) {
            args.push(lookup(env, operand_id)?);
        }
        Ok((type_name, args))
    }

    fn call_op(
        &mut self,
        context: &Context,
        functions: &HashMap<String, ExecutableFunction<'_>>,
        op: &Operation,
        env: &HashMap<ValueId, ExecValue>,
    ) -> Result<ExecValue, ExecError> {
        let Some(callee) = attr_symbol(context, op, "callee") else {
            // 间接调用：首操作数是闭包结构体（`__Closure…`），同名提升
            // 函数即被调函数；实参 = [闭包自身, 捕获字段…, 显式实参…]。
            let (callee, args) = self.indirect_call_args(op, env)?;
            return self.call(context, functions, &callee, &args);
        };
        let callee = callee.to_string();
        let mut args = Vec::with_capacity(op.operands.len());
        for &operand_id in &op.operands {
            args.push(lookup(env, operand_id)?);
        }
        match callee.as_str() {
            "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
            | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => {
                Ok(args.into_iter().next().unwrap_or(ExecValue::Unit))
            }
            "x_from_char" => Ok(ExecValue::Char(
                char::from_u32(as_int(args.first()) as u32).unwrap_or('\0'),
            )),
            "x_str_concat" => {
                let left = args.first().cloned().unwrap_or(ExecValue::Unit);
                let right = args.get(1).cloned().unwrap_or(ExecValue::Unit);
                Ok(ExecValue::Str(format!("{left}{right}")))
            }
            // Mirrors the interpreter primitive: (s, start, end) char
            // indices; any out-of-range/negative/start>end yields "".
            "x_substring" => {
                let text = match args.first() {
                    Some(ExecValue::Str(s)) => s.clone(),
                    _ => String::new(),
                };
                let index_of = |value: Option<&ExecValue>| -> Result<i64, ExecError> {
                    match value {
                        Some(ExecValue::Int(number)) => Ok(*number),
                        Some(ExecValue::Float(number)) => Ok(*number as i64),
                        Some(_) => Err(ExecError::TypeMismatch {
                            op: callee.clone(),
                            expected: "integer indices",
                        }),
                        None => Ok(0),
                    }
                };
                let start = index_of(args.get(1))?;
                let end = index_of(args.get(2))?;
                let chars: Vec<char> = text.chars().collect();
                if start < 0
                    || end < 0
                    || start > end
                    || start as usize > chars.len()
                    || end as usize > chars.len()
                {
                    Ok(ExecValue::Str(String::new()))
                } else {
                    Ok(ExecValue::Str(
                        chars[start as usize..end as usize].iter().collect(),
                    ))
                }
            }
            // XValue unboxing (xrt semantics: mismatched kinds read as
            // the zero value rather than trapping).
            "x_as_int" => Ok(ExecValue::Int(as_int(args.first()))),
            "x_as_float" | "x_as_double" => Ok(ExecValue::Float(as_float(args.first()))),
            "x_as_bool" => Ok(ExecValue::Bool(as_bool(args.first()))),
            // Like `x_to_str`: xrt's `x_as_str` formats non-string tags
            // (chars as glyphs, numbers as digits) instead of failing.
            "x_as_str" | "x_to_str" => Ok(ExecValue::Str(
                args.first().map(ToString::to_string).unwrap_or_default(),
            )),
            // Dynamic lists: `x_list_new_kind`'s kind only picks a typed
            // storage optimization in the C runtime; the resulting element
            // sequence is the same either way, so it is ignored here.
            "x_list_new" | "x_list_new_kind" => {
                Ok(ExecValue::List(Rc::new(RefCell::new(Vec::new()))))
            }
            "x_list_push" => {
                if let (Some(ExecValue::List(items)), Some(item)) = (args.first(), args.get(1)) {
                    items.borrow_mut().push(item.clone());
                }
                Ok(ExecValue::Unit)
            }
            "x_list_push_int" => {
                if let Some(ExecValue::List(items)) = args.first() {
                    let value = ExecValue::Int(as_int(args.get(1)));
                    items.borrow_mut().push(value);
                }
                Ok(ExecValue::Unit)
            }
            "x_list_push_double" => {
                if let Some(ExecValue::List(items)) = args.first() {
                    let value = ExecValue::Float(as_float(args.get(1)));
                    items.borrow_mut().push(value);
                }
                Ok(ExecValue::Unit)
            }
            "x_list_push_str" => {
                if let Some(ExecValue::List(items)) = args.first() {
                    let value = match args.get(1) {
                        Some(ExecValue::Str(text)) => ExecValue::Str(text.clone()),
                        _ => ExecValue::Str(String::new()),
                    };
                    items.borrow_mut().push(value);
                }
                Ok(ExecValue::Unit)
            }
            "x_list_len" => Ok(ExecValue::Int(match args.first() {
                Some(ExecValue::List(items)) => items.borrow().len() as i64,
                Some(ExecValue::Map(entries)) => entries.borrow().len() as i64,
                _ => 0,
            })),
            "x_list_get" => Ok(match (args.first(), args.get(1)) {
                (Some(ExecValue::List(items)), Some(ExecValue::Int(index))) if *index >= 0 => items
                    .borrow()
                    .get(*index as usize)
                    .cloned()
                    .unwrap_or(ExecValue::Int(0)),
                _ => ExecValue::Int(0),
            }),
            "__index__" => Ok(index_value(args.first(), args.get(1))),
            "x_map_new" => Ok(ExecValue::Map(Rc::new(RefCell::new(Vec::new())))),
            "x_map_put" => {
                if let (Some(ExecValue::Map(entries)), Some(key), Some(value)) =
                    (args.first(), args.get(1), args.get(2))
                {
                    let mut entries = entries.borrow_mut();
                    match entries.iter_mut().find(|(k, _)| k == key) {
                        Some(slot) => slot.1 = value.clone(),
                        None => entries.push((key.clone(), value.clone())),
                    }
                }
                Ok(ExecValue::Unit)
            }
            "x_map_get" => Ok(match (args.first(), args.get(1)) {
                (Some(ExecValue::Map(entries)), Some(key)) => entries
                    .borrow()
                    .iter()
                    .find(|(k, _)| k == key)
                    .map(|(_, value)| value.clone())
                    .unwrap_or(ExecValue::Unit),
                _ => ExecValue::Unit,
            }),
            "x_map_len" => Ok(ExecValue::Int(match args.first() {
                Some(ExecValue::Map(entries)) => entries.borrow().len() as i64,
                _ => 0,
            })),
            "strlen" => {
                let value = args.into_iter().next().unwrap_or(ExecValue::Unit);
                let text = value.to_string();
                Ok(ExecValue::Int(text.chars().count() as i64))
            }
            "sqrt" | "floor" | "ceil" | "fabs" | "pow" => {
                let float_of = |value: &ExecValue| match value {
                    ExecValue::Float(number) => Some(*number),
                    ExecValue::Int(number) => Some(*number as f64),
                    _ => None,
                };
                let a = args.first().and_then(float_of);
                let b = args.get(1).and_then(float_of);
                let result = match (callee.as_str(), a, b) {
                    ("sqrt", Some(value), _) => Some(value.sqrt()),
                    ("floor", Some(value), _) => Some(value.floor()),
                    ("ceil", Some(value), _) => Some(value.ceil()),
                    ("fabs", Some(value), _) => Some(value.abs()),
                    ("pow", Some(base), Some(exp)) => Some(base.powf(exp)),
                    _ => None,
                };
                match result {
                    Some(number) => Ok(ExecValue::Float(number)),
                    None => Err(ExecError::TypeMismatch {
                        op: callee.clone(),
                        expected: "float arguments",
                    }),
                }
            }
            "abs" => match args.into_iter().next() {
                Some(ExecValue::Int(value)) => value
                    .checked_abs()
                    .map(ExecValue::Int)
                    .ok_or(ExecError::Overflow { op: "abs" }),
                Some(ExecValue::Float(value)) => Ok(ExecValue::Float(value.abs())),
                _ => Err(ExecError::TypeMismatch {
                    op: callee.clone(),
                    expected: "a numeric argument",
                }),
            },
            "x_print" | "puts" => {
                let value = args.into_iter().next().unwrap_or(ExecValue::Unit);
                self.output.extend_from_slice(value.to_string().as_bytes());
                self.output.push(b'\n');
                Ok(ExecValue::Unit)
            }
            _ => self.call(context, functions, &callee, &args),
        }
    }

    /// `x.rc.alloc`: a zero-initialized heap aggregate of the struct type
    /// named by the `type` attribute (a `*struct T` pointer type).
    fn alloc_value(&self, context: &Context, op: &Operation) -> Result<ExecValue, ExecError> {
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| ExecError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let type_name = struct_type_name(context, type_id).ok_or_else(|| {
            ExecError::UnsupportedOp("x.rc.alloc (not a struct type)".to_string())
        })?;
        let decl = self.decls.get(&type_name).ok_or_else(|| {
            ExecError::UnsupportedOp(format!("x.rc.alloc (undeclared struct `{type_name}`)"))
        })?;
        let fields = decl
            .field_types
            .iter()
            .map(|field_ty| self.zero_value(context, field_ty, 0))
            .collect();
        Ok(ExecValue::Struct(Rc::new(RefCell::new(StructObj {
            type_name,
            variants: decl.variants.clone(),
            field_names: decl.field_names.clone(),
            fields,
        }))))
    }

    /// Zero value of a declared field type: scalars zero, strings empty,
    /// nested aggregates recursively zeroed (depth-bounded so recursive
    /// pointer fields terminate in unit), everything else unit.
    fn zero_value(&self, context: &Context, ty: &Type, depth: u32) -> ExecValue {
        match ty {
            Type::Int(_) => ExecValue::Int(0),
            Type::Float(_) => ExecValue::Float(0.0),
            Type::Bool => ExecValue::Bool(false),
            Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => {
                ExecValue::Str(String::new())
            }
            Type::Pointer(inner) if depth < 4 => {
                context.types.get(*inner).map_or(ExecValue::Unit, |inner| {
                    self.zero_value(context, inner, depth + 1)
                })
            }
            Type::Struct { name, .. } if depth < 4 => {
                let name = context.resolve(*name).unwrap_or("");
                match self.decls.get(name) {
                    Some(decl) => ExecValue::Struct(Rc::new(RefCell::new(StructObj {
                        type_name: name.to_string(),
                        variants: decl.variants.clone(),
                        field_names: decl.field_names.clone(),
                        fields: decl
                            .field_types
                            .iter()
                            .map(|field_ty| self.zero_value(context, field_ty, depth + 1))
                            .collect(),
                    }))),
                    None => ExecValue::Unit,
                }
            }
            _ => ExecValue::Unit,
        }
    }
}

/// Resolves a type-valued attribute by (uninterned) key name.
fn attr_type_id(context: &Context, op: &Operation, key: &str) -> Option<TypeId> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Type(type_id) = value {
                return Some(*type_id);
            }
        }
    }
    None
}

/// Resolves a string-array attribute by (uninterned) key name (empty
/// when absent).
fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::StringArray(items) = value {
                return items.clone();
            }
        }
    }
    Vec::new()
}

/// The aggregate name behind a `*struct T` (or bare `struct T`) type id.
fn struct_type_name(context: &Context, type_id: TypeId) -> Option<String> {
    let ty = context.types.get(type_id)?;
    let ty = match ty {
        Type::Pointer(inner) => context.types.get(*inner)?,
        other => other,
    };
    match ty {
        Type::Struct { name, .. } => context.resolve(*name).map(ToString::to_string),
        _ => None,
    }
}

/// Parses one `x.core.struct` declaration op.
fn struct_decl(context: &Context, op: &Operation) -> Option<StructDecl> {
    let fields_id = attr_type_id(context, op, "fields")?;
    let Type::Tuple(field_ids) = context.types.get(fields_id)?.clone() else {
        return None;
    };
    let field_types: Vec<Type> = field_ids
        .iter()
        .filter_map(|id| context.types.get(*id).cloned())
        .collect();
    Some(StructDecl {
        field_names: attr_string_array(context, op, "field_names"),
        field_types,
        variants: attr_string_array(context, op, "variants"),
    })
}

/// Resolves a symbol-valued attribute by (uninterned) key name.
fn attr_symbol<'c>(context: &'c Context, op: &Operation, key: &str) -> Option<&'c str> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Symbol(sym) = value {
                return context.resolve(*sym);
            }
        }
    }
    None
}

/// `x_as_int` coercion (also used for indices): numbers truncate,
/// booleans read as 0/1, chars as their code point, anything else as 0.
fn as_int(value: Option<&ExecValue>) -> i64 {
    match value {
        Some(ExecValue::Int(number)) => *number,
        Some(ExecValue::Float(number)) => *number as i64,
        Some(ExecValue::Bool(flag)) => i64::from(*flag),
        Some(ExecValue::Char(ch)) => *ch as i64,
        _ => 0,
    }
}

fn as_float(value: Option<&ExecValue>) -> f64 {
    match value {
        Some(ExecValue::Float(number)) => *number,
        Some(ExecValue::Int(number)) => *number as f64,
        Some(ExecValue::Bool(flag)) => i64::from(*flag) as f64,
        Some(ExecValue::Char(ch)) => *ch as i64 as f64,
        _ => 0.0,
    }
}

fn as_bool(value: Option<&ExecValue>) -> bool {
    match value {
        Some(ExecValue::Bool(flag)) => *flag,
        Some(ExecValue::Int(number)) => *number != 0,
        Some(ExecValue::Float(number)) => *number != 0.0,
        _ => false,
    }
}

/// `__index__` semantics (mirrors the C runtime): list/string/map reads
/// use the runtime's defaults (0 / "" / unit) instead of trapping; string
/// indices count Unicode scalars and yield a `Char`.
fn index_value(container: Option<&ExecValue>, index: Option<&ExecValue>) -> ExecValue {
    match (container, index) {
        (Some(ExecValue::List(items)), Some(ExecValue::Int(i))) if *i >= 0 => items
            .borrow()
            .get(*i as usize)
            .cloned()
            .unwrap_or(ExecValue::Int(0)),
        (Some(ExecValue::Str(text)), Some(ExecValue::Int(i))) => {
            if *i < 0 {
                ExecValue::Str(String::new())
            } else {
                text.chars()
                    .nth(*i as usize)
                    .map_or_else(|| ExecValue::Str(String::new()), ExecValue::Char)
            }
        }
        (Some(ExecValue::Map(entries)), Some(key)) => entries
            .borrow()
            .iter()
            .find(|(k, _)| k == key)
            .map(|(_, value)| value.clone())
            .unwrap_or(ExecValue::Unit),
        _ => ExecValue::Int(0),
    }
}

/// `x.core.cast`: numeric conversion to the `to` type's width (integers
/// wrap), booleans by truthiness; casting to string formats the value
/// (the same rendering `x_print` uses).
fn cast_value(context: &Context, op: &Operation, value: ExecValue) -> Result<ExecValue, ExecError> {
    for (symbol, attr) in op.attrs.iter() {
        if context.resolve(symbol) == Some("to") {
            if let AttrValue::Type(type_id) = attr {
                return Ok(match context.types.get(*type_id) {
                    Some(Type::Int(bits)) => ExecValue::Int(wrap_int(as_int(Some(&value)), *bits)),
                    Some(Type::Float(_)) => ExecValue::Float(as_float(Some(&value))),
                    Some(Type::Bool) => ExecValue::Bool(as_bool(Some(&value))),
                    Some(Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        ExecValue::Str(value.to_string())
                    }
                    _ => {
                        return Err(ExecError::UnsupportedOp(
                            "x.core.cast (unsupported target type)".to_string(),
                        ));
                    }
                });
            }
        }
    }
    Err(ExecError::UnsupportedOp(
        "x.core.cast (missing target type)".to_string(),
    ))
}

fn wrap_int(value: i64, bits: u32) -> i64 {
    match bits {
        8 => i64::from(value as i8),
        16 => i64::from(value as i16),
        32 => i64::from(value as i32),
        _ => value,
    }
}

fn apply_edge(
    blocks: &[Block],
    edge: &Edge,
    env: &mut HashMap<ValueId, ExecValue>,
) -> Result<usize, ExecError> {
    let target = edge.target.index();
    let target_args = &blocks
        .get(target)
        .ok_or(ExecError::UnreachableBlock(edge.target.raw()))?
        .args;
    // Evaluate all assignments against the predecessor environment first,
    // then commit (parallel phi semantics).
    let mut pending: Vec<(ValueId, ExecValue)> = Vec::with_capacity(edge.assignments.len());
    for (index, assignment) in edge.assignments.iter().enumerate() {
        let value = lookup(env, assignment.value)?;
        if let Some(&arg) = target_args.get(index) {
            pending.push((arg, value));
        }
    }
    for (arg, value) in pending {
        env.insert(arg, value);
    }
    Ok(target)
}

fn lookup(env: &HashMap<ValueId, ExecValue>, value: ValueId) -> Result<ExecValue, ExecError> {
    env.get(&value)
        .cloned()
        .ok_or(ExecError::UndefinedValue(value.raw()))
}

fn operand(
    env: &HashMap<ValueId, ExecValue>,
    op: &Operation,
    index: usize,
    op_name: &str,
) -> Result<ExecValue, ExecError> {
    let id = *op.operands.get(index).ok_or(ExecError::TypeMismatch {
        op: op_name.to_string(),
        expected: "an operand",
    })?;
    lookup(env, id)
}

/// Initial value of a module-level `x.core.global` definition: the
/// literal `init` attribute when present, else the declared type's
/// zero value (absent type/Unit fall back to unit).
fn global_init_value(context: &Context, op: &Operation) -> Result<ExecValue, ExecError> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some("init") {
            return Ok(match value {
                AttrValue::Integer(number) => ExecValue::Int(*number),
                AttrValue::Bool(flag) => ExecValue::Bool(*flag),
                AttrValue::Float(number) => ExecValue::Float(*number),
                AttrValue::String(text) => ExecValue::Str(text.clone()),
                AttrValue::Unit => ExecValue::Unit,
                _ => {
                    return Err(ExecError::UnsupportedOp(
                        "x.core.global (unsupported init)".to_string(),
                    ));
                }
            });
        }
    }
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some("type") {
            if let AttrValue::Type(type_id) = value {
                return Ok(match context.types.get(*type_id) {
                    Some(Type::Int(_)) => ExecValue::Int(0),
                    Some(Type::Float(_)) => ExecValue::Float(0.0),
                    Some(Type::Bool) => ExecValue::Bool(false),
                    Some(Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        ExecValue::Str(String::new())
                    }
                    _ => ExecValue::Unit,
                });
            }
        }
    }
    Ok(ExecValue::Unit)
}

fn const_value(context: &Context, op: &Operation) -> Result<ExecValue, ExecError> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some("value") {
            return Ok(match value {
                AttrValue::Integer(number) => ExecValue::Int(*number),
                AttrValue::Bool(flag) => ExecValue::Bool(*flag),
                AttrValue::Float(number) => ExecValue::Float(*number),
                AttrValue::String(text) => ExecValue::Str(text.clone()),
                AttrValue::Unit => ExecValue::Unit,
                _ => {
                    return Err(ExecError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            });
        }
    }
    Err(ExecError::UnsupportedOp(
        "x.core.const (missing value)".to_string(),
    ))
}

fn int_binary(op: &str, left: ExecValue, right: ExecValue) -> Result<ExecValue, ExecError> {
    // Float arithmetic (including int/float mixes the lowering may produce).
    let as_float = |value: &ExecValue| match value {
        ExecValue::Float(number) => Some(*number),
        ExecValue::Int(number) => Some(*number as f64),
        _ => None,
    };
    if let (Some(a), Some(b)) = (as_float(&left), as_float(&right)) {
        if matches!(left, ExecValue::Float(_)) || matches!(right, ExecValue::Float(_)) {
            return Ok(ExecValue::Float(match op {
                "add" => a + b,
                "sub" => a - b,
                "mul" => a * b,
                "div" => a / b,
                "rem" => a % b,
                _ => {
                    return Err(ExecError::TypeMismatch {
                        op: op.to_string(),
                        expected: "integers for bitwise/shift operators",
                    });
                }
            }));
        }
    }
    let (a, b) = match (left, right) {
        (ExecValue::Int(a), ExecValue::Int(b)) => (a, b),
        _ => {
            return Err(ExecError::TypeMismatch {
                op: op.to_string(),
                expected: "integers",
            });
        }
    };
    if (op == "div" || op == "rem") && b == 0 {
        return Err(ExecError::DivisionByZero { op: static_op(op) });
    }
    let checked = match op {
        "add" => a.checked_add(b),
        "sub" => a.checked_sub(b),
        "mul" => a.checked_mul(b),
        "div" => a.checked_div(b),
        "rem" => a.checked_rem(b),
        "bitand" => Some(a & b),
        "bitor" => Some(a | b),
        "xor" => Some(a ^ b),
        "shl" => u32::try_from(b).ok().and_then(|shift| a.checked_shl(shift)),
        "shr" => u32::try_from(b).ok().and_then(|shift| a.checked_shr(shift)),
        _ => unreachable!("caller restricts op names"),
    };
    checked
        .map(ExecValue::Int)
        .ok_or(ExecError::Overflow { op: static_op(op) })
}

fn static_op(op: &str) -> &'static str {
    match op {
        "add" => "add",
        "sub" => "sub",
        "mul" => "mul",
        "div" => "div",
        "rem" => "rem",
        "shl" => "shl",
        "shr" => "shr",
        _ => "bitand",
    }
}

fn compare(
    context: &Context,
    op: &Operation,
    left: ExecValue,
    right: ExecValue,
) -> Result<ExecValue, ExecError> {
    let predicate = attr_symbol(context, op, "predicate")
        .ok_or_else(|| ExecError::UnsupportedOp("x.core.cmp (missing predicate)".to_string()))?
        .to_string();
    match (left, right) {
        (ExecValue::Int(a), ExecValue::Int(b)) => Ok(ExecValue::Bool(match predicate.as_str() {
            "eq" => a == b,
            "ne" => a != b,
            "lt" => a < b,
            "le" => a <= b,
            "gt" => a > b,
            "ge" => a >= b,
            other => return Err(ExecError::UnsupportedOp(format!("x.core.cmp {other}"))),
        })),
        (ExecValue::Str(a), ExecValue::Str(b)) => Ok(ExecValue::Bool(match predicate.as_str() {
            "eq" => a == b,
            "ne" => a != b,
            "lt" => a < b,
            "le" => a <= b,
            "gt" => a > b,
            "ge" => a >= b,
            other => return Err(ExecError::UnsupportedOp(format!("x.core.cmp {other}"))),
        })),
        (ExecValue::Float(a), ExecValue::Float(b)) => {
            Ok(ExecValue::Bool(match predicate.as_str() {
                "eq" => a == b,
                "ne" => a != b,
                "lt" => a < b,
                "le" => a <= b,
                "gt" => a > b,
                "ge" => a >= b,
                other => return Err(ExecError::UnsupportedOp(format!("x.core.cmp {other}"))),
            }))
        }
        (ExecValue::Bool(a), ExecValue::Bool(b)) => Ok(ExecValue::Bool(match predicate.as_str() {
            "eq" => a == b,
            "ne" => a != b,
            other => {
                return Err(ExecError::UnsupportedOp(format!(
                    "x.core.cmp {other} on booleans"
                )));
            }
        })),
        (ExecValue::Char(a), ExecValue::Char(b)) => Ok(ExecValue::Bool(match predicate.as_str() {
            "eq" => a == b,
            "ne" => a != b,
            "lt" => a < b,
            "le" => a <= b,
            "gt" => a > b,
            "ge" => a >= b,
            other => return Err(ExecError::UnsupportedOp(format!("x.core.cmp {other}"))),
        })),
        _ => Err(ExecError::TypeMismatch {
            op: "cmp".to_string(),
            expected: "matching integers or booleans",
        }),
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirConstant, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };

    use super::*;
    use crate::lower::lower_ssa_function;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
        }
    }

    fn module_with(context: &mut Context, function: SsaFunction) -> Module {
        let op = lower_ssa_function(context, &function).expect("SSA lowers");
        let mut module = Module::new();
        module.add(op);
        module
    }

    fn diamond_ssa() -> SsaFunction {
        SsaFunction {
            name: "pick".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 2,
                        op: MirBinOp::Eq,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Value(1),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(2),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 3,
                        value: SsaOperand::Constant(MirConstant::Int(10)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(MirConstant::Int(20)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 3,
                    predecessors: vec![1, 2],
                    phis: vec![SsaPhi {
                        dest: 5,
                        local: 0,
                        ty: MirType::Int(64),
                        incoming: vec![(1, 3), (2, 4)],
                    }],
                    instructions: Vec::new(),
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(5)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        }
    }

    fn fib_ssa() -> SsaFunction {
        // values: 0=n param, 1=cmp bool, 2=one, 3=n-1, 4=fib(n-1), 5=n-2, 6=fib(n-2), 7=sum
        SsaFunction {
            name: "fib".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 1,
                        op: MirBinOp::Le,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Constant(MirConstant::Int(1)),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(1),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 2,
                        value: SsaOperand::Value(0),
                    }],
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(2)),
                    },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![
                        SsaInstruction::BinaryOp {
                            dest: 3,
                            op: MirBinOp::Sub,
                            left: SsaOperand::Value(0),
                            right: SsaOperand::Constant(MirConstant::Int(1)),
                        },
                        SsaInstruction::Call {
                            dest: Some(4),
                            func: SsaOperand::Global("fib".to_string()),
                            args: vec![SsaOperand::Value(3)],
                        },
                        SsaInstruction::BinaryOp {
                            dest: 5,
                            op: MirBinOp::Sub,
                            left: SsaOperand::Value(0),
                            right: SsaOperand::Constant(MirConstant::Int(2)),
                        },
                        SsaInstruction::Call {
                            dest: Some(6),
                            func: SsaOperand::Global("fib".to_string()),
                            args: vec![SsaOperand::Value(5)],
                        },
                        SsaInstruction::BinaryOp {
                            dest: 7,
                            op: MirBinOp::Add,
                            left: SsaOperand::Value(4),
                            right: SsaOperand::Value(6),
                        },
                    ],
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(7)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
            ],
        }
    }

    #[test]
    fn diamond_executes_both_branches() {
        let mut context = Context::new();
        let module = module_with(&mut context, diamond_ssa());
        let mut executor = XirExecutor::new();
        assert_eq!(
            executor
                .run(
                    &mut context,
                    &module,
                    "pick",
                    &[ExecValue::Int(3), ExecValue::Int(3)]
                )
                .expect("runs"),
            ExecValue::Int(10)
        );
        assert_eq!(
            executor
                .run(
                    &mut context,
                    &module,
                    "pick",
                    &[ExecValue::Int(3), ExecValue::Int(4)]
                )
                .expect("runs"),
            ExecValue::Int(20)
        );
    }

    #[test]
    fn selected_cmp_executes_like_core_cmp() {
        let ssa = SsaFunction {
            name: "eqcmp".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Bool,
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::BinaryOp {
                    dest: 2,
                    op: MirBinOp::Eq,
                    left: SsaOperand::Value(0),
                    right: SsaOperand::Value(1),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(2)),
                },
            }],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
            ],
        };
        let mut context = Context::new();
        let mut module = module_with(&mut context, ssa);
        crate::legalize::select_target_cmps(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cmp selection verifies");
        let mut executor = XirExecutor::new();
        assert_eq!(
            executor
                .run(
                    &mut context,
                    &module,
                    "eqcmp",
                    &[ExecValue::Int(3), ExecValue::Int(3)]
                )
                .expect("runs"),
            ExecValue::Bool(true)
        );
        assert_eq!(
            executor
                .run(
                    &mut context,
                    &module,
                    "eqcmp",
                    &[ExecValue::Int(3), ExecValue::Int(4)]
                )
                .expect("runs"),
            ExecValue::Bool(false)
        );
    }

    #[test]
    fn from_ptr_owned_executes_like_from_ptr() {
        let ssa = SsaFunction {
            name: "ownbox".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Unknown,
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Call {
                    dest: Some(1),
                    func: SsaOperand::Global("x_from_ptr_owned".to_string()),
                    args: vec![SsaOperand::Value(0)],
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                SsaValue {
                    ty: MirType::Unknown,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
            ],
        };
        let mut context = Context::new();
        let module = module_with(&mut context, ssa);
        let mut executor = XirExecutor::new();
        assert_eq!(
            executor
                .run(&mut context, &module, "ownbox", &[ExecValue::Int(7)])
                .expect("runs"),
            ExecValue::Int(7)
        );
    }

    #[test]
    fn selected_trunc_cast_executes_like_core_cast() {
        let mut dest_value = int_value(0, SsaValueKind::Instruction);
        dest_value.ty = MirType::Int(8);
        let ssa = SsaFunction {
            name: "narrow".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(8),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Cast {
                    dest: 1,
                    value: SsaOperand::Value(0),
                    ty: MirType::Int(8),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Parameter(0)), dest_value],
        };
        let mut context = Context::new();
        let mut module = module_with(&mut context, ssa);
        crate::legalize::select_target_casts(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cast selection verifies");
        let mut executor = XirExecutor::new();
        assert_eq!(
            executor
                .run(&mut context, &module, "narrow", &[ExecValue::Int(300)])
                .expect("runs"),
            ExecValue::Int(44)
        );
    }

    #[test]
    fn fib_recursion_executes_through_calls() {
        let mut context = Context::new();
        let module = module_with(&mut context, fib_ssa());
        let mut executor = XirExecutor::new();
        assert_eq!(
            executor
                .run(&mut context, &module, "fib", &[ExecValue::Int(10)])
                .expect("runs"),
            ExecValue::Int(55)
        );
    }

    #[test]
    fn division_by_zero_is_an_error() {
        let mut context = Context::new();
        let ssa = SsaFunction {
            name: "boom".to_string(),
            parameters: Vec::new(),
            parameter_types: Vec::new(),
            return_type: MirType::Int(64),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::BinaryOp {
                    dest: 0,
                    op: MirBinOp::Div,
                    left: SsaOperand::Constant(MirConstant::Int(1)),
                    right: SsaOperand::Constant(MirConstant::Int(0)),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(0)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Instruction)],
        };
        let module = module_with(&mut context, ssa);
        let mut executor = XirExecutor::new();
        assert_eq!(
            executor.run(&mut context, &module, "boom", &[]),
            Err(ExecError::DivisionByZero { op: "div" })
        );
    }

    #[test]
    fn print_conversions_capture_output() {
        use crate::id::LocationId;
        use crate::ir::Region;
        use crate::types::Type;

        let mut context = Context::new();
        let string_sym = context.intern("string");
        let string_ty = context.types.intern(Type::Opaque(string_sym));
        let text = context.alloc_value(string_ty);
        let boxed = context.alloc_value(string_ty);
        let value_key = context.intern("value");
        let sym_key = context.intern("sym");
        let callee_key = context.intern("callee");

        let mut func = Operation::new(context.op_name(DIALECT_CORE, "func"), LocationId::default());
        func.attrs
            .set(sym_key, AttrValue::Symbol(context.intern("main")));

        let mut constant = Operation::new(
            context.op_name(DIALECT_CORE, "const"),
            LocationId::default(),
        );
        constant
            .attrs
            .set(value_key, AttrValue::String("Hello".to_string()));
        constant.results.push(text);

        let mut from_str =
            Operation::new(context.op_name(DIALECT_CORE, "call"), LocationId::default());
        from_str
            .attrs
            .set(callee_key, AttrValue::Symbol(context.intern("x_from_str")));
        from_str.operands.push(text);
        from_str.results.push(boxed);

        let mut print =
            Operation::new(context.op_name(DIALECT_CORE, "call"), LocationId::default());
        print
            .attrs
            .set(callee_key, AttrValue::Symbol(context.intern("x_print")));
        print.operands.push(boxed);

        let mut ret = Operation::new(context.op_name(DIALECT_CORE, "ret"), LocationId::default());
        ret.operands.push(boxed);

        let mut block = Block::new(Vec::new());
        block.ops.push(constant);
        block.ops.push(from_str);
        block.ops.push(print);
        assert!(block.terminate(ret));
        func.regions.push(Region {
            blocks: vec![block],
        });

        let mut module = Module::new();
        module.add(func);
        let mut executor = XirExecutor::new();
        let result = executor
            .run(&mut context, &module, "main", &[])
            .expect("runs");
        assert_eq!(result, ExecValue::Str("Hello".to_string()));
        assert_eq!(executor.output, b"Hello\n");
    }
}
