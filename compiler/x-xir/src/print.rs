//! Deterministic textual printing.
//!
//! The format is intentionally simple and stable so that `--emit xir` can be
//! diffed across runs and reviewed in tests. Attribute keys are ordered, value
//! ids are printed with their raw numbers, and every region restarts block
//! numbering at `^bb0`.

use std::fmt::Write as _;

use crate::attr::AttrValue;
use crate::context::Context;
use crate::id::{BlockId, OpName, TypeId, ValueId};
use crate::ir::{Block, Module, Operation};

/// Renders `module` using `context` to resolve symbols and types.
#[must_use]
pub fn print_module(context: &Context, module: &Module) -> String {
    let mut printer = Printer {
        context,
        out: String::new(),
    };
    printer.out.push_str("module {\n");
    for op in &module.ops {
        printer.print_operation(op, 1);
    }
    printer.out.push_str("}\n");
    printer.out
}

struct Printer<'a> {
    context: &'a Context,
    out: String,
}

impl Printer<'_> {
    fn indent(&mut self, level: usize) {
        for _ in 0..level {
            self.out.push_str("  ");
        }
    }

    fn symbol(&self, symbol: x_base::Symbol) -> &str {
        self.context.resolve(symbol).unwrap_or("<?>")
    }

    fn type_string(&self, id: TypeId) -> String {
        let mut out = String::new();
        self.write_type(id, &mut out);
        out
    }

    fn write_type(&self, id: TypeId, out: &mut String) {
        let Some(ty) = self.context.types.get(id) else {
            out.push_str("<?>");
            return;
        };
        match ty {
            crate::types::Type::Unit => out.push_str("unit"),
            crate::types::Type::Bool => out.push_str("bool"),
            crate::types::Type::Int(width) => {
                let _ = write!(out, "i{width}");
            }
            crate::types::Type::Float(width) => {
                let _ = write!(out, "f{width}");
            }
            crate::types::Type::Pointer(pointee) => {
                out.push('*');
                self.write_type(*pointee, out);
            }
            crate::types::Type::Array(element, length) => {
                out.push('[');
                self.write_type(*element, out);
                let _ = write!(out, "; {length}]");
            }
            crate::types::Type::List(element) => {
                out.push('[');
                self.write_type(*element, out);
                out.push(']');
            }
            crate::types::Type::Function { params, result } => {
                out.push_str("fn(");
                for (index, param) in params.iter().enumerate() {
                    if index != 0 {
                        out.push_str(", ");
                    }
                    self.write_type(*param, out);
                }
                out.push_str(") -> ");
                self.write_type(*result, out);
            }
            crate::types::Type::Tuple(items) => {
                out.push('(');
                for (index, item) in items.iter().enumerate() {
                    if index != 0 {
                        out.push_str(", ");
                    }
                    self.write_type(*item, out);
                }
                out.push(')');
            }
            crate::types::Type::Struct { name, fields } => {
                let _ = write!(out, "struct {} {{", self.symbol(*name));
                for (index, field) in fields.iter().enumerate() {
                    if index != 0 {
                        out.push(',');
                    }
                    out.push(' ');
                    self.write_type(*field, out);
                }
                out.push_str(" }");
            }
            crate::types::Type::Opaque(name) => {
                let _ = write!(out, "opaque {}", self.symbol(*name));
            }
        }
    }

    fn attr_string(&self, value: &AttrValue) -> String {
        match value {
            AttrValue::Unit => "unit".to_string(),
            AttrValue::Null => "null".to_string(),
            AttrValue::Bool(value) => value.to_string(),
            AttrValue::Integer(value) => value.to_string(),
            AttrValue::Float(value) => format!("{value:?}"),
            AttrValue::String(value) => format!("\"{}\"", escape(value)),
            AttrValue::Symbol(value) => format!("@{}", self.symbol(*value)),
            AttrValue::Type(value) => self.type_string(*value),
            AttrValue::Value(value) => value.to_string(),
            AttrValue::IntegerArray(values) => {
                let items: Vec<String> = values.iter().map(i64::to_string).collect();
                format!("[{}]", items.join(", "))
            }
            AttrValue::StringArray(values) => {
                let items: Vec<String> = values
                    .iter()
                    .map(|value| format!("\"{}\"", escape(value)))
                    .collect();
                format!("[{}]", items.join(", "))
            }
        }
    }

    fn operation_name(&self, name: OpName) -> String {
        format!("{}.{}", self.symbol(name.dialect), self.symbol(name.op))
    }

    fn print_operation(&mut self, op: &Operation, level: usize) {
        self.indent(level);
        if !op.results.is_empty() {
            for (index, result) in op.results.iter().enumerate() {
                if index != 0 {
                    self.out.push_str(", ");
                }
                let _ = write!(self.out, "{result}");
            }
            self.out.push_str(" = ");
        }
        self.out.push_str(&self.operation_name(op.name));

        for operand in &op.operands {
            let _ = write!(self.out, " {operand}");
        }
        for (index, successor) in op.successors.iter().enumerate() {
            self.out.push_str(if index == 0 { " -> " } else { ", " });
            self.print_successor(successor.block, &successor.args);
        }

        if !op.attrs.is_empty() {
            self.out.push_str(" {");
            for (index, (key, value)) in op.attrs.iter().enumerate() {
                if index != 0 {
                    self.out.push_str(", ");
                }
                let key = self.symbol(key).to_string();
                let _ = write!(self.out, "{} = {}", key, self.attr_string(value));
            }
            self.out.push('}');
        }

        if !op.results.is_empty() {
            self.out.push_str(" : ");
            for (index, result) in op.results.iter().enumerate() {
                if index != 0 {
                    self.out.push_str(", ");
                }
                if let Some(ty) = self.context.value_type(*result) {
                    self.out.push_str(&self.type_string(ty));
                } else {
                    self.out.push_str("<?>");
                }
            }
        }
        if !op.regions.is_empty() {
            self.out.push_str(" {");
        }
        self.out.push('\n');

        for (index, region) in op.regions.iter().enumerate() {
            if index != 0 {
                self.indent(level);
                self.out.push_str("}, {\n");
            }
            for (block_index, block) in region.blocks.iter().enumerate() {
                self.print_block(block_index, block, level + 1);
            }
        }
        if !op.regions.is_empty() {
            self.indent(level);
            self.out.push_str("}\n");
        }
    }

    fn print_successor(&mut self, block: BlockId, args: &[ValueId]) {
        let _ = write!(self.out, "{block}");
        if args.is_empty() {
            return;
        }
        self.out.push('(');
        for (index, arg) in args.iter().enumerate() {
            if index != 0 {
                self.out.push_str(", ");
            }
            let _ = write!(self.out, "{arg}");
        }
        self.out.push(')');
    }

    fn print_block(&mut self, index: usize, block: &Block, level: usize) {
        self.indent(level);
        let _ = write!(self.out, "^bb{index}");
        if !block.args.is_empty() {
            self.out.push('(');
            for (position, arg) in block.args.iter().enumerate() {
                if position != 0 {
                    self.out.push_str(", ");
                }
                let ty = self
                    .context
                    .value_type(*arg)
                    .map_or_else(|| "<?>".to_string(), |ty| self.type_string(ty));
                let _ = write!(self.out, "{arg}: {ty}");
            }
            self.out.push(')');
        }
        self.out.push_str(":\n");
        for op in &block.ops {
            self.print_operation(op, level + 1);
        }
        if let Some(terminator) = &block.terminator {
            self.print_operation(terminator, level + 1);
        }
    }
}

fn escape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for ch in text.chars() {
        match ch {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            other => out.push(other),
        }
    }
    out
}
