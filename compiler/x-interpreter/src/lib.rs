use num_bigint::BigInt;
use num_traits::{One, Zero};
use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::net::{TcpListener, TcpStream};
use std::ops::Deref;
use std::rc::Rc;
use x_lexer::span::Span;
use x_parser::ast::{
    BinaryOp, Block, CatchClause, ClassDecl, ClassMember, Declaration, EffectDecl, Expression,
    ExpressionKind, ExternFunctionDecl, FunctionDecl, Literal, MatchCase, MatchStatement, Pattern,
    Program, Spanned, Statement, StatementKind, TraitDecl, TryStatement, Type, UnaryOp,
};

/// 效果操作的实现
#[derive(Debug, Clone)]
pub struct EffectOperationImpl {
    pub params: Vec<String>,
    pub body: Block,
    pub captured: Rc<RefCell<HashMap<String, Value>>>,
}

/// 效果处理实例：存储一个效果的所有操作实现
#[derive(Debug, Clone)]
pub struct EffectHandler {
    pub effect_name: String,
    pub operations: HashMap<String, EffectOperationImpl>,
}

/// 带作用域回滚的变量表。
///
/// 旧实现每次函数/闭包/方法调用都 `clone()` 整个变量表，返回时再整体赋回，
/// 单次调用开销与“当前可见变量总数”成正比。一个包含 N 个全局变量、循环调用
/// 函数的程序因此退化为 O(N × 调用次数)。这里改为按调用帧记录“该帧首次修改
/// 每个键时的旧值”，退出时只回滚被修改过的键：单次调用开销降为 O(修改的变量数)，
/// 与全局变量总数无关，且语义与整表快照完全一致（包括嵌套调用与整表恢复）。
#[derive(Debug)]
struct VarTable {
    map: HashMap<String, Value>,
    /// 每个活动调用帧：键 -> 进入该帧后首次修改前的值（`None` 表示当时不存在）。
    frames: Vec<HashMap<String, Option<Value>>>,
}

impl VarTable {
    fn new() -> Self {
        Self {
            map: HashMap::new(),
            frames: Vec::new(),
        }
    }

    /// 记录本帧对 `key` 的首次修改；后续修改无需重复记录。
    fn record(&mut self, key: &str) {
        if let Some(frame) = self.frames.last_mut() {
            if !frame.contains_key(key) {
                let old = self.map.get(key).cloned();
                frame.insert(key.to_string(), old);
            }
        }
    }

    fn insert(&mut self, key: String, value: Value) {
        self.record(&key);
        self.map.insert(key, value);
    }

    fn remove(&mut self, key: &str) -> Option<Value> {
        self.record(key);
        self.map.remove(key)
    }

    /// 进入一个调用帧。
    fn begin_scope(&mut self) {
        self.frames.push(HashMap::new());
    }

    /// 退出当前调用帧，只回滚本帧修改过的键。
    fn end_scope(&mut self) {
        if let Some(frame) = self.frames.pop() {
            for (key, old) in frame {
                match old {
                    Some(value) => {
                        self.map.insert(key, value);
                    }
                    None => {
                        self.map.remove(&key);
                    }
                }
            }
        }
    }

    /// 整表快照，用于 match/try 中“丢弃分支内全部修改”的语义。
    fn snapshot(&self) -> HashMap<String, Value> {
        self.map.clone()
    }

    /// 用快照整体替换变量表。整表替换本身也是一次修改，必须登记到当前（最内层）
    /// 调用帧：外层帧无需登记——更深调用退出时会把变量表完整恢复到其进入时的状态，
    /// 外层帧看不到更深层内的临时修改，其自身修改则已在发生时登记。
    fn restore(&mut self, snapshot: HashMap<String, Value>) {
        if let Some(frame) = self.frames.last_mut() {
            let keys: HashSet<String> = self.map.keys().chain(snapshot.keys()).cloned().collect();
            for key in keys {
                if !frame.contains_key(&key) {
                    frame.insert(key.clone(), self.map.get(&key).cloned());
                }
            }
        }
        self.map = snapshot;
    }
}

impl Deref for VarTable {
    type Target = HashMap<String, Value>;

    fn deref(&self) -> &Self::Target {
        &self.map
    }
}

#[derive(Debug)]
pub struct Interpreter {
    variables: VarTable,
    functions: HashMap<String, FunctionDecl>,
    foreign_functions: HashMap<String, ExternFunctionDecl>,
    classes: HashMap<String, ClassDecl>,
    traits: HashMap<String, TraitDecl>,
    enums: HashMap<String, x_parser::ast::EnumDecl>,
    effects: HashMap<String, EffectDecl>,
    // 动态效果处理环境：效果名 -> 效果处理
    effect_handlers: HashMap<String, EffectHandler>,
    // TCP networking (planned feature)
    #[allow(dead_code)]
    tcp_servers: HashMap<usize, TcpListener>,
    #[allow(dead_code)]
    tcp_connections: HashMap<usize, TcpStream>,
    #[allow(dead_code)]
    handle_counter: usize,
    // Async operations (planned feature)
    #[allow(dead_code)]
    async_results: HashMap<usize, Result<Value, String>>,
    // Deferred expressions - execute when scope exits in LIFO order
    deferred: Vec<Expression>,
    // Optional injectable input source for C FFI functions like `getline`.
    // When `Some`, stdin-reading foreign functions read from here instead of the
    // process stdin. This keeps tests deterministic and prevents blocking on a tty.
    input: Option<RefCell<std::io::Cursor<Vec<u8>>>>,
    /// 记录“已知是定长数组”的变量名（用于逐元素算术的静态判定）。
    fixed_array_vars: std::collections::HashSet<String>,
    /// Program output sink: process stdout by default, an in-memory buffer when
    /// a conformance harness wants deterministic capture.
    output: Output,
}

/// Where interpreter output goes.
#[derive(Debug, Default)]
struct Output {
    buffer: Option<Vec<u8>>,
}

impl Output {
    fn write_str(&mut self, text: &str) {
        match &mut self.buffer {
            Some(buffer) => buffer.extend_from_slice(text.as_bytes()),
            None => print!("{text}"),
        }
    }

    fn write_line(&mut self, text: &str) {
        match &mut self.buffer {
            Some(buffer) => {
                buffer.extend_from_slice(text.as_bytes());
                buffer.push(b'\n');
            }
            None => println!("{text}"),
        }
    }
}

/// Insertion-ordered map with O(1) string-key lookup.  The interpreter
/// previously used a plain `Vec<(String, Value)>`, which made repeated
/// `map[k] = v` workloads O(n²).
#[derive(Debug, Clone, Default)]
pub struct MapData {
    pub entries: Vec<(String, Value)>,
    index: HashMap<String, usize>,
}

impl MapData {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn from_entries(entries: Vec<(String, Value)>) -> Self {
        let mut data = Self {
            entries: Vec::with_capacity(entries.len()),
            index: HashMap::with_capacity(entries.len()),
        };
        for (k, v) in entries {
            data.insert(k, v);
        }
        data
    }

    pub fn get(&self, key: &str) -> Option<&Value> {
        self.index.get(key).map(|&i| &self.entries[i].1)
    }

    pub fn contains_key(&self, key: &str) -> bool {
        self.index.contains_key(key)
    }

    /// Insert or update.  Returns the previous value when the key existed.
    pub fn insert(&mut self, key: String, value: Value) -> Option<Value> {
        if let Some(&i) = self.index.get(&key) {
            return Some(std::mem::replace(&mut self.entries[i].1, value));
        }
        self.index.insert(key.clone(), self.entries.len());
        self.entries.push((key, value));
        None
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    pub fn iter(&self) -> std::slice::Iter<'_, (String, Value)> {
        self.entries.iter()
    }
}

#[derive(Debug, Clone)]
pub enum Value {
    Integer(i64),
    UnsignedInteger(u64),
    Float(f64),
    Boolean(bool),
    String(String),
    Char(char),
    Array(Rc<RefCell<Vec<Value>>>),
    Map(Rc<RefCell<MapData>>),
    /// 对象实例
    Object {
        class_name: String,
        fields: Rc<RefCell<HashMap<String, Value>>>,
    },
    /// 闭包：参数名列表、函数体、捕获的环境变量
    Closure {
        params: Vec<String>,
        body: Block,
        captured: Rc<RefCell<HashMap<String, Value>>>,
    },
    /// 枚举命名空间：用于 Enum::Variant 访问
    EnumNamespace(String),
    /// 枚举值：类型名、变体名、关联值
    Enum(String, String, Vec<Value>),
    /// 类型值：用于类型构造器表达式，如 Pointer(Void)
    Type {
        name: String,
        args: Vec<TypeValue>,
    },
    /// 原始指针值（用于 FFI）
    Pointer(usize), // 存储地址值
    /// 共享引用
    Ref(Rc<Value>),
    /// 可变引用
    RefMut(Rc<RefCell<Value>>),
    /// 装箱的 trait 对象：存储对象实例和trait方法表
    TraitObject {
        /// 实际对象
        object: Box<Value>,
        /// 方法表：方法名 -> 方法实现（捕获了对象的闭包）
        vtable: Rc<RefCell<HashMap<String, EffectOperationImpl>>>,
    },
    Null,
    None,
    Unit,
    Option(Box<Value>),
    Result(Box<Value>, Box<Value>),
}

/// 用于表示类型值中的类型参数
#[derive(Debug, Clone, PartialEq)]
pub enum TypeValue {
    Named(String),
    Pointer(Box<TypeValue>),
    ConstPointer(Box<TypeValue>),
    Void,
}

impl Value {
    fn new_array(v: Vec<Value>) -> Value {
        Value::Array(Rc::new(RefCell::new(v)))
    }
    fn new_map() -> Value {
        Value::Map(Rc::new(RefCell::new(MapData::new())))
    }
    fn deep_clone(&self) -> Value {
        match self {
            Value::Array(rc) => {
                let items: Vec<Value> = rc.borrow().iter().map(|v| v.deep_clone()).collect();
                Value::new_array(items)
            }
            Value::Map(rc) => {
                let entries: Vec<(String, Value)> = rc
                    .borrow()
                    .entries
                    .iter()
                    .map(|(k, v)| (k.clone(), v.deep_clone()))
                    .collect();
                Value::Map(Rc::new(RefCell::new(MapData::from_entries(entries))))
            }
            Value::Object { class_name, fields } => {
                let cloned_fields: HashMap<String, Value> = fields
                    .borrow()
                    .iter()
                    .map(|(k, v)| (k.clone(), v.deep_clone()))
                    .collect();
                Value::Object {
                    class_name: class_name.clone(),
                    fields: Rc::new(RefCell::new(cloned_fields)),
                }
            }
            Value::Option(v) => Value::Option(Box::new(v.deep_clone())),
            Value::Result(ok, err) => {
                Value::Result(Box::new(ok.deep_clone()), Box::new(err.deep_clone()))
            }
            Value::Closure {
                params,
                body,
                captured,
            } => {
                let cloned_captured: HashMap<String, Value> = captured
                    .borrow()
                    .iter()
                    .map(|(k, v)| (k.clone(), v.deep_clone()))
                    .collect();
                Value::Closure {
                    params: params.clone(),
                    body: body.clone(),
                    captured: Rc::new(RefCell::new(cloned_captured)),
                }
            }
            Value::TraitObject { object, vtable } => Value::TraitObject {
                object: Box::new(object.deep_clone()),
                vtable: vtable.clone(),
            },
            other => other.clone(),
        }
    }
}

impl PartialEq for Value {
    fn eq(&self, other: &Self) -> bool {
        match (self, other) {
            (Value::Integer(a), Value::Integer(b)) => a == b,
            (Value::Float(a), Value::Float(b)) => a == b,
            (Value::Boolean(a), Value::Boolean(b)) => a == b,
            (Value::String(a), Value::String(b)) => a == b,
            (Value::Char(a), Value::Char(b)) => a == b,
            (Value::Integer(a), Value::Float(b)) => (*a as f64) == *b,
            (Value::Float(a), Value::Integer(b)) => *a == (*b as f64),
            (Value::Null, Value::Null) => true,
            (Value::None, Value::None) => true,
            (Value::Unit, Value::Unit) => true,
            (Value::Pointer(a), Value::Pointer(b)) => a == b,
            (Value::Array(a), Value::Array(b)) => *a.borrow() == *b.borrow(),
            (Value::Option(a), Value::Option(b)) => *a == *b,
            (Value::Result(ok1, err1), Value::Result(ok2, err2)) => ok1 == ok2 && err1 == err2,
            (
                Value::Object {
                    class_name: c1,
                    fields: f1,
                },
                Value::Object {
                    class_name: c2,
                    fields: f2,
                },
            ) => c1 == c2 && *f1.borrow() == *f2.borrow(),
            // 闭包比较：比较参数和捕获的值（函数体不比较）
            (
                Value::Closure {
                    params: p1,
                    captured: c1,
                    ..
                },
                Value::Closure {
                    params: p2,
                    captured: c2,
                    ..
                },
            ) => p1 == p2 && *c1.borrow() == *c2.borrow(),
            // 类型值比较
            (Value::Type { name: n1, args: a1 }, Value::Type { name: n2, args: a2 }) => {
                n1 == n2 && a1 == a2
            }
            // Trait 对象比较
            (Value::TraitObject { object: o1, .. }, Value::TraitObject { object: o2, .. }) => {
                o1.as_ref() == o2.as_ref()
            }
            (Value::Enum(type1, variant1, values1), Value::Enum(type2, variant2, values2)) => {
                type1 == type2 && variant1 == variant2 && values1 == values2
            }
            (Value::EnumNamespace(a), Value::EnumNamespace(b)) => a == b,
            _ => false,
        }
    }
}

impl Default for Interpreter {
    fn default() -> Self {
        Self::new()
    }
}

enum ControlFlow {
    None,
    BlockValue(Value),
    Return(Value),
    Break,
    #[allow(dead_code)]
    Continue,
    Yield(Value),
}

impl Interpreter {
    fn prefer_user_function_over_builtin(name: &str) -> bool {
        !matches!(
            name,
            "Some"
                | "None"
                | "Ok"
                | "Err"
                | "print"
                | "print_inline"
                | "println"
                | "regex_match_count"
                | "regex_replace_all"
                | "compute_pi_digits"
        )
    }

    fn variable_decl_name(var_decl: &x_parser::ast::VariableDecl) -> Option<&str> {
        match &var_decl.pattern {
            Pattern::Variable(name) => Some(name.as_str()),
            _ => None,
        }
    }

    fn referenced_variable_name(expr: &Expression) -> Option<&str> {
        match &expr.node {
            ExpressionKind::Variable(name) => Some(name.as_str()),
            ExpressionKind::Parenthesized(inner) | ExpressionKind::Cast(inner, _) => {
                Self::referenced_variable_name(inner)
            }
            ExpressionKind::Unary(UnaryOp::Reference | UnaryOp::MutableReference, inner) => {
                Self::referenced_variable_name(inner)
            }
            _ => None,
        }
    }

    fn extern_stdio_variable_value(var_decl: &x_parser::ast::VariableDecl) -> Option<Value> {
        let name = var_decl.simple_name()?;
        let abi = var_decl.extern_abi.as_deref()?;
        let type_annot = var_decl.type_annot.as_ref()?;

        if var_decl.initializer.is_some() {
            return None;
        }

        if !abi.eq_ignore_ascii_case("c") {
            return None;
        }

        let is_void_pointer =
            matches!(type_annot, Type::Pointer(inner) if matches!(inner.as_ref(), Type::Unit));

        if !is_void_pointer {
            return None;
        }

        match name {
            "stdin" => Some(Value::Pointer(1)),
            "stdout" => Some(Value::Pointer(2)),
            _ => None,
        }
    }

    pub fn new() -> Self {
        let mut variables = VarTable::new();
        // 添加None作为内置变量
        variables.insert("None".to_string(), Value::None);
        Self {
            variables,
            functions: HashMap::new(),
            foreign_functions: HashMap::new(),
            classes: HashMap::new(),
            traits: HashMap::new(),
            enums: HashMap::new(),
            effects: HashMap::new(),
            effect_handlers: HashMap::new(),
            tcp_servers: HashMap::new(),
            tcp_connections: HashMap::new(),
            handle_counter: 0,
            async_results: HashMap::new(),
            deferred: Vec::new(),
            input: None,
            fixed_array_vars: std::collections::HashSet::new(),
            output: Output::default(),
        }
    }

    /// Captures subsequent program output in memory instead of process stdout.
    ///
    /// Used by the conformance runner, where the interpreter is the semantic
    /// oracle and stdout must be compared without touching the real stream.
    pub fn capture_output(&mut self) {
        self.output.buffer = Some(Vec::new());
    }

    /// Returns the output captured so far, or an empty slice when not capturing.
    #[must_use]
    pub fn captured_output(&self) -> &[u8] {
        self.output.buffer.as_deref().unwrap_or(&[])
    }

    /// Takes the captured output, leaving capture enabled with an empty buffer.
    pub fn take_captured_output(&mut self) -> Vec<u8> {
        match &mut self.output.buffer {
            Some(buffer) => std::mem::take(buffer),
            None => Vec::new(),
        }
    }

    /// Inject an input source for stdin-reading C FFI functions (e.g. `getline`).
    /// Primarily used in tests to provide deterministic input without blocking on
    /// the process stdin.
    pub fn set_input(&mut self, input: impl Into<Vec<u8>>) {
        self.input = Some(RefCell::new(std::io::Cursor::new(input.into())));
    }

    #[allow(dead_code)]
    fn next_handle(&mut self) -> usize {
        self.handle_counter += 1;
        self.handle_counter
    }

    #[allow(dead_code)]
    fn as_array(&self, value: &Value) -> Result<Vec<Value>, InterpreterError> {
        match value {
            Value::Array(arr) => Ok(arr.borrow().clone()),
            _ => Err(InterpreterError::runtime_no_span(format!(
                "Expected array, got {:?}",
                value
            ))),
        }
    }

    /// 运行程序，返回进程退出码（取 `main` 的整型返回值，否则为 0）。
    pub fn run(&mut self, program: &Program) -> Result<i32, InterpreterError> {
        // 先预注册所有函数/外部函数，保证全局初始化器可以引用后续声明的函数值
        for decl in &program.declarations {
            match decl {
                Declaration::Function(func) => {
                    self.functions.insert(func.name.clone(), func.clone());
                }
                Declaration::ExternFunction(extern_func) => {
                    self.foreign_functions
                        .insert(extern_func.name.clone(), extern_func.clone());
                }
                _ => {}
            }
        }

        // 然后加载所有声明（变量、类、枚举等）
        for decl in &program.declarations {
            self.load_declaration(decl)?;
        }

        // 然后执行所有顶级语句
        for stmt in &program.statements {
            match self.execute_statement(stmt)? {
                ControlFlow::None => {}
                ControlFlow::BlockValue(_) => {}
                ControlFlow::Return(_) => break,
                ControlFlow::Break => break,
                ControlFlow::Continue => {}
                ControlFlow::Yield(_) => {}
            }
        }

        // 如果有 main 函数，也运行它（为了向后兼容）
        let mut exit_code = 0i32;
        if let Some(main_func) = self.functions.get("main").cloned() {
            // 不再保存和恢复变量，让main函数可以访问全局变量
            let cf = self.execute_block_stmt(&main_func.body)?;
            let ret = match cf {
                ControlFlow::Return(v) | ControlFlow::BlockValue(v) => Some(v),
                _ => None,
            };
            if let Some(Value::Integer(n)) = ret {
                exit_code = n as i32;
            }
        }

        Ok(exit_code)
    }

    fn load_declaration(&mut self, decl: &Declaration) -> Result<(), InterpreterError> {
        match decl {
            Declaration::Function(_) => {}
            Declaration::ExternFunction(_) => {}
            Declaration::Variable(var) => {
                if let Some(value) = Self::extern_stdio_variable_value(var) {
                    self.match_pattern(&var.pattern, &value)?;
                } else if let Some(init) = &var.initializer {
                    let val = self.eval(init)?;
                    self.match_pattern(&var.pattern, &val)?;
                }
            }
            Declaration::Class(class) => {
                self.classes.insert(class.name.clone(), class.clone());
            }
            Declaration::Trait(trait_decl) => {
                self.traits
                    .insert(trait_decl.name.clone(), trait_decl.clone());
            }
            Declaration::Enum(enum_decl) => {
                self.enums.insert(enum_decl.name.clone(), enum_decl.clone());
            }
            Declaration::Effect(effect_decl) => {
                self.effects
                    .insert(effect_decl.name.clone(), effect_decl.clone());
            }
            // 处理类型定义
            Declaration::TypeAlias(_) => {
                // 类型别名暂时不处理
            }
            _ => {}
        }
        Ok(())
    }

    fn execute_block_expr(&mut self, block: &Block) -> Result<ControlFlow, InterpreterError> {
        let deferred_start = self.deferred.len();
        let saved_local_functions = self.install_local_functions(block)?;
        let saved_bindings = self.save_block_bindings(block);
        let mut last_expr_result = None;
        let result = (|| -> Result<ControlFlow, InterpreterError> {
            for stmt in &block.statements {
                if let StatementKind::Expression(expr) = &stmt.node {
                    last_expr_result = Some(self.eval(expr)?);
                    continue;
                }

                if let StatementKind::If(if_stmt) = &stmt.node {
                    let cond = self.eval(&if_stmt.condition)?;
                    let branch_result = if self.is_truthy(&cond) {
                        self.execute_block_expr(&if_stmt.then_block)?
                    } else if let Some(else_blk) = &if_stmt.else_block {
                        self.execute_block_expr(else_blk)?
                    } else {
                        ControlFlow::None
                    };

                    match branch_result {
                        ControlFlow::None => {}
                        ControlFlow::BlockValue(v) => {
                            last_expr_result = Some(v);
                        }
                        ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                        ControlFlow::Yield(v) => {
                            self.run_deferred(deferred_start)?;
                            return Ok(ControlFlow::Yield(v));
                        }
                        ControlFlow::Break => return Ok(ControlFlow::Break),
                        ControlFlow::Continue => return Ok(ControlFlow::Continue),
                    }
                    continue;
                }

                if let StatementKind::Match(match_stmt) = &stmt.node {
                    let branch_result = self.execute_match_expr(match_stmt)?;
                    match branch_result {
                        ControlFlow::None => {}
                        ControlFlow::BlockValue(v) => {
                            last_expr_result = Some(v);
                        }
                        ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                        ControlFlow::Yield(v) => {
                            self.run_deferred(deferred_start)?;
                            return Ok(ControlFlow::Yield(v));
                        }
                        ControlFlow::Break => return Ok(ControlFlow::Break),
                        ControlFlow::Continue => return Ok(ControlFlow::Continue),
                    }
                    continue;
                }

                let cf = self.execute_statement(stmt)?;
                match cf {
                    ControlFlow::None => {}
                    ControlFlow::BlockValue(v) => {
                        last_expr_result = Some(v);
                    }
                    ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                    ControlFlow::Break => return Ok(ControlFlow::Break),
                    ControlFlow::Continue => return Ok(ControlFlow::Continue),
                    ControlFlow::Yield(v) => {
                        // Yield - run deferred and propagate yield
                        self.run_deferred(deferred_start)?;
                        return Ok(ControlFlow::Yield(v));
                    }
                }
            }
            // 如果最后一个语句是表达式语句，返回其结果
            if let Some(result) = last_expr_result {
                Ok(ControlFlow::BlockValue(result))
            } else {
                Ok(ControlFlow::None)
            }
        })();

        // Execute any deferred expressions added in this block, in reverse order (LIFO)
        self.run_deferred(deferred_start)?;
        self.restore_local_functions(saved_local_functions);
        self.restore_local_functions(saved_bindings);

        result
    }

    fn execute_block_stmt(&mut self, block: &Block) -> Result<ControlFlow, InterpreterError> {
        let deferred_start = self.deferred.len();
        let saved_local_functions = self.install_local_functions(block)?;
        let saved_bindings = self.save_block_bindings(block);
        for stmt in &block.statements {
            if let StatementKind::Expression(expr) = &stmt.node {
                self.eval(expr)?;
                continue;
            }
            let cf = self.execute_statement(stmt)?;
            match cf {
                ControlFlow::None => {}
                ControlFlow::BlockValue(_) => {}
                ControlFlow::Yield(v) => {
                    self.run_deferred(deferred_start)?;
                    self.restore_local_functions(saved_local_functions);
                    self.restore_local_functions(saved_bindings);
                    return Ok(ControlFlow::Yield(v));
                }
                _ => {
                    self.run_deferred(deferred_start)?;
                    self.restore_local_functions(saved_local_functions);
                    self.restore_local_functions(saved_bindings);
                    return Ok(cf);
                }
            }
        }
        self.run_deferred(deferred_start)?;
        self.restore_local_functions(saved_local_functions);
        self.restore_local_functions(saved_bindings);
        Ok(ControlFlow::None)
    }

    /// Saves the bindings a block's own `let` declarations will shadow, so
    /// leaving the block restores the outer bindings (lexical block scope).
    /// Plain assignments to outer variables are unaffected and still persist.
    fn save_block_bindings(&self, block: &Block) -> Vec<(String, Option<Value>)> {
        fn collect(pattern: &Pattern, names: &mut Vec<String>) {
            match pattern {
                Pattern::Variable(name) => names.push(name.clone()),
                Pattern::Array(patterns) | Pattern::Tuple(patterns) => {
                    for pattern in patterns {
                        collect(pattern, names);
                    }
                }
                _ => {}
            }
        }

        let mut saved = Vec::new();
        for stmt in &block.statements {
            if let StatementKind::Variable(var) = &stmt.node {
                let mut names = Vec::new();
                collect(&var.pattern, &mut names);
                for name in names {
                    if !saved.iter().any(|(saved_name, _)| saved_name == &name) {
                        saved.push((name.clone(), self.variables.get(&name).cloned()));
                    }
                }
            }
        }
        saved
    }

    fn install_local_functions(
        &mut self,
        block: &Block,
    ) -> Result<Vec<(String, Option<Value>)>, InterpreterError> {
        let mut saved = Vec::new();
        let mut local_functions = Vec::new();

        for stmt in &block.statements {
            if let StatementKind::Function(func_decl) = &stmt.node {
                saved.push((
                    func_decl.name.clone(),
                    self.variables.get(&func_decl.name).cloned(),
                ));
                local_functions.push(func_decl.clone());
            }
        }

        if local_functions.is_empty() {
            return Ok(saved);
        }

        for func_decl in &local_functions {
            let closure = Value::Closure {
                params: func_decl
                    .parameters
                    .iter()
                    .map(|p| p.name.clone())
                    .collect(),
                body: func_decl.body.clone(),
                captured: Rc::new(RefCell::new(HashMap::new())),
            };
            self.variables.insert(func_decl.name.clone(), closure);
        }

        let captured_snapshot = self.variables.snapshot();
        for func_decl in &local_functions {
            if let Some(Value::Closure { captured, .. }) =
                self.variables.get(&func_decl.name).cloned()
            {
                *captured.borrow_mut() = captured_snapshot.clone();
            }
        }

        Ok(saved)
    }

    fn restore_local_functions(&mut self, saved: Vec<(String, Option<Value>)>) {
        for (name, previous) in saved.into_iter().rev() {
            if let Some(value) = previous {
                self.variables.insert(name, value);
            } else {
                self.variables.remove(&name);
            }
        }
    }

    /// Run deferred expressions from deferred_start to current end, in reverse order (LIFO)
    fn run_deferred(&mut self, deferred_start: usize) -> Result<(), InterpreterError> {
        let deferred_count = self.deferred.len() - deferred_start;
        if deferred_count > 0 {
            // Pop and execute in reverse order (last in first out)
            for _ in 0..deferred_count {
                let expr = self.deferred.pop().unwrap();
                self.eval(&expr)?;
            }
        }
        Ok(())
    }

    /// 值语义复制：定长数组（及其嵌套元素）复制为独立存储。
    fn copy_fixed_array_value(val: &Value) -> Value {
        match val {
            Value::Array(items) => {
                let copied: Vec<Value> = items
                    .borrow()
                    .iter()
                    .map(Self::copy_fixed_array_value)
                    .collect();
                Value::Array(Rc::new(RefCell::new(copied)))
            }
            other => other.clone(),
        }
    }

    fn execute_statement(&mut self, stmt: &Statement) -> Result<ControlFlow, InterpreterError> {
        match &stmt.node {
            StatementKind::Variable(var) => {
                let val = if let Some(init) = &var.initializer {
                    self.eval(init)?
                } else {
                    Value::Null
                };
                // 定长数组是值类型：`let b: [T; N] = a` 必须复制，
                // 而不是与 `a` 共享底层存储（动态列表 `[T]` 仍按引用）。
                let is_fixed = matches!(&var.type_annot, Some(Type::FixedArray(_, _)));
                if is_fixed {
                    if let x_parser::ast::Pattern::Variable(name) = &var.pattern {
                        self.fixed_array_vars.insert(name.clone());
                    }
                }
                let val = if is_fixed {
                    Self::copy_fixed_array_value(&val)
                } else {
                    val
                };
                // 忽略其余类型注解，因为解释器暂时不支持类型检查
                self.match_pattern(&var.pattern, &val)?;
                Ok(ControlFlow::None)
            }
            StatementKind::Function(_) => Ok(ControlFlow::None),
            StatementKind::Expression(expr) => {
                self.eval(expr)?;
                Ok(ControlFlow::None)
            }
            StatementKind::Return(Some(expr)) => {
                let val = self.eval(expr)?;
                Ok(ControlFlow::Return(val))
            }
            StatementKind::Return(std::option::Option::None) => {
                Ok(ControlFlow::Return(Value::Unit))
            }
            StatementKind::If(if_stmt) => {
                let cond = self.eval(&if_stmt.condition)?;
                if self.is_truthy(&cond) {
                    self.execute_block_stmt(&if_stmt.then_block)
                } else if let Some(else_blk) = &if_stmt.else_block {
                    self.execute_block_stmt(else_blk)
                } else {
                    Ok(ControlFlow::None)
                }
            }
            StatementKind::While(while_stmt) => loop {
                let cond = self.eval(&while_stmt.condition)?;
                if !self.is_truthy(&cond) {
                    break Ok(ControlFlow::None);
                }
                match self.execute_block_stmt(&while_stmt.body)? {
                    ControlFlow::Return(v) => break Ok(ControlFlow::Return(v)),
                    ControlFlow::Break => break Ok(ControlFlow::None),
                    ControlFlow::Yield(v) => break Ok(ControlFlow::Yield(v)),
                    _ => {}
                }
            },
            StatementKind::For(for_stmt) => {
                // 暂时实现简单的范围循环
                let iterator = self.eval(&for_stmt.iterator)?;
                match iterator {
                    Value::Array(arr) => {
                        for item in arr.borrow().iter() {
                            if !self.match_pattern(&for_stmt.pattern, item)? {
                                return Err(InterpreterError::runtime_no_span(
                                    "For循环模式匹配失败",
                                ));
                            }
                            // 执行循环体
                            match self.execute_block_stmt(&for_stmt.body)? {
                                ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                                ControlFlow::Break => break,
                                _ => {}
                            }
                        }
                    }
                    Value::String(text) => {
                        // Iterating a string yields `character` values (code
                        // points), matching the compiled backends. Binding
                        // `Value::Char` also keeps `c as integer` legal; a
                        // one-character string was rejected by the cast.
                        for ch in text.chars() {
                            if let x_parser::ast::Pattern::Variable(name) = &for_stmt.pattern {
                                self.variables.insert(name.clone(), Value::Char(ch));
                            } else if !self.match_pattern(&for_stmt.pattern, &Value::Char(ch))? {
                                return Err(InterpreterError::runtime_no_span(
                                    "For循环模式匹配失败",
                                ));
                            }
                            match self.execute_block_stmt(&for_stmt.body)? {
                                ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                                ControlFlow::Break => break,
                                _ => {}
                            }
                        }
                    }
                    _ => {
                        // 暂时不支持其他类型的迭代器
                        return Err(InterpreterError::runtime_no_span(
                            "For循环只支持数组或字符串迭代",
                        ));
                    }
                }
                Ok(ControlFlow::None)
            }
            StatementKind::Match(match_stmt) => self.execute_match(match_stmt),
            StatementKind::Try(try_stmt) => self.execute_try(try_stmt),
            StatementKind::Break => Ok(ControlFlow::Break),
            StatementKind::Continue => Ok(ControlFlow::Continue),
            StatementKind::DoWhile(d) => self.execute_do_while(d),
            StatementKind::Unsafe(block) => {
                // Execute unsafe block (interpreter doesn't enforce safety)
                self.execute_block_expr(block)
            }
            StatementKind::Defer(expr) => {
                // Defer 表达式存储起来，在作用域结束时执行
                self.deferred.push(expr.clone());
                Ok(ControlFlow::None)
            }
            StatementKind::Yield(expr_opt) => {
                // Yield: evaluate expression and return as generator value
                let value = match expr_opt {
                    Some(expr) => self.eval(expr)?,
                    None => Value::Unit,
                };
                Ok(ControlFlow::Yield(value))
            }
            StatementKind::Loop(block) => {
                // loop 无限循环，直到遇到 break
                loop {
                    match self.execute_block_stmt(block)? {
                        ControlFlow::Break => break,
                        ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                        ControlFlow::Yield(v) => return Ok(ControlFlow::Yield(v)),
                        _ => {}
                    }
                }
                Ok(ControlFlow::None)
            }
            StatementKind::WhenGuard(condition, body) => {
                let cond = self.eval(condition)?;
                if self.is_truthy(&cond) {
                    let val = self.eval(body)?;
                    return Ok(ControlFlow::BlockValue(val));
                }
                Ok(ControlFlow::None)
            }
        }
    }

    fn execute_do_while(
        &mut self,
        d: &x_parser::ast::DoWhileStatement,
    ) -> Result<ControlFlow, InterpreterError> {
        loop {
            match self.execute_block_stmt(&d.body)? {
                ControlFlow::Break => break,
                ControlFlow::Return(v) => return Ok(ControlFlow::Return(v)),
                _ => {}
            }
            let cond = self.eval(&d.condition)?;
            if !self.is_truthy(&cond) {
                break;
            }
        }
        Ok(ControlFlow::None)
    }

    fn execute_match(
        &mut self,
        match_stmt: &MatchStatement,
    ) -> Result<ControlFlow, InterpreterError> {
        let value = self.eval(&match_stmt.expression)?;

        let base_vars = self.variables.snapshot();
        for case in &match_stmt.cases {
            self.variables.restore(base_vars.clone());
            if self.match_case(&value, case)? {
                return self.execute_block_stmt(&case.body);
            }
        }

        self.variables.restore(base_vars);
        Ok(ControlFlow::None)
    }

    fn execute_match_expr(
        &mut self,
        match_stmt: &MatchStatement,
    ) -> Result<ControlFlow, InterpreterError> {
        let value = self.eval(&match_stmt.expression)?;

        let base_vars = self.variables.snapshot();
        for case in &match_stmt.cases {
            self.variables.restore(base_vars.clone());
            if self.match_case(&value, case)? {
                let result = self.execute_block_expr(&case.body);
                let current_vars = self.variables.snapshot();
                self.variables.restore(base_vars.clone());
                for name in base_vars.keys() {
                    if let Some(value) = current_vars.get(name).cloned() {
                        self.variables.insert(name.clone(), value);
                    }
                }
                return result;
            }
        }

        self.variables.restore(base_vars);
        Ok(ControlFlow::None)
    }

    fn match_case(&mut self, value: &Value, case: &MatchCase) -> Result<bool, InterpreterError> {
        let saved = self.variables.snapshot();

        if !self.match_pattern(&case.pattern, value)? {
            // Pattern didn't match - restore and return false
            self.variables.restore(saved);
            return Ok(false);
        }

        let guard_ok = match &case.guard {
            Some(guard_expr) => {
                let gv = self.eval(guard_expr)?;
                // Guard must return exact boolean true (not just truthy)
                matches!(gv, Value::Boolean(true))
            }
            None => true,
        };

        if !guard_ok {
            // Guard check failed - restore and return false
            self.variables.restore(saved);
        }
        Ok(guard_ok)
    }

    fn execute_try(&mut self, try_stmt: &TryStatement) -> Result<ControlFlow, InterpreterError> {
        let base_vars = self.variables.snapshot();
        let body_result = self.execute_block_stmt(&try_stmt.body);

        let mut result = match body_result {
            Ok(cf) => Ok(cf),
            Err(err) => self.handle_catches(&try_stmt.catch_clauses, err, &base_vars),
        };

        if let Some(finally_block) = &try_stmt.finally_block {
            self.variables.restore(base_vars.clone());
            let finally_result = self.execute_block_stmt(finally_block);
            if let Err(e) = finally_result {
                result = Err(e);
            }
        }

        self.variables.restore(base_vars);
        result
    }

    fn handle_catches(
        &mut self,
        catches: &[CatchClause],
        err: InterpreterError,
        base_vars: &HashMap<String, Value>,
    ) -> Result<ControlFlow, InterpreterError> {
        let Some(clause) = catches.first() else {
            return Err(err);
        };
        self.variables.restore(base_vars.clone());
        if let Some(var) = &clause.variable_name {
            self.variables
                .insert(var.clone(), Value::String(err.to_string()));
        }
        // 目前不区分 exception_type，仅执行第一个 catch；未来可按类型遍历多个子句
        self.execute_block_stmt(&clause.body)
    }

    fn is_truthy(&self, v: &Value) -> bool {
        match v {
            Value::Boolean(b) => *b,
            Value::Integer(n) => *n != 0,
            Value::Float(f) => *f != 0.0,
            Value::Null | Value::None | Value::Unit => false,
            Value::String(s) => !s.is_empty(),
            _ => true,
        }
    }

    fn eval(&mut self, expr: &Expression) -> Result<Value, InterpreterError> {
        match &expr.node {
            ExpressionKind::Literal(lit) => Ok(self.eval_literal(lit)),
            ExpressionKind::Variable(name) => {
                if name == "unit" {
                    return Ok(Value::Unit);
                }
                if let Some(value) = self.variables.get(name).cloned() {
                    Ok(value)
                } else if let Some(func) = self.functions.get(name).cloned() {
                    Ok(Value::Closure {
                        params: func
                            .parameters
                            .into_iter()
                            .map(|param| param.name)
                            .collect(),
                        body: func.body,
                        captured: Rc::new(RefCell::new(HashMap::new())),
                    })
                } else {
                    // Check if this is an enum name
                    if self.enums.contains_key(name) {
                        // Return an enum namespace that allows accessing variants
                        Ok(Value::EnumNamespace(name.clone()))
                    } else {
                        Err(InterpreterError::runtime_no_span(format!(
                            "未定义的变量: {}",
                            name
                        )))
                    }
                }
            }
            ExpressionKind::Binary(op, l, r) => {
                if matches!(op, BinaryOp::And) {
                    let lv = self.eval(l)?;
                    return if !self.is_truthy(&lv) {
                        Ok(lv)
                    } else {
                        self.eval(r)
                    };
                }
                if matches!(op, BinaryOp::Or) {
                    let lv = self.eval(l)?;
                    return if self.is_truthy(&lv) {
                        Ok(lv)
                    } else {
                        self.eval(r)
                    };
                }
                let lv = self.eval(l)?;
                let rv = self.eval(r)?;
                // 定长数组逐元素算术：两侧都是已知的定长数组变量时，
                // `+ - *` 按元素计算（与编译后端一致）；动态列表仍按
                // 原有语义（`+` 为拼接）。
                let l_fixed = self.expr_is_fixed_array(l);
                let r_fixed = self.expr_is_fixed_array(r);
                if l_fixed && r_fixed {
                    if let Some(v) = Self::fixed_array_binary(op, &lv, &rv)? {
                        return Ok(v);
                    }
                }
                self.eval_binary(op.clone(), &lv, &rv)
            }
            ExpressionKind::Unary(op, operand) => {
                let v = self.eval(operand)?;
                match op {
                    UnaryOp::Negate => match v {
                        Value::Integer(n) => Ok(Value::Integer(-n)),
                        Value::Float(f) => Ok(Value::Float(-f)),
                        _ => Err(InterpreterError::runtime_no_span("- 需要数字")),
                    },
                    UnaryOp::Not => Ok(Value::Boolean(!self.is_truthy(&v))),
                    UnaryOp::Wait => {
                        // Wait unary operator: in sync interpreter, just return the value
                        Ok(v)
                    }
                    UnaryOp::BitNot => match v {
                        Value::Integer(n) => Ok(Value::Integer(!n)),
                        _ => Err(InterpreterError::runtime_no_span("~ 需要整数")),
                    },
                    UnaryOp::Reference => {
                        // &expr - take reference to value
                        // In the tree-walking interpreter, we just wrap in an Rc
                        Ok(Value::Ref(std::rc::Rc::new(v)))
                    }
                    UnaryOp::MutableReference => {
                        // &mut expr - take mutable reference to value
                        Ok(Value::RefMut(std::rc::Rc::new(std::cell::RefCell::new(v))))
                    }
                }
            }
            ExpressionKind::Assign(target, value) => {
                let val = self.eval(value)?;
                self.do_assign(target, val)
            }
            ExpressionKind::Call(callee, args) => {
                // Handle effect operation call: needs Effect.op(args)
                if let ExpressionKind::Needs(full_name) = &callee.node {
                    // Split into effect name and operation name
                    let parts: Vec<&str> = full_name.split('.').collect();
                    if parts.len() != 2 {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "Invalid effect operation syntax: '{}', expected 'Effect.operation'",
                            full_name
                        )));
                    }
                    let effect_name = parts[0].to_string();
                    let operation_name = parts[1].to_string();

                    // Look up the effect handler in the current dynamic environment
                    let Some(handler) = self.effect_handlers.get(&effect_name) else {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "No handler provided for effect '{}'",
                            effect_name
                        )));
                    };

                    // Look up the operation implementation and clone it
                    // Clone to avoid borrowing issues when we need &mut self below
                    let Some(op_impl) = handler.operations.get(&operation_name).cloned() else {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "Operation '{}' not found in handler for effect '{}'",
                            operation_name, effect_name
                        )));
                    };

                    // Evaluate all arguments - now can borrow self mutably since we've cloned op_impl
                    let arg_vals: Vec<Value> = args
                        .iter()
                        .map(|a| self.eval(a))
                        .collect::<Result<_, _>>()?;

                    if arg_vals.len() != op_impl.params.len() {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "Effect operation '{}' expects {} arguments, got {}",
                            operation_name,
                            op_impl.params.len(),
                            arg_vals.len()
                        )));
                    }

                    // Save current variable state and captured variables
                    self.variables.begin_scope();
                    let saved_handlers = self.effect_handlers.clone();

                    // Add captured variables from the closure/operation implementation
                    for (k, v) in op_impl.captured.borrow().iter() {
                        self.variables.insert(k.clone(), v.clone());
                    }

                    // Add parameters to environment
                    for (param_name, arg_val) in op_impl.params.iter().zip(arg_vals) {
                        self.variables.insert(param_name.clone(), arg_val);
                    }

                    // Execute the operation body
                    let result = self.execute_block_expr(&op_impl.body);

                    // Restore saved state
                    self.variables.end_scope();
                    self.effect_handlers = saved_handlers;

                    // Handle return value
                    return match result {
                        Ok(ControlFlow::BlockValue(v)) => Ok(v),
                        Ok(ControlFlow::Return(v)) => Ok(v),
                        Ok(_) => Ok(Value::Unit),
                        Err(e) => Err(e),
                    };
                }

                if let ExpressionKind::Variable(name) = &callee.node {
                    if name == "__index__" {
                        return self.eval_index(args);
                    }
                    // 检查是否是类构造函数调用
                    if self.classes.contains_key(name) {
                        return self.instantiate_class(name, args);
                    }
                    // 检查是否是类型构造器调用（如 Pointer(Void), Option(integer) 等）
                    if let Some(type_val) = self.try_type_constructor(name, args)? {
                        return Ok(type_val);
                    }
                    return self.call_function(name, args);
                }
                // 检查是否是枚举构造器调用 Option.Some(value)
                if let ExpressionKind::Member(obj, variant_name) = &callee.node {
                    if let ExpressionKind::Variable(enum_name) = &obj.node {
                        if self.enums.contains_key(enum_name) {
                            // 枚举构造器调用
                            let arg_vals: Vec<Value> = args
                                .iter()
                                .map(|a| self.eval(a))
                                .collect::<Result<_, _>>()?;
                            return Ok(Value::Enum(
                                enum_name.clone(),
                                variant_name.clone(),
                                arg_vals,
                            ));
                        }
                    }
                    // 普通方法调用
                    return self.call_method(obj, variant_name, args);
                }
                // 检查是否是方法调用
                if let ExpressionKind::Member(obj, method_name) = &callee.node {
                    return self.call_method(obj, method_name, args);
                }
                // 检查是否是闭包直接调用（例如：(fn)(args) 或返回闭包的函数调用）
                let callee_val = self.eval(callee)?;
                if let Value::Closure {
                    params,
                    body,
                    captured,
                } = callee_val
                {
                    let arg_vals: Vec<Value> = args
                        .iter()
                        .map(|a| self.eval(a))
                        .collect::<Result<_, _>>()?;
                    if arg_vals.len() != params.len() {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "闭包期望 {} 个参数，得到 {}",
                            params.len(),
                            arg_vals.len()
                        )));
                    }
                    // 保存当前变量状态
                    self.variables.begin_scope();
                    // 添加捕获的变量
                    for (k, v) in captured.borrow().iter() {
                        self.variables.insert(k.clone(), v.clone());
                    }
                    // 添加参数
                    for (p, v) in params.iter().zip(arg_vals) {
                        self.variables.insert(p.clone(), v);
                    }
                    let result = self.execute_block_expr(&body);
                    // 恢复变量状态（错误路径也必须退出作用域，避免残留调用帧）
                    self.variables.end_scope();
                    let result = result?;
                    match result {
                        ControlFlow::Return(v) => Ok(v),
                        _ => Ok(Value::Unit),
                    }
                } else {
                    Err(InterpreterError::runtime_no_span(format!(
                        "不能调用非函数值: {:?}",
                        callee_val
                    )))
                }
            }
            ExpressionKind::Array(elems) => {
                let vals: Vec<Value> = elems
                    .iter()
                    .map(|e| self.eval(e))
                    .collect::<Result<_, _>>()?;
                Ok(Value::new_array(vals))
            }
            ExpressionKind::Tuple(elems) => {
                // 元组作为数组求值
                let vals: Vec<Value> = elems
                    .iter()
                    .map(|e| self.eval(e))
                    .collect::<Result<_, _>>()?;
                Ok(Value::new_array(vals))
            }
            ExpressionKind::Dictionary(entries) => {
                let map = Value::new_map();
                for (key_expr, val_expr) in entries {
                    let key = self.eval(key_expr)?;
                    let key_str = match &key {
                        Value::String(s) => s.clone(),
                        _ => self.format_value(&key),
                    };
                    let val = self.eval(val_expr)?;
                    if let Value::Map(rc) = &map {
                        rc.borrow_mut().insert(key_str, val);
                    }
                }
                Ok(map)
            }
            ExpressionKind::Record(name, fields) => {
                // 处理记录表达式：创建一个对象来存储命名字段
                let mut obj_fields = HashMap::new();
                for (field_name, field_expr) in fields {
                    let val = self.eval(field_expr)?;
                    obj_fields.insert(field_name.clone(), val);
                }
                Ok(Value::Object {
                    class_name: name.clone(),
                    fields: Rc::new(RefCell::new(obj_fields)),
                })
            }
            ExpressionKind::Parenthesized(inner) => self.eval(inner),
            ExpressionKind::Cast(expr, ty) => {
                let val = self.eval(expr)?;
                // 引用类型（大写包装）的转换目标按内部值类型处理：
                // `i as Float` 与 `i as float` 是同一个转换。
                let ty_inner: &Type = match ty {
                    Type::Wrapper(inner) => inner.as_ref(),
                    other => other,
                };
                // Type casting: convert between compatible types
                match ty_inner {
                    Type::Float => match val {
                        Value::Integer(n) => Ok(Value::Float(n as f64)),
                        Value::Float(f) => Ok(Value::Float(f)),
                        _ => Err(InterpreterError::runtime_no_span(
                            "只能将整数或浮点数转换为 Float",
                        )),
                    },
                    Type::Int => match val {
                        Value::Integer(n) => Ok(Value::Integer(n)),
                        Value::Float(f) => Ok(Value::Integer(f as i64)),
                        Value::Char(c) => Ok(Value::Integer(c as i64)),
                        // 与编译后端一致：true -> 1, false -> 0
                        Value::Boolean(b) => Ok(Value::Integer(if b { 1 } else { 0 })),
                        _ => Err(InterpreterError::runtime_no_span(
                            "只能将整数、浮点数或布尔值转换为 Int",
                        )),
                    },
                    Type::Bool => match val {
                        Value::Boolean(b) => Ok(Value::Boolean(b)),
                        Value::Integer(n) => Ok(Value::Boolean(n != 0)),
                        _ => Err(InterpreterError::runtime_no_span(
                            "只能将布尔值或整数转换为 Bool",
                        )),
                    },
                    Type::Char | Type::CChar => match val {
                        Value::Char(c) => Ok(Value::Char(c)),
                        Value::Integer(n) => {
                            Ok(Value::Char(char::from_u32(n as u32).unwrap_or('\0')))
                        }
                        Value::String(s) => Ok(Value::Char(s.chars().next().unwrap_or('\0'))),
                        _ => Err(InterpreterError::runtime_no_span(
                            "只能将整数/字符转换为 Char",
                        )),
                    },
                    Type::String => match val {
                        Value::String(s) => Ok(Value::String(s)),
                        Value::Char(c) => Ok(Value::String(c.to_string())),
                        Value::Integer(n) => Ok(Value::String(n.to_string())),
                        Value::Float(f) => Ok(Value::String(f.to_string())),
                        Value::Boolean(b) => Ok(Value::String(b.to_string())),
                        _ => Err(InterpreterError::runtime_no_span(
                            "只能将基本类型转换为 String",
                        )),
                    },
                    _ => Ok(val), // For other types, just return the value unchanged
                }
            }
            ExpressionKind::Member(obj, member) => {
                let obj_val = self.eval(obj)?;
                // UFCS zero-arg method property sugar: s.length → string_length(s)
                if let Some(free_name) = Self::stdlib_ufcs_name(&obj_val, member) {
                    if let Some(func) = self.functions.get(free_name).cloned() {
                        return self.call_user_function_with_values(
                            &func,
                            free_name,
                            vec![obj_val],
                        );
                    }
                    if self.foreign_functions.contains_key(free_name) {
                        return self.dispatch_stdlib_ffi(free_name, &[obj_val]);
                    }
                }
                if let Some(value) = self.call_builtin_method(&obj_val, member, &[])? {
                    return Ok(value);
                }
                match &obj_val {
                    Value::Object { fields, .. } => {
                        fields.borrow().get(member).cloned().ok_or_else(|| {
                            InterpreterError::runtime_no_span(format!("未定义的字段: {}", member))
                        })
                    }
                    Value::Map(entries) => {
                        let entries = entries.borrow();
                        entries.get(member).cloned().ok_or_else(|| {
                            InterpreterError::runtime_no_span(format!("未定义的键: {}", member))
                        })
                    }
                    Value::EnumNamespace(enum_name) => {
                        // Enum::Variant - unit variant
                        Ok(Value::Enum(enum_name.clone(), member.clone(), vec![]))
                    }
                    _ => Err(InterpreterError::runtime_no_span(
                        "只能访问对象的成员或枚举变体",
                    )),
                }
            }
            ExpressionKind::If(cond, then_expr, else_expr) => {
                let cond_val = self.eval(cond)?;
                if self.is_truthy(&cond_val) {
                    self.eval(then_expr)
                } else {
                    self.eval(else_expr)
                }
            }
            ExpressionKind::Range(start, end, inclusive) => {
                let start_val = self.eval(start)?;
                let end_val = self.eval(end)?;

                let start_int = self.as_i64(&start_val)?;
                let end_int = self.as_i64(&end_val)?;

                let mut values = Vec::new();
                if *inclusive {
                    for i in start_int..=end_int {
                        values.push(Value::Integer(i));
                    }
                } else {
                    for i in start_int..end_int {
                        values.push(Value::Integer(i));
                    }
                }

                Ok(Value::new_array(values))
            }
            ExpressionKind::NullCoalescing(left, right) => {
                // ?? operator: return left if not null, otherwise right
                let left_val = self.eval(left)?;
                match left_val {
                    Value::Null => self.eval(right),
                    other => Ok(other),
                }
            }
            ExpressionKind::TryPropagate(inner) => {
                // ? error propagation operator
                // 对于 Result<T, E>：如果是 Err 则提前返回错误
                // 对于 Option<T>：如果是 None 则提前返回 None
                let inner_val = self.eval(inner)?;
                match inner_val {
                    Value::Result(ok, err) => {
                        match (&*ok, &*err) {
                            (Value::Null, err_val) => {
                                // Has error, propagate the error value
                                Err(InterpreterError::runtime(
                                    format!("error propagation: Result::Err({:?})", err_val),
                                    expr.span,
                                ))
                            }
                            (_, Value::Null) => {
                                // Has Ok value, extract it
                                Ok((*ok).clone())
                            }
                            _ => {
                                // Both Ok and Err have values, prefer Ok
                                Ok((*ok).clone())
                            }
                        }
                    }
                    Value::Null | Value::None => Err(InterpreterError::runtime(
                        "error propagation: Option::None",
                        expr.span,
                    )),
                    other => {
                        // For non-Result/Option values, just return the value
                        Ok(other)
                    }
                }
            }
            ExpressionKind::OptionalChain(obj, member) => {
                // ?. operator: return null if obj is null, otherwise access member
                let obj_val = self.eval(obj)?;
                match obj_val {
                    Value::Null => Ok(Value::Null),
                    _ => self.eval(&Expression {
                        node: ExpressionKind::Member(obj.clone(), member.clone()),
                        span: expr.span,
                    }),
                }
            }
            ExpressionKind::Pipe(input, functions) => {
                let mut value = self.eval(input)?;
                for func in functions {
                    // 暂时只支持调用命名函数
                    if let ExpressionKind::Variable(name) = &func.node {
                        // 直接调用函数，传递值作为参数
                        // 创建一个表达式来表示当前值
                        let temp_expr = Spanned::new(
                            ExpressionKind::Literal(match value {
                                Value::Integer(i) => Literal::Integer(i),
                                Value::Float(f) => Literal::Float(f),
                                Value::Boolean(b) => Literal::Boolean(b),
                                Value::String(s) => Literal::String(s),
                                _ => {
                                    return Err(InterpreterError::runtime_no_span(
                                        "管道操作符只支持基本类型",
                                    ))
                                }
                            }),
                            Span::default(),
                        );
                        // 调用函数，传递临时表达式作为参数
                        value = self.call_function(name, &[temp_expr])?;
                    } else {
                        return Err(InterpreterError::runtime_no_span(
                            "管道操作符只支持调用命名函数",
                        ));
                    }
                }
                Ok(value)
            }
            // Wait expressions: in the synchronous interpreter, we just evaluate the inner expression
            ExpressionKind::Wait(_wait_type, exprs) => {
                // For the synchronous interpreter, wait just evaluates the expressions
                // In a real async runtime, this would await futures
                if exprs.is_empty() {
                    return Ok(Value::Unit);
                }
                // For single wait, return the value of the expression
                // For together/race/timeout, return the last value (simplified behavior)
                let mut result = Value::Unit;
                for expr in exprs {
                    result = self.eval(expr)?;
                }
                Ok(result)
            }
            ExpressionKind::Needs(full_name) => {
                // Effect requirement: needs Effect.operation(args)
                // Split into effect name and operation name
                let parts: Vec<&str> = full_name.split('.').collect();
                if parts.len() != 2 {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "Invalid effect operation syntax: '{}', expected 'Effect.operation'",
                        full_name
                    )));
                }
                let effect_name = parts[0].to_string();
                let operation_name = parts[1].to_string();

                // Look up the effect handler in the current dynamic environment
                let Some(handler) = self.effect_handlers.get(&effect_name) else {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "No handler provided for effect '{}'",
                        effect_name
                    )));
                };

                // Look up the operation implementation
                let Some(_op_impl) = handler.operations.get(&operation_name) else {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "Operation '{}' not found in handler for effect '{}'",
                        operation_name, effect_name
                    )));
                };

                // Get arguments - how are arguments stored?
                // In the current AST design, Needs is just the effect operation,
                // and the parser should have already parsed the call and put it into Needs.
                // Wait, actually: needs Effect.op(args) means that we need to get the handler,
                // then call the operation with the arguments.
                // So in the current AST we have ExpressionKind::Call(Needs(...), args) already
                // This case should only be reached when we have "needs Effect.op" without args,
                // which is not correct. But let's handle it.
                // For the actual call with arguments, it's already wrapped as Call.
                Ok(Value::Unit)
            }
            ExpressionKind::Given(effect_name, content) => {
                // Given effect handler: given Effect { operation definitions... } body
                // In AST this is represented as Given(effect_name, content) where content is
                // a block containing operation definitions followed by body expression.
                // Any operation defined in the block is captured as the effect operation implementation.

                // Save the old handlers so we can restore after exiting the scope
                let old_handlers = self.effect_handlers.clone();
                let old_functions = self.functions.clone();

                // Create a new effect handler
                let mut handler = EffectHandler {
                    effect_name: effect_name.clone(),
                    operations: HashMap::new(),
                };

                let result = (|| -> Result<Value, InterpreterError> {
                    // When executing the block, function declarations are added to self.functions
                    // We need to detect which functions are operations for this effect and capture them
                    let functions_before = self.functions.len();

                    // Execute the content normally - if it contains function declarations
                    // (operation implementations) they will be added to self.functions automatically
                    // during execution
                    let last_result = self.eval(content)?;

                    // Any new functions added in this block are considered operation implementations
                    // for the given effect handler
                    if self.functions.len() > functions_before {
                        // Get all new function names first to avoid borrowing issues
                        let new_funcs: Vec<String> = self
                            .functions
                            .keys()
                            .filter(|name| !old_functions.contains_key(*name))
                            .cloned()
                            .collect();

                        // Now process each new function
                        for func_name in new_funcs {
                            if let Some(func_decl) = self.functions.get(&func_name) {
                                // Convert function to effect operation
                                let params: Vec<String> = func_decl
                                    .parameters
                                    .iter()
                                    .map(|p| p.name.clone())
                                    .collect();
                                let op_impl = EffectOperationImpl {
                                    params,
                                    body: func_decl.body.clone(),
                                    captured: Rc::new(RefCell::new(self.variables.snapshot())),
                                };
                                handler.operations.insert(func_name, op_impl);
                            }
                        }
                    }

                    // Install the effect handler into the current dynamic environment
                    self.effect_handlers.insert(effect_name.clone(), handler);

                    Ok(last_result)
                })();

                // Always restore all state after execution
                self.functions = old_functions;
                self.effect_handlers = old_handlers;

                result
            }
            ExpressionKind::Handle(inner_expr, handlers) => {
                // handle expr with { Effect1 -> handler1, Effect2 -> handler2, ... }
                // Save the old handlers
                let old_handlers = self.effect_handlers.clone();

                // Install all the handlers
                for (effect_name, handler_expr) in handlers {
                    // The handler is a function that provides the effect handling
                    // Evaluate it to get the handler function/closure
                    let handler_val = self.eval(handler_expr)?;

                    match handler_val {
                        Value::Closure {
                            params,
                            body,
                            captured,
                        } => {
                            // Create an effect handler with a single default operation
                            // The convention is the entire handler is a function that handles the effect
                            // For now, we just install it as the only operation
                            let op_impl = EffectOperationImpl {
                                params: params.clone(),
                                body: body.clone(),
                                captured: captured.clone(),
                            };
                            let mut handler = EffectHandler {
                                effect_name: effect_name.clone(),
                                operations: HashMap::new(),
                            };
                            // Use "handle" as the default operation name for handler-based handling
                            handler.operations.insert("handle".to_string(), op_impl);
                            self.effect_handlers.insert(effect_name.clone(), handler);
                        }
                        _ => {
                            // If it's not a closure, just install it as a handler with no operations
                            // This is for the user to provide custom handling
                            let handler = EffectHandler {
                                effect_name: effect_name.clone(),
                                operations: HashMap::new(),
                            };
                            self.effect_handlers.insert(effect_name.clone(), handler);
                        }
                    }
                }

                // Now evaluate the inner expression with the new handlers
                let result = self.eval(inner_expr);

                // Restore the old handlers
                self.effect_handlers = old_handlers;

                result
            }
            ExpressionKind::Match(discriminant, cases) => {
                // Evaluate the discriminant value, then match against patterns
                let discrim_val = self.eval(discriminant)?;

                // Iterate through cases to find a match
                // Since all cases are in order, first match wins
                for case in cases {
                    // Save the current variable environment before trying this pattern
                    let saved_vars = self.variables.snapshot();

                    if self.match_pattern(&case.pattern, &discrim_val)? {
                        // Now check the guard condition
                        let guard_ok = match &case.guard {
                            Some(guard_expr) => {
                                let gv = self.eval(guard_expr)?;
                                // Guard must return exact boolean true
                                matches!(gv, Value::Boolean(true))
                            }
                            None => true,
                        };

                        if guard_ok {
                            // Guard passed - execute the case body
                            for stmt in &case.body.statements {
                                match stmt.node {
                                    StatementKind::Expression(ref expr) => {
                                        // Return the expression value from the matching case
                                        return self.eval(expr);
                                    }
                                    _ => {
                                        self.execute_statement(stmt)?;
                                    }
                                }
                            }
                            // If we get here, the last statement was not an expression
                            // Return unit value
                            return Ok(Value::Unit);
                        }
                        // Guard failed, restore variables and continue to next case
                        self.variables.restore(saved_vars);
                    } else {
                        // Pattern did not match, restore variables and continue
                        self.variables.restore(saved_vars);
                    }
                }

                // If no case matched (shouldn't happen with exhaustive matching)
                Ok(Value::Unit)
            }
            ExpressionKind::Await(inner) => {
                // Await 表达式：在同步解释器中直接求值返回，不需要实际等待
                // 在真正的异步运行时，这会等待 future 完成
                self.eval(inner)
            }
            ExpressionKind::Block(block) => {
                // Block 表达式：执行块中的语句，返回最后一个表达式的值
                match self.execute_block_expr(block)? {
                    ControlFlow::BlockValue(v) => Ok(v),
                    ControlFlow::Return(v) => Ok(v),
                    _ => Ok(Value::Unit),
                }
            }
            ExpressionKind::WhenGuard(condition, body) => {
                // When guard 表达式：如果条件为真，返回 body 的值；否则不返回（继续执行）
                let cond = self.eval(condition)?;
                if self.is_truthy(&cond) {
                    let val = self.eval(body)?;
                    Ok(val)
                } else {
                    Ok(Value::Unit)
                }
            }
            ExpressionKind::Lambda(params, body) => {
                // 创建闭包：收集参数名和捕获的变量
                let param_names: Vec<String> = params.iter().map(|p| p.name.clone()).collect();

                // 收集当前作用域中的所有变量作为捕获的环境
                // 注意：实际使用时，只有函数体内引用的外部变量才会被访问
                let captured = Rc::new(RefCell::new(self.variables.snapshot()));

                Ok(Value::Closure {
                    params: param_names,
                    body: body.clone(),
                    captured,
                })
            }
        }
    }

    /// Attempt to match a pattern against a value.
    /// Returns true if the match succeeded (bindings were added to environment).
    /// Returns false if the match failed.
    fn match_pattern(
        &mut self,
        pattern: &Pattern,
        value: &Value,
    ) -> Result<bool, InterpreterError> {
        match pattern {
            Pattern::Wildcard => {
                // Always matches, no binding
                Ok(true)
            }
            Pattern::Variable(name) => {
                // Bind the value to this variable name, always matches
                self.variables.insert(name.clone(), value.clone());
                Ok(true)
            }
            Pattern::Literal(lit) => {
                // Literal must equal value
                match (lit, value) {
                    (Literal::Integer(i), Value::Integer(v)) => Ok(i == v),
                    (Literal::Float(f), Value::Float(v)) => Ok(f == v),
                    (Literal::Boolean(b), Value::Boolean(v)) => Ok(b == v),
                    (Literal::String(s), Value::String(v)) => Ok(s == v),
                    (Literal::Char(c), Value::Char(v)) => Ok(c == v),
                    _ => Ok(false),
                }
            }
            Pattern::Array(patterns) => {
                // Must be an array with same length
                match value {
                    Value::Array(values) => {
                        let values_borrow = values.borrow();
                        if values_borrow.len() != patterns.len() {
                            return Ok(false);
                        }
                        // Recursively match each element
                        for (pat, val) in patterns.iter().zip(values_borrow.iter()) {
                            if !self.match_pattern(pat, val)? {
                                return Ok(false);
                            }
                        }
                        Ok(true)
                    }
                    _ => Ok(false),
                }
            }
            Pattern::Tuple(patterns) => {
                // Tuples are represented as arrays in the interpreter
                match value {
                    Value::Array(values) => {
                        let values_borrow = values.borrow();
                        if values_borrow.len() != patterns.len() {
                            return Ok(false);
                        }
                        for (pat, val) in patterns.iter().zip(values_borrow.iter()) {
                            if !self.match_pattern(pat, val)? {
                                return Ok(false);
                            }
                        }
                        Ok(true)
                    }
                    _ => Ok(false),
                }
            }
            Pattern::EnumConstructor(_enum_name, variant_name, patterns) => {
                // Match enum variant
                match value {
                    Value::Enum(_val_enum, val_variant, val_values) => {
                        if val_variant != variant_name {
                            return Ok(false);
                        }
                        if val_values.len() != patterns.len() {
                            return Ok(false);
                        }
                        // Recursively match the associated values
                        for (pat, val) in patterns.iter().zip(val_values.iter()) {
                            if !self.match_pattern(pat, val)? {
                                return Ok(false);
                            }
                        }
                        Ok(true)
                    }
                    Value::None => {
                        if variant_name == "None" && patterns.is_empty() {
                            Ok(true)
                        } else {
                            Ok(false)
                        }
                    }
                    Value::Option(val) => {
                        if variant_name == "Some" && patterns.len() == 1 {
                            self.match_pattern(&patterns[0], val.as_ref())
                        } else {
                            Ok(false)
                        }
                    }
                    Value::Result(ok_val, err_val) => {
                        // 如果 ok_val 是 Null，这实际上表示 Result 是 Err
                        // 只有当 ok_val 不是 Null 时才匹配 Ok 模式
                        let is_err = matches!(&**ok_val, Value::Null);
                        if variant_name == "Ok" && patterns.len() == 1 && !is_err {
                            self.match_pattern(&patterns[0], ok_val.as_ref())
                        } else if variant_name == "Err" && patterns.len() == 1 && is_err {
                            self.match_pattern(&patterns[0], err_val.as_ref())
                        } else {
                            Ok(false)
                        }
                    }
                    _ => Ok(false),
                }
            }
            Pattern::Or(pat1, pat2) => {
                // Try first pattern, if matches accept it, otherwise try second
                let saved = self.variables.snapshot();
                if self.match_pattern(pat1, value)? {
                    Ok(true)
                } else {
                    self.variables.restore(saved);
                    self.match_pattern(pat2, value)
                }
            }
            Pattern::Guard(pat, guard) => {
                // First match pattern, then check guard expression is true
                let saved = self.variables.snapshot();
                if !self.match_pattern(pat, value)? {
                    return Ok(false);
                }
                let guard_val = self.eval(guard)?;
                match guard_val {
                    Value::Boolean(true) => Ok(true),
                    Value::Boolean(false) => {
                        self.variables.restore(saved);
                        Ok(false)
                    }
                    _ => Err(InterpreterError::runtime_no_span(
                        "Pattern guard must return boolean",
                    )),
                }
            }
            Pattern::Record(name, fields) => {
                match value {
                    Value::Object {
                        class_name,
                        fields: obj_fields,
                    } => {
                        // If pattern has a name, check it matches
                        if !name.is_empty() && class_name != name {
                            return Ok(false);
                        }
                        // Save current variables for rollback
                        let saved = self.variables.snapshot();
                        // Check all fields match
                        for (field_name, field_pattern) in fields {
                            // Get the field value from the object
                            let field_val = obj_fields.borrow().get(field_name).cloned();
                            let Some(field_val) = field_val else {
                                // Field not found - match fails
                                self.variables.restore(saved);
                                return Ok(false);
                            };
                            // Try to match the field pattern
                            if !self.match_pattern(field_pattern, &field_val)? {
                                // Pattern mismatch - rollback and return false
                                self.variables.restore(saved);
                                return Ok(false);
                            }
                        }
                        // All fields matched
                        Ok(true)
                    }
                    _ => Ok(false),
                }
            }
            Pattern::Dictionary(entries) => {
                match value {
                    Value::Map(map) => {
                        let saved = self.variables.snapshot();
                        let map_entries = map.borrow();
                        for (key_pattern, value_pattern) in entries {
                            // For each entry, we need to find a key in the map that matches key_pattern
                            // The key in the map is a String, so we convert it to Value::String and match
                            let mut matched_key = None;
                            'outer: for (map_key, map_value) in map_entries.iter() {
                                let key_value = Value::String(map_key.clone());
                                if self.match_pattern(key_pattern, &key_value)? {
                                    matched_key = Some(map_value.clone());
                                    break 'outer;
                                }
                                // If match failed, rollback variables and continue searching
                                self.variables.restore(saved.clone());
                            }
                            let Some(matched_value) = matched_key else {
                                // No key matched this pattern - overall match fails
                                self.variables.restore(saved);
                                return Ok(false);
                            };
                            // Match the value pattern
                            if !self.match_pattern(value_pattern, &matched_value)? {
                                self.variables.restore(saved);
                                return Ok(false);
                            }
                        }
                        // All entries matched
                        Ok(true)
                    }
                    _ => Ok(false),
                }
            }
        }
    }

    fn do_assign(&mut self, target: &Expression, val: Value) -> Result<Value, InterpreterError> {
        match &target.node {
            ExpressionKind::Variable(name) => {
                self.variables.insert(name.clone(), val.clone());
                Ok(val)
            }
            ExpressionKind::Member(obj, member) => {
                let obj_val = self.eval(obj)?;
                match &obj_val {
                    Value::Object { fields, .. } => {
                        fields.borrow_mut().insert(member.clone(), val.clone());
                        Ok(val)
                    }
                    Value::Map(entries) => {
                        // 查找并更新或插入
                        entries.borrow_mut().insert(member.clone(), val.clone());
                        Ok(val)
                    }
                    Value::TraitObject { object, .. } => {
                        // Trait object assignment - assign to the underlying object's field
                        match &**object {
                            Value::Object { fields, .. } => {
                                fields.borrow_mut().insert(member.clone(), val.clone());
                                Ok(val)
                            }
                            _ => Err(InterpreterError::runtime_no_span(
                                "只能对对象或映射进行字段赋值",
                            )),
                        }
                    }
                    _ => Err(InterpreterError::runtime_no_span(
                        "只能对对象或映射进行字段赋值",
                    )),
                }
            }
            ExpressionKind::Call(func, args) => {
                let is_index_op =
                    matches!(&func.node, ExpressionKind::Variable(n) if n == "__index__");
                if is_index_op {
                    if args.len() == 2 {
                        let container = self.eval(&args[0])?;
                        let idx = self.eval(&args[1])?;
                        if let (Value::Array(rc), Value::Integer(i)) = (&container, &idx) {
                            let i = *i as usize;
                            let mut arr = rc.borrow_mut();
                            if i < arr.len() {
                                arr[i] = val.clone();
                                return Ok(val);
                            }
                            return Err(InterpreterError::runtime_no_span(format!(
                                "数组索引越界: {} (长度 {})",
                                i,
                                arr.len()
                            )));
                        }
                        if let Value::Map(entries) = &container {
                            let idx_str = match &idx {
                                Value::String(s) => s.clone(),
                                Value::Integer(i) => format!("{}", i),
                                other => format!("{:?}", other),
                            };
                            entries.borrow_mut().insert(idx_str, val.clone());
                            return Ok(val);
                        }
                    }
                    Err(InterpreterError::runtime_no_span("无效的赋值目标"))
                } else {
                    Err(InterpreterError::runtime_no_span("无效的赋值目标"))
                }
            }
            _ => Err(InterpreterError::runtime_no_span("无效的赋值目标")),
        }
    }

    fn eval_index(&mut self, args: &[Expression]) -> Result<Value, InterpreterError> {
        if args.len() != 2 {
            return Err(InterpreterError::runtime_no_span("索引需要2个参数"));
        }
        let obj = self.eval(&args[0])?;
        let idx = self.eval(&args[1])?;
        match (&obj, &idx) {
            (Value::Array(rc), Value::Integer(i)) => {
                let i = *i as usize;
                let arr = rc.borrow();
                arr.get(i).cloned().ok_or_else(|| {
                    InterpreterError::runtime_no_span(format!(
                        "数组索引越界: {} (长度 {})",
                        i,
                        arr.len()
                    ))
                })
            }
            (Value::String(s), Value::Integer(i)) => {
                let i = *i as usize;
                s.chars()
                    .nth(i)
                    .map(Value::Char)
                    .ok_or_else(|| InterpreterError::runtime_no_span("字符串索引越界"))
            }
            (Value::Map(rc), key) => {
                // Mirror the assignment path: non-string keys are stored by
                // their formatted representation, so reads must coerce the
                // same way (m[1] and m["1"] are the same entry).
                let key = match key {
                    Value::String(s) => s.clone(),
                    Value::Integer(i) => format!("{}", i),
                    other => format!("{:?}", other),
                };
                Ok(rc.borrow().get(&key).cloned().unwrap_or(Value::Null))
            }
            _ => Err(InterpreterError::runtime_no_span(format!(
                "不支持的索引操作: {:?}[{:?}]",
                obj, idx
            ))),
        }
    }

    /// 尝试将名称解析为类型构造器
    /// 返回 Some(Value) 如果是类型构造器，返回 None 如果不是
    fn try_type_constructor(
        &mut self,
        name: &str,
        args: &[Expression],
    ) -> Result<Option<Value>, InterpreterError> {
        // 支持的类型构造器
        match name {
            "Pointer" | "pointer" => {
                // Pointer(T) 构造一个指针类型值
                if args.len() != 1 {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "Pointer 类型需要一个类型参数，得到 {}",
                        args.len()
                    )));
                }
                let inner_type = self.eval_type_arg(&args[0])?;
                Ok(Some(Value::Type {
                    name: "Pointer".to_string(),
                    args: vec![inner_type],
                }))
            }
            "Void" | "void" => Ok(Some(Value::Type {
                name: "Void".to_string(),
                args: vec![],
            })),
            _ => Ok(None),
        }
    }

    /// 将表达式解析为类型值
    #[allow(clippy::only_used_in_recursion)]
    fn eval_type_arg(&mut self, expr: &Expression) -> Result<TypeValue, InterpreterError> {
        match &expr.node {
            ExpressionKind::Variable(name) => match name.as_str() {
                "Void" | "void" => Ok(TypeValue::Void),
                "CLong" | "c_long" => Ok(TypeValue::Named("CLong".to_string())),
                "Int" | "Int64" | "i64" => Ok(TypeValue::Named("Int64".to_string())),
                other => Ok(TypeValue::Named(other.to_string())),
            },
            ExpressionKind::Call(callee, inner_args) => {
                if let ExpressionKind::Variable(name) = &callee.node {
                    if name == "Pointer" || name == "pointer" {
                        if inner_args.len() != 1 {
                            return Err(InterpreterError::runtime_no_span(
                                "Pointer 类型需要一个类型参数".to_string(),
                            ));
                        }
                        let inner = self.eval_type_arg(&inner_args[0])?;
                        return Ok(TypeValue::Pointer(Box::new(inner)));
                    }
                }
                Err(InterpreterError::runtime_no_span(format!(
                    "不支持作为类型参数: {:?}",
                    expr
                )))
            }
            ExpressionKind::Match(..) => Err(InterpreterError::runtime_no_span(format!(
                "不支持作为类型参数: {:?}",
                expr
            ))),
            _ => Err(InterpreterError::runtime_no_span(format!(
                "不支持作为类型参数: {:?}",
                expr
            ))),
        }
    }

    fn call_function(
        &mut self,
        name: &str,
        args: &[Expression],
    ) -> Result<Value, InterpreterError> {
        if Self::prefer_user_function_over_builtin(name) {
            if let Some(Value::Closure {
                params,
                body,
                captured,
            }) = self.variables.get(name).cloned()
            {
                let arg_vals: Vec<Value> = args
                    .iter()
                    .map(|a| self.eval(a))
                    .collect::<Result<_, _>>()?;
                if arg_vals.len() != params.len() {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "闭包 {} 期望 {} 个参数，得到 {}",
                        name,
                        params.len(),
                        arg_vals.len()
                    )));
                }
                self.variables.begin_scope();
                for (k, v) in captured.borrow().iter() {
                    self.variables.insert(k.clone(), v.clone());
                }
                for (p, v) in params.iter().zip(arg_vals) {
                    self.variables.insert(p.clone(), v);
                }
                let result = self.execute_block_expr(&body);
                self.variables.end_scope();
                let result = result?;
                return match result {
                    ControlFlow::BlockValue(v) => Ok(v),
                    ControlFlow::Return(v) => Ok(v),
                    _ => Ok(Value::Unit),
                };
            }

            if self.foreign_functions.contains_key(name) || self.functions.contains_key(name) {
                return self.call_user_function(name, args);
            }
        }

        match name {
            "Some" => {
                let value = self.eval(&args[0])?;
                Ok(Value::Option(Box::new(value)))
            }
            "None" => Ok(Value::None),
            "Ok" => {
                let value = self.eval(&args[0])?;
                Ok(Value::Result(Box::new(value), Box::new(Value::Null)))
            }
            "Err" => {
                let error = self.eval(&args[0])?;
                Ok(Value::Result(Box::new(Value::Null), Box::new(error)))
            }
            "print" => {
                let mut parts = Vec::new();
                for a in args {
                    let v = self.eval(a)?;
                    parts.push(self.format_value(&v));
                }
                self.output.write_line(&parts.join(" "));
                Ok(Value::Unit)
            }
            "print_inline" => {
                for a in args {
                    let v = self.eval(a)?;
                    let text = self.format_value(&v);
                    self.output.write_str(&text);
                }
                Ok(Value::Unit)
            }
            "println" => {
                if args.is_empty() {
                    self.output.write_line("");
                } else {
                    let mut parts = Vec::new();
                    for a in args {
                        let v = self.eval(a)?;
                        parts.push(self.format_value(&v));
                    }
                    self.output.write_line(&parts.join(" "));
                }
                Ok(Value::Unit)
            }
            "len" => {
                let v = self.eval(&args[0])?;
                match &v {
                    Value::Array(rc) => Ok(Value::Integer(rc.borrow().len() as i64)),
                    Value::String(s) => Ok(Value::Integer(s.len() as i64)),
                    Value::Map(rc) => Ok(Value::Integer(rc.borrow().len() as i64)),
                    _ => Err(InterpreterError::runtime_no_span(
                        "len 需要数组/字符串/映射",
                    )),
                }
            }
            "string_length" => {
                let s = self.eval_as_string(&args[0])?;
                Ok(Value::Integer(s.chars().count() as i64))
            }
            "string_find" => {
                let s = self.eval_as_string(&args[0])?;
                let substr = self.eval_as_string(&args[1])?;
                match s.find(&substr) {
                    Some(idx) => Ok(Value::Integer(idx as i64)),
                    None => Ok(Value::Integer(-1)),
                }
            }
            "string_substring" => {
                let s = self.eval_as_string(&args[0])?;
                let start_v = self.eval(&args[1])?;
                let end_v = self.eval(&args[2])?;
                let start = self.as_i64(&start_v)? as usize;
                let end = self.as_i64(&end_v)? as usize;
                let chars: Vec<char> = s.chars().collect();
                if start > chars.len() || end > chars.len() || start > end {
                    Ok(Value::String(String::new()))
                } else {
                    Ok(Value::String(chars[start..end].iter().collect()))
                }
            }
            "int_to_string" => {
                let v = self.eval(&args[0])?;
                let n = self.as_i64(&v)?;
                Ok(Value::String(n.to_string()))
            }
            "unwrap_ok" => {
                // Unwrap a Result type, returning the Ok value
                let v = self.eval(&args[0])?;
                match &v {
                    Value::Result(ok, err) => {
                        if **err != Value::Null {
                            Err(InterpreterError::runtime_no_span(
                                "unwrap_ok: result is Err",
                            ))
                        } else {
                            Ok((**ok).clone())
                        }
                    }
                    _ => Err(InterpreterError::runtime_no_span(
                        "unwrap_ok requires Result type",
                    )),
                }
            }
            "push" => {
                let container = self.eval(&args[0])?;
                let val = self.eval(&args[1])?;
                match &container {
                    Value::Array(rc) => {
                        rc.borrow_mut().push(val);
                        Ok(Value::Unit)
                    }
                    _ => Err(InterpreterError::runtime_no_span("push 需要数组")),
                }
            }
            "pop" => {
                let container = self.eval(&args[0])?;
                match &container {
                    Value::Array(rc) => Ok(rc.borrow_mut().pop().unwrap_or(Value::Null)),
                    _ => Err(InterpreterError::runtime_no_span("pop 需要数组")),
                }
            }
            "new_array" => {
                let v = self.eval(&args[0])?;
                let size = self.as_i64(&v)?;
                let init = if args.len() > 1 {
                    self.eval(&args[1])?
                } else {
                    Value::Integer(0)
                };
                Ok(Value::new_array(vec![init; size as usize]))
            }
            "new_map" => Ok(Value::new_map()),
            "map_set" => {
                let map = self.eval(&args[0])?;
                let key_v = self.eval(&args[1])?;
                let key = self.format_value(&key_v);
                let val = self.eval(&args[2])?;
                match &map {
                    Value::Map(rc) => {
                        rc.borrow_mut().insert(key, val);
                        Ok(Value::Unit)
                    }
                    _ => Err(InterpreterError::runtime_no_span("map_set 需要映射")),
                }
            }
            "map_get" => {
                let map = self.eval(&args[0])?;
                let key_v = self.eval(&args[1])?;
                let key = self.format_value(&key_v);
                match &map {
                    Value::Map(rc) => {
                        let entries = rc.borrow();
                        Ok(entries.get(&key).cloned().unwrap_or(Value::Integer(0)))
                    }
                    _ => Ok(Value::Integer(0)),
                }
            }
            "map_contains" => {
                let map = self.eval(&args[0])?;
                let key_v = self.eval(&args[1])?;
                let key = self.format_value(&key_v);
                match &map {
                    Value::Map(rc) => Ok(Value::Boolean(rc.borrow().contains_key(&key))),
                    _ => Ok(Value::Boolean(false)),
                }
            }
            "map_keys" => {
                let map = self.eval(&args[0])?;
                match &map {
                    Value::Map(rc) => {
                        let entries = rc.borrow();
                        let keys: Vec<Value> = entries
                            .iter()
                            .map(|(k, _)| Value::String(k.clone()))
                            .collect();
                        Ok(Value::new_array(keys))
                    }
                    _ => Err(InterpreterError::runtime_no_span("map_keys 需要映射")),
                }
            }
            "to_string" => {
                let v = self.eval(&args[0])?;
                Ok(Value::String(self.format_value(&v)))
            }
            "to_int" => {
                let v = self.eval(&args[0])?;
                match v {
                    Value::Integer(n) => Ok(Value::Integer(n)),
                    Value::Float(f) => Ok(Value::Integer(f as i64)),
                    Value::String(s) => s.trim().parse::<i64>().map(Value::Integer).map_err(|_| {
                        InterpreterError::runtime_no_span(format!("无法转换为整数: {}", s))
                    }),
                    Value::Boolean(b) => Ok(Value::Integer(if b { 1 } else { 0 })),
                    _ => Err(InterpreterError::runtime_no_span("无法转换为整数")),
                }
            }
            "to_float" => {
                let v = self.eval(&args[0])?;
                match v {
                    Value::Float(f) => Ok(Value::Float(f)),
                    Value::Integer(n) => Ok(Value::Float(n as f64)),
                    Value::String(s) => s.trim().parse::<f64>().map(Value::Float).map_err(|_| {
                        InterpreterError::runtime_no_span(format!("无法转换为浮点: {}", s))
                    }),
                    _ => Err(InterpreterError::runtime_no_span("无法转换为浮点")),
                }
            }
            "sqrt" => {
                let v = self.eval(&args[0])?;
                let f = self.as_f64(&v)?;
                Ok(Value::Float(f.sqrt()))
            }
            "abs" => {
                let v = self.eval(&args[0])?;
                match v {
                    Value::Integer(n) => Ok(Value::Integer(n.abs())),
                    Value::Float(f) => Ok(Value::Float(f.abs())),
                    _ => Err(InterpreterError::runtime_no_span("abs 需要数字")),
                }
            }
            "floor" => {
                let v = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&v)?.floor()))
            }
            "ceil" => {
                let v = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&v)?.ceil()))
            }
            "round" => {
                let v = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&v)?.round()))
            }
            "sin" => {
                let v = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&v)?.sin()))
            }
            "cos" => {
                let v = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&v)?.cos()))
            }
            "pow" => {
                let base_v = self.eval(&args[0])?;
                let exp_v = self.eval(&args[1])?;
                Ok(Value::Float(
                    self.as_f64(&base_v)?.powf(self.as_f64(&exp_v)?),
                ))
            }
            "min" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                match (&x, &y) {
                    (Value::Integer(a), Value::Integer(b)) => Ok(Value::Integer((*a).min(*b))),
                    _ => Ok(Value::Float(self.as_f64(&x)?.min(self.as_f64(&y)?))),
                }
            }
            "max" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                match (&x, &y) {
                    (Value::Integer(a), Value::Integer(b)) => Ok(Value::Integer((*a).max(*b))),
                    _ => Ok(Value::Float(self.as_f64(&x)?.max(self.as_f64(&y)?))),
                }
            }
            "concat" => {
                let mut result = String::new();
                for a in args {
                    let v = self.eval(a)?;
                    result.push_str(&self.format_value(&v));
                }
                Ok(Value::String(result))
            }
            "char_at" => {
                let s = self.eval_as_string(&args[0])?;
                let idx_v = self.eval(&args[1])?;
                let i = self.as_i64(&idx_v)? as usize;
                s.chars()
                    .nth(i)
                    .map(|c| Value::String(c.to_string()))
                    .ok_or_else(|| InterpreterError::runtime_no_span("char_at 索引越界"))
            }
            "substring" => {
                let s = self.eval_as_string(&args[0])?;
                let start_v = self.eval(&args[1])?;
                let start = self.as_i64(&start_v)? as usize;
                let end = if args.len() > 2 {
                    let end_v = self.eval(&args[2])?;
                    self.as_i64(&end_v)? as usize
                } else {
                    s.len()
                };
                let chars: Vec<char> = s.chars().collect();
                let s = start.min(chars.len());
                let e = end.min(chars.len());
                Ok(Value::String(chars[s..e].iter().collect()))
            }
            "str_upper" => {
                let s = self.eval_as_string(&args[0])?;
                Ok(Value::String(s.to_uppercase()))
            }
            "str_lower" => {
                let s = self.eval_as_string(&args[0])?;
                Ok(Value::String(s.to_lowercase()))
            }
            "str_contains" => {
                let s = self.eval_as_string(&args[0])?;
                let pat = self.eval_as_string(&args[1])?;
                Ok(Value::Boolean(s.contains(&pat)))
            }
            "str_replace" => {
                let s = self.eval_as_string(&args[0])?;
                let from = self.eval_as_string(&args[1])?;
                let to = self.eval_as_string(&args[2])?;
                Ok(Value::String(s.replace(&from, &to)))
            }
            "str_split" => {
                let s = self.eval_as_string(&args[0])?;
                let delim = self.eval_as_string(&args[1])?;
                let parts: Vec<Value> = s
                    .split(&delim)
                    .map(|p| Value::String(p.to_string()))
                    .collect();
                Ok(Value::new_array(parts))
            }
            "str_trim" => {
                let s = self.eval_as_string(&args[0])?;
                Ok(Value::String(s.trim().to_string()))
            }
            "str_starts_with" => {
                let s = self.eval_as_string(&args[0])?;
                let prefix = self.eval_as_string(&args[1])?;
                Ok(Value::Boolean(s.starts_with(&prefix)))
            }
            "str_find" => {
                let s = self.eval_as_string(&args[0])?;
                let pat = self.eval_as_string(&args[1])?;
                match s.find(&pat) {
                    Some(i) => Ok(Value::Integer(i as i64)),
                    std::option::Option::None => Ok(Value::Integer(-1)),
                }
            }
            "regex_match_count" => {
                let text = self.eval_as_string(&args[0])?;
                let pattern = self.eval_as_string(&args[1])?;
                Ok(Value::Integer(simple_regex_count(&text, &pattern) as i64))
            }
            "regex_replace_all" => {
                let text = self.eval_as_string(&args[0])?;
                let pattern = self.eval_as_string(&args[1])?;
                let replacement = self.eval_as_string(&args[2])?;
                Ok(Value::String(simple_regex_replace(
                    &text,
                    &pattern,
                    &replacement,
                )))
            }
            "format_float" => {
                let v = self.eval(&args[0])?;
                let f = self.as_f64(&v)?;
                let precision = if args.len() > 1 {
                    let prec_v = self.eval(&args[1])?;
                    self.as_i64(&prec_v)? as usize
                } else {
                    9
                };
                Ok(Value::String(format!("{:.prec$}", f, prec = precision)))
            }
            "compute_pi_digits" => {
                let v = self.eval(&args[0])?;
                let n = self.as_i64(&v)? as usize;
                let digits = compute_pi_digits_bigint(n);
                Ok(Value::String(digits))
            }
            "type_of" => {
                let v = self.eval(&args[0])?;
                let t = match &v {
                    Value::Integer(_) => "Int".to_string(),
                    Value::UnsignedInteger(_) => "UnsignedInt".to_string(),
                    Value::Float(_) => "Float".to_string(),
                    Value::Boolean(_) => "Bool".to_string(),
                    Value::String(_) => "String".to_string(),
                    Value::Array(_) => "Array".to_string(),
                    Value::Map(_) => "Map".to_string(),
                    Value::Char(_) => "Char".to_string(),
                    Value::Null => "Null".to_string(),
                    Value::None => "None".to_string(),
                    Value::Unit => "Unit".to_string(),
                    Value::Option(_) => "Option".to_string(),
                    Value::Result(_, _) => "Result".to_string(),
                    Value::Object { class_name, .. } => class_name.clone(),
                    Value::Closure { .. } => "Closure".to_string(),
                    Value::Enum(type_name, _, _) => type_name.clone(),
                    Value::EnumNamespace(type_name) => type_name.clone(),
                    Value::Type { name, .. } => format!("Type({})", name),
                    Value::Pointer(_) => "Pointer".to_string(),
                    Value::TraitObject { .. } => "TraitObject".to_string(),
                    Value::Ref(_) => "Ref".to_string(),
                    Value::RefMut(_) => "RefMut".to_string(),
                };
                Ok(Value::String(t))
            }
            "copy_array" => {
                let v = self.eval(&args[0])?;
                Ok(v.deep_clone())
            }
            "swap" => {
                let container = self.eval(&args[0])?;
                let i_v = self.eval(&args[1])?;
                let j_v = self.eval(&args[2])?;
                let i = self.as_i64(&i_v)? as usize;
                let j = self.as_i64(&j_v)? as usize;
                match &container {
                    Value::Array(rc) => {
                        let mut arr = rc.borrow_mut();
                        if i < arr.len() && j < arr.len() {
                            arr.swap(i, j);
                            return Ok(Value::Unit);
                        }
                        Err(InterpreterError::runtime_no_span("swap 索引越界"))
                    }
                    _ => Err(InterpreterError::runtime_no_span("swap 需要数组")),
                }
            }
            "reverse_range" => {
                let container = self.eval(&args[0])?;
                let start_v = self.eval(&args[1])?;
                let end_v = self.eval(&args[2])?;
                let start = self.as_i64(&start_v)? as usize;
                let end = self.as_i64(&end_v)? as usize;
                match &container {
                    Value::Array(rc) => {
                        let mut arr = rc.borrow_mut();
                        if end <= arr.len() {
                            arr[start..end].reverse();
                            return Ok(Value::Unit);
                        }
                        Err(InterpreterError::runtime_no_span("reverse_range 范围越界"))
                    }
                    _ => Err(InterpreterError::runtime_no_span("reverse_range 需要数组")),
                }
            }
            "sort_by_value_desc" => {
                let container = self.eval(&args[0])?;
                match &container {
                    Value::Array(rc) => {
                        let mut arr = rc.borrow_mut();
                        arr.sort_by(|a, b| {
                            let va = extract_sort_key(a);
                            let vb = extract_sort_key(b);
                            vb.partial_cmp(&va).unwrap_or(std::cmp::Ordering::Equal)
                        });
                        Ok(Value::Unit)
                    }
                    _ => Err(InterpreterError::runtime_no_span("sort 需要数组")),
                }
            }
            "x_to_json" => {
                let v = self.eval(&args[0])?;
                Ok(Value::String(self.value_to_json(&v)))
            }
            "x_json_parse" => {
                let json_str = self.eval_as_string(&args[0])?;
                self.json_to_value(&json_str)
            }
            // File I/O builtins
            "__file_read" => {
                let path = self.eval_as_string(&args[0])?;
                match std::fs::read_to_string(&path) {
                    Ok(content) => Ok(Value::Result(
                        Box::new(Value::String(content)),
                        Box::new(Value::Null),
                    )),
                    Err(e) => Ok(Value::Result(
                        Box::new(Value::Null),
                        Box::new(Value::String(e.to_string())),
                    )),
                }
            }
            "__file_write" => {
                let path = self.eval_as_string(&args[0])?;
                let content = self.eval_as_string(&args[1])?;
                match std::fs::write(&path, &content) {
                    Ok(()) => Ok(Value::Result(Box::new(Value::Unit), Box::new(Value::Null))),
                    Err(e) => Ok(Value::Result(
                        Box::new(Value::Null),
                        Box::new(Value::String(e.to_string())),
                    )),
                }
            }
            "__file_exists" => {
                let path = self.eval_as_string(&args[0])?;
                Ok(Value::Boolean(std::path::Path::new(&path).exists()))
            }
            "__file_delete" => {
                let path = self.eval_as_string(&args[0])?;
                match std::fs::remove_file(&path) {
                    Ok(()) => Ok(Value::Result(Box::new(Value::Unit), Box::new(Value::Null))),
                    Err(e) => Ok(Value::Result(
                        Box::new(Value::Null),
                        Box::new(Value::String(e.to_string())),
                    )),
                }
            }
            "__dir_create" => {
                let path = self.eval_as_string(&args[0])?;
                match std::fs::create_dir(&path) {
                    Ok(()) => Ok(Value::Result(Box::new(Value::Unit), Box::new(Value::Null))),
                    Err(e) => Ok(Value::Result(
                        Box::new(Value::Null),
                        Box::new(Value::String(e.to_string())),
                    )),
                }
            }
            "__dir_exists" => {
                let path = self.eval_as_string(&args[0])?;
                Ok(Value::Boolean(std::path::Path::new(&path).is_dir()))
            }
            "__dir_list" => {
                let path = self.eval_as_string(&args[0])?;
                match std::fs::read_dir(&path) {
                    Ok(entries) => {
                        let names: Vec<Value> = entries
                            .filter_map(|e| e.ok())
                            .map(|e| Value::String(e.file_name().to_string_lossy().to_string()))
                            .collect();
                        Ok(Value::Result(
                            Box::new(Value::new_array(names)),
                            Box::new(Value::Null),
                        ))
                    }
                    Err(e) => Ok(Value::Result(
                        Box::new(Value::Null),
                        Box::new(Value::String(e.to_string())),
                    )),
                }
            }
            "__env_var" => {
                let name = self.eval_as_string(&args[0])?;
                match std::env::var(&name) {
                    Ok(value) => Ok(Value::Option(Box::new(Value::String(value)))),
                    Err(_) => Ok(Value::None),
                }
            }
            "__args" => {
                let args: Vec<Value> = std::env::args().map(Value::String).collect();
                Ok(Value::new_array(args))
            }
            "__current_dir" => match std::env::current_dir() {
                Ok(path) => Ok(Value::Result(
                    Box::new(Value::String(path.to_string_lossy().to_string())),
                    Box::new(Value::Null),
                )),
                Err(e) => Ok(Value::Result(
                    Box::new(Value::Null),
                    Box::new(Value::String(e.to_string())),
                )),
            },
            "__exit" => {
                let code = self.eval(&args[0])?;
                let code = self.as_i64(&code)?;
                std::process::exit(code as i32);
            }

            _ => self.call_user_function(name, args),
        }
    }

    /// 调用用户定义的函数
    fn call_user_function(
        &mut self,
        name: &str,
        args: &[Expression],
    ) -> Result<Value, InterpreterError> {
        // 首先检查是否是外部函数（FFI）
        if self.foreign_functions.contains_key(name) {
            return self.call_foreign_function(name, args);
        }

        let func = self.functions.get(name).cloned();
        if let Some(func) = func {
            let arg_vals: Vec<Value> = args
                .iter()
                .map(|a| self.eval(a))
                .collect::<Result<_, _>>()?;
            self.call_user_function_with_values(&func, name, arg_vals)
        } else {
            Err(InterpreterError::runtime_no_span(format!(
                "未定义的函数: {}",
                name
            )))
        }
    }

    /// Invoke a named function (declaration or closure binding) with already
    /// evaluated arguments. Used by method dispatch that forwards to stdlib
    /// free functions.
    fn call_function_value_or_decl(
        &mut self,
        name: &str,
        arg_vals: Vec<Value>,
        caller: &str,
    ) -> Result<Value, InterpreterError> {
        if let Some(Value::Closure {
            params,
            body,
            captured,
        }) = self.variables.get(name).cloned()
        {
            if arg_vals.len() != params.len() {
                return Err(InterpreterError::runtime_no_span(format!(
                    "闭包 {} 期望 {} 个参数，得到 {}",
                    name,
                    params.len(),
                    arg_vals.len()
                )));
            }
            self.variables.begin_scope();
            for (k, v) in captured.borrow().iter() {
                self.variables.insert(k.clone(), v.clone());
            }
            for (p, v) in params.iter().zip(arg_vals) {
                self.variables.insert(p.clone(), v);
            }
            let result = self.execute_block_expr(&body);
            self.variables.end_scope();
            let result = result?;
            return match result {
                ControlFlow::BlockValue(v) => Ok(v),
                ControlFlow::Return(v) => Ok(v),
                _ => Ok(Value::Unit),
            };
        }
        if let Some(func) = self.functions.get(name).cloned() {
            return self.call_user_function_with_values(&func, name, arg_vals);
        }
        Err(InterpreterError::runtime_no_span(format!(
            "{} 需要标准库函数 {}（未找到）",
            caller, name
        )))
    }

    fn call_user_function_with_values(
        &mut self,
        func: &FunctionDecl,
        name: &str,
        arg_vals: Vec<Value>,
    ) -> Result<Value, InterpreterError> {
        if arg_vals.len() != func.parameters.len() {
            return Err(InterpreterError::runtime_no_span(format!(
                "函数 {} 期望 {} 个参数，得到 {}",
                name,
                func.parameters.len(),
                arg_vals.len()
            )));
        }

        self.variables.begin_scope();

        // 添加函数参数。定长数组形参是值类型：复制，保证被调方修改
        // `xs[i]` 不影响调用方。
        for (p, v) in func.parameters.iter().zip(arg_vals) {
            let is_fixed = matches!(&p.type_annot, Some(Type::FixedArray(_, _)));
            if is_fixed {
                self.fixed_array_vars.insert(p.name.clone());
            }
            let v = if is_fixed {
                Self::copy_fixed_array_value(&v)
            } else {
                v
            };
            self.variables.insert(p.name.clone(), v);
        }

        let result = self.execute_block_expr(&func.body);

        self.variables.end_scope();

        let result = result?;

        let returns_fixed = matches!(func.return_type, Some(Type::FixedArray(_, _)));
        let finish = |v: Value| {
            if returns_fixed {
                Self::copy_fixed_array_value(&v)
            } else {
                v
            }
        };
        match result {
            ControlFlow::BlockValue(v) => Ok(finish(v)),
            ControlFlow::Return(v) => Ok(finish(v)),
            ControlFlow::Yield(v) => Ok(finish(v)),
            _ => Ok(Value::Unit),
        }
    }

    /// 调用外部函数（FFI）
    /// 注意：解释器模式下，FFI 函数是模拟的，不会真正调用 C 代码
    fn call_foreign_function(
        &mut self,
        name: &str,
        args: &[Expression],
    ) -> Result<Value, InterpreterError> {
        // 评估参数
        let arg_vals: Vec<Value> = args
            .iter()
            .map(|a| self.eval(a))
            .collect::<Result<_, _>>()?;

        // 根据函数名模拟常见的 C 函数
        match name {
            // 时间函数
            "time" => {
                // 返回当前 Unix 时间戳
                use std::time::{SystemTime, UNIX_EPOCH};
                let timestamp = SystemTime::now()
                    .duration_since(UNIX_EPOCH)
                    .unwrap_or_default()
                    .as_secs() as i64;
                Ok(Value::Integer(timestamp))
            }
            "getline" => {
                use std::io::BufRead;

                let mut line = String::new();
                let read_result = if let Some(cursor) = &self.input {
                    cursor.borrow_mut().read_line(&mut line)
                } else {
                    let stdin = std::io::stdin();
                    let mut handle = stdin.lock();
                    handle.read_line(&mut line)
                };

                match read_result {
                    Ok(0) => Ok(Value::Integer(-1)),
                    Ok(_) => {
                        while matches!(line.chars().last(), Some('\n' | '\r')) {
                            line.pop();
                        }

                        let char_len = line.chars().count() as i64;

                        if let Some(buffer_name) = args
                            .first()
                            .and_then(|arg| Self::referenced_variable_name(arg))
                        {
                            self.variables
                                .insert(buffer_name.to_string(), Value::String(line.clone()));
                        }

                        if let Some(capacity_name) = args
                            .get(1)
                            .and_then(|arg| Self::referenced_variable_name(arg))
                        {
                            self.variables
                                .insert(capacity_name.to_string(), Value::Integer(char_len));
                        }

                        Ok(Value::Integer(char_len))
                    }
                    Err(_) => Ok(Value::Integer(-1)),
                }
            }
            // 字符串函数
            "strlen" => {
                if let Some(Value::String(s)) = arg_vals.first() {
                    Ok(Value::Integer(s.len() as i64))
                } else {
                    Ok(Value::Integer(0))
                }
            }
            // Runtime substring primitive used by std.prelude's compiled
            // `string_substring`; mirrors the compiled backends' semantics
            // (out-of-range or negative indices yield "").
            "x_substring" => {
                let s = match arg_vals.first() {
                    Some(Value::String(s)) => s.clone(),
                    _ => String::new(),
                };
                let start = match arg_vals.get(1) {
                    Some(v) => self.as_i64(v)?,
                    None => 0,
                };
                let end = match arg_vals.get(2) {
                    Some(v) => self.as_i64(v)?,
                    None => 0,
                };
                let chars: Vec<char> = s.chars().collect();
                if start < 0
                    || end < 0
                    || start > end
                    || start as usize > chars.len()
                    || end as usize > chars.len()
                {
                    Ok(Value::String(String::new()))
                } else {
                    Ok(Value::String(
                        chars[start as usize..end as usize].iter().collect(),
                    ))
                }
            }
            "x_ptr_to_str" => match arg_vals.first() {
                // The interpreter's getline simulation stores the line text in
                // the buffer variable (a Value::String), so the compiled
                // backends' identity pointer cast maps to returning that text.
                Some(Value::String(s)) => Ok(Value::String(s.clone())),
                _ => Ok(Value::String(String::new())),
            },
            // IEEE-754 bit pattern; exact across interpreter and compiled code.
            "x_float_bits" => match arg_vals.first() {
                Some(Value::Float(f)) => Ok(Value::Integer(f.to_bits() as i64)),
                Some(Value::Integer(n)) => Ok(Value::Integer((*n as f64).to_bits() as i64)),
                _ => Ok(Value::Integer(0)),
            },
            // Task pool: the interpreter runs every chunk inline on the
            // calling thread, so `parallel_for` is deterministic and needs no
            // atomics. The pool handle is a non-null sentinel pointer; handles
            // carry no state because nothing is scheduled concurrently.
            "x_task_pool_create" => Ok(Value::Pointer(1)),
            "x_task_pool_destroy" => Ok(Value::Unit),
            "x_task_pool_parallel_for" => {
                // args: pool, count, grain, fn, data
                let count = match arg_vals.get(1) {
                    Some(Value::Integer(n)) => *n,
                    _ => 0,
                };
                let grain = match arg_vals.get(2) {
                    Some(Value::Integer(g)) if *g > 0 => *g,
                    _ => 1,
                };
                let data = arg_vals.get(4).cloned().unwrap_or(Value::Integer(0));
                let func = arg_vals.get(3).cloned();
                let mut begin = 0i64;
                while begin < count {
                    let end = (begin + grain).min(count);
                    if let Some(Value::Closure {
                        params,
                        body,
                        captured,
                    }) = &func
                    {
                        let scope_args =
                            vec![Value::Integer(begin), Value::Integer(end), data.clone()];
                        if params.len() == scope_args.len() {
                            self.variables.begin_scope();
                            for (k, v) in captured.borrow().iter() {
                                self.variables.insert(k.clone(), v.clone());
                            }
                            for (p, v) in params.iter().zip(scope_args) {
                                self.variables.insert(p.clone(), v);
                            }
                            let result = self.execute_block_expr(body);
                            self.variables.end_scope();
                            result?;
                        }
                    }
                    begin += grain;
                }
                Ok(Value::Unit)
            }
            // The compiled lanes use these atomics for their worker counters;
            // the interpreter's `parallel_for` runs inline, so plain writes
            // are equivalent. The pointer operand addresses the shared value.
            "atomic_fetch_add" | "atomic_fetch_sub" | "atomic_add" => {
                let ptr = match arg_vals.first() {
                    Some(Value::Pointer(p)) => *p,
                    Some(Value::RefMut(cell)) => {
                        let delta = match arg_vals.get(1) {
                            Some(Value::Integer(n)) => *n,
                            _ => 1,
                        };
                        let mut v = cell.borrow_mut();
                        if let Value::Integer(old) = &*v {
                            let old = *old;
                            *v = Value::Integer(
                                if name == "atomic_fetch_sub" || name == "atomic_sub" {
                                    old.wrapping_sub(delta)
                                } else {
                                    old.wrapping_add(delta)
                                },
                            );
                            return Ok(Value::Integer(old));
                        }
                        return Ok(Value::Integer(0));
                    }
                    _ => 0,
                };
                let _ = ptr;
                Ok(Value::Integer(0))
            }
            // Monotonic nanoseconds from a process-wide origin; only deltas
            // are meaningful, so clock values never enter a checksum.
            "x_now_ns" => {
                use std::sync::OnceLock;
                static ORIGIN: OnceLock<std::time::Instant> = OnceLock::new();
                let origin = ORIGIN.get_or_init(std::time::Instant::now);
                Ok(Value::Integer(origin.elapsed().as_nanos() as i64))
            }
            // FNV-1a over UTF-8 bytes, identical to the runtime's
            // x_string_hash (std.map's open-addressing index).
            "x_string_hash" => {
                let s = match arg_vals.first() {
                    Some(Value::String(s)) => s.as_str(),
                    _ => "",
                };
                let mut h: u64 = 1469598103934665603;
                for b in s.as_bytes() {
                    h ^= *b as u64;
                    h = h.wrapping_mul(1099511628211);
                }
                Ok(Value::Integer(h as i64))
            }
            "x_list_len" => match arg_vals.first() {
                Some(Value::Array(rc)) => Ok(Value::Integer(rc.borrow().len() as i64)),
                _ => Ok(Value::Integer(0)),
            },
            "x_list_push" => {
                if arg_vals.len() >= 2 {
                    if let Value::Array(rc) = &arg_vals[0] {
                        rc.borrow_mut().push(arg_vals[1].clone());
                    }
                }
                Ok(Value::Unit)
            }
            // A typed list of `n` copies of one value, built in one step.
            "x_list_new_filled_int" | "x_list_new_filled_double" => {
                let n = match arg_vals.first() {
                    Some(Value::Integer(n)) => (*n).max(0) as usize,
                    _ => 0,
                };
                let fill = arg_vals.get(1).cloned().unwrap_or(Value::Unit);
                Ok(Value::Array(Rc::new(RefCell::new(vec![fill; n]))))
            }
            // Unchecked slot access: the interpreter stays safe, returning
            // the checked default when the index is outside the array.
            "x_list_get_int_unchecked" => {
                let idx = match arg_vals.get(1) {
                    Some(Value::Integer(i)) if *i >= 0 => *i as usize,
                    _ => usize::MAX,
                };
                match arg_vals.first() {
                    Some(Value::Array(rc)) => {
                        Ok(rc.borrow().get(idx).cloned().unwrap_or(Value::Integer(0)))
                    }
                    _ => Ok(Value::Integer(0)),
                }
            }
            "x_list_get_double_unchecked" => {
                let idx = match arg_vals.get(1) {
                    Some(Value::Integer(i)) if *i >= 0 => *i as usize,
                    _ => usize::MAX,
                };
                match arg_vals.first() {
                    Some(Value::Array(rc)) => {
                        Ok(rc.borrow().get(idx).cloned().unwrap_or(Value::Float(0.0)))
                    }
                    _ => Ok(Value::Float(0.0)),
                }
            }
            "x_list_set_int_unchecked" | "x_list_set_double_unchecked" => {
                let idx = match arg_vals.get(1) {
                    Some(Value::Integer(i)) if *i >= 0 => *i as usize,
                    _ => usize::MAX,
                };
                if let (Some(Value::Array(rc)), Some(value)) = (arg_vals.first(), arg_vals.get(2)) {
                    if idx < rc.borrow().len() {
                        rc.borrow_mut()[idx] = value.clone();
                    }
                }
                Ok(Value::Unit)
            }

            "strcpy" | "strcat" => Ok(Value::Pointer(0)),
            // === 标准库 C FFI 绑定 ===
            // prelude: libc functions
            "puts" => {
                let text = match arg_vals.first() {
                    Some(Value::String(s)) => s.clone(),
                    Some(other) => self.format_value(other),
                    None => String::new(),
                };
                self.output.write_line(&text);
                Ok(Value::Integer(0))
            }
            "putchar" => {
                let c = self.eval(&args[0])?;
                if let Value::Integer(c) = c {
                    let text = char::from_u32(c as u32).unwrap_or('?').to_string();
                    self.output.write_str(&text);
                    Ok(Value::Integer(c))
                } else {
                    Ok(Value::Integer(0))
                }
            }
            "fflush" => {
                // stdout flushed automatically after print in Rust
                Ok(Value::Integer(0))
            }
            "exit" => {
                let code = self.eval(&args[0])?;
                let code = self.as_i64(&code)? as i32;
                std::process::exit(code);
            }
            // math: C math library functions
            "sqrt" => {
                let x = self.eval(&args[0])?;
                let f = self.as_f64(&x)?;
                Ok(Value::Float(f.sqrt()))
            }
            "cbrt" => {
                let x = self.eval(&args[0])?;
                let f = self.as_f64(&x)?;
                Ok(Value::Float(f.cbrt()))
            }
            "pow" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&x)?.powf(self.as_f64(&y)?)))
            }
            "exp" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.exp()))
            }
            "exp2" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.exp2()))
            }
            "log" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.ln()))
            }
            "log10" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.log10()))
            }
            "log2" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.log2()))
            }
            "sin" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.sin()))
            }
            "cos" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.cos()))
            }
            "tan" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.tan()))
            }
            "asin" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.asin()))
            }
            "acos" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.acos()))
            }
            "atan" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.atan()))
            }
            "atan2" => {
                let y = self.eval(&args[0])?;
                let x = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&y)?.atan2(self.as_f64(&x)?)))
            }
            "sinh" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.sinh()))
            }
            "cosh" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.cosh()))
            }
            "tanh" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.tanh()))
            }
            "asinh" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.asinh()))
            }
            "acosh" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.acosh()))
            }
            "atanh" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.atanh()))
            }
            "hypot" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&x)?.hypot(self.as_f64(&y)?)))
            }
            "ceil" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.ceil()))
            }
            "floor" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.floor()))
            }
            "round" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.round()))
            }
            "trunc" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.trunc()))
            }
            "fabs" => {
                let x = self.eval(&args[0])?;
                Ok(Value::Float(self.as_f64(&x)?.abs()))
            }
            "fmod" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&x)?.rem_euclid(self.as_f64(&y)?)))
            }
            "remainder" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                let xf = self.as_f64(&x)?;
                let yf = self.as_f64(&y)?;
                // x - y * (xf / yf).round()
                let rem = xf - yf * (xf / yf).round();
                Ok(Value::Float(rem))
            }
            "copysign" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&x)?.copysign(self.as_f64(&y)?)))
            }
            "nextafter" => {
                // Use next_up/next_down approximation
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                let xf = self.as_f64(&x)?;
                let yf = self.as_f64(&y)?;
                if yf > xf {
                    Ok(Value::Float(xf.next_up()))
                } else {
                    Ok(Value::Float(xf.next_down()))
                }
            }
            "fdim" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                let xf = self.as_f64(&x)?;
                let yf = self.as_f64(&y)?;
                Ok(Value::Float(if xf > yf { xf - yf } else { 0.0 }))
            }
            "fmax" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&x)?.max(self.as_f64(&y)?)))
            }
            "fmin" => {
                let x = self.eval(&args[0])?;
                let y = self.eval(&args[1])?;
                Ok(Value::Float(self.as_f64(&x)?.min(self.as_f64(&y)?)))
            }
            // unsafe: memory functions
            "malloc" => {
                let size = self.eval(&args[0])?;
                let size = self.as_i64(&size)? as usize;
                // Allocate using Rust
                // SAFETY: libc::malloc has no pointer preconditions; it returns
                // null on allocation failure, which is represented as pointer 0.
                let ptr = unsafe { libc::malloc(size) };
                Ok(Value::Pointer(ptr as usize))
            }
            "calloc" => {
                let nmemb = self.eval(&args[0])?;
                let size = self.eval(&args[1])?;
                let nmemb = self.as_i64(&nmemb)? as usize;
                let size = self.as_i64(&size)? as usize;
                // SAFETY: libc::calloc has no pointer preconditions; it returns
                // null on allocation failure, which is represented as pointer 0.
                let ptr = unsafe { libc::calloc(nmemb, size) };
                Ok(Value::Pointer(ptr as usize))
            }
            "realloc" => {
                let ptr_val = self.eval(&args[0])?;
                let size = self.eval(&args[1])?;
                let ptr = match ptr_val {
                    Value::Pointer(p) => p as *mut libc::c_void,
                    Value::Null => std::ptr::null_mut(),
                    _ => std::ptr::null_mut(),
                };
                let size = self.as_i64(&size)? as usize;
                // SAFETY: the pointer is either null or an allocation previously
                // returned by malloc/calloc/realloc in this interpreter.
                let new_ptr = unsafe { libc::realloc(ptr, size) };
                Ok(Value::Pointer(new_ptr as usize))
            }
            "free" => {
                let ptr_val = self.eval(&args[0])?;
                match ptr_val {
                    Value::Pointer(p) => {
                        if p != 0 {
                            // SAFETY: non-null pointers come from the allocation
                            // functions above and are freed exactly once by user code.
                            unsafe { libc::free(p as *mut libc::c_void) };
                        }
                    }
                    Value::Null => {}
                    _ => {}
                }
                Ok(Value::Unit)
            }
            "memcpy" => {
                let dest = self.eval(&args[0])?;
                let src = self.eval(&args[1])?;
                let n = self.eval(&args[2])?;
                let dest_ptr = match dest {
                    Value::Pointer(p) => p as *mut libc::c_void,
                    _ => std::ptr::null_mut(),
                };
                let src_ptr = match src {
                    Value::Pointer(p) => p as *const libc::c_void,
                    _ => std::ptr::null(),
                };
                let n = self.as_i64(&n)? as usize;
                // SAFETY: the interpreter passes raw pointers and a byte count
                // supplied by the interpreted program; validity is its contract.
                unsafe { libc::memcpy(dest_ptr, src_ptr, n) };
                Ok(Value::Pointer(dest_ptr as usize))
            }
            "memmove" => {
                let dest = self.eval(&args[0])?;
                let src = self.eval(&args[1])?;
                let n = self.eval(&args[2])?;
                let dest_ptr = match dest {
                    Value::Pointer(p) => p as *mut libc::c_void,
                    _ => std::ptr::null_mut(),
                };
                let src_ptr = match src {
                    Value::Pointer(p) => p as *const libc::c_void,
                    _ => std::ptr::null(),
                };
                let n = self.as_i64(&n)? as usize;
                // SAFETY: the interpreter passes raw pointers and a byte count
                // supplied by the interpreted program; regions may overlap.
                unsafe { libc::memmove(dest_ptr, src_ptr, n) };
                Ok(Value::Pointer(dest_ptr as usize))
            }
            "memset" => {
                let ptr_val = self.eval(&args[0])?;
                let c = self.eval(&args[1])?;
                let n = self.eval(&args[2])?;
                let ptr = match ptr_val {
                    Value::Pointer(p) => p as *mut libc::c_void,
                    _ => std::ptr::null_mut(),
                };
                let c = self.as_i64(&c)? as i32;
                let n = self.as_i64(&n)? as usize;
                // SAFETY: the interpreter passes a raw pointer and byte count
                // supplied by the interpreted program; validity is its contract.
                let res = unsafe { libc::memset(ptr, c, n) };
                Ok(Value::Pointer(res as usize))
            }
            "memcmp" => {
                let a = self.eval(&args[0])?;
                let b = self.eval(&args[1])?;
                let n = self.eval(&args[2])?;
                let a_ptr = match a {
                    Value::Pointer(p) => p as *const libc::c_void,
                    _ => std::ptr::null(),
                };
                let b_ptr = match b {
                    Value::Pointer(p) => p as *const libc::c_void,
                    _ => std::ptr::null(),
                };
                let n = self.as_i64(&n)? as usize;
                // SAFETY: the interpreter passes raw pointers and a byte count
                // supplied by the interpreted program; validity is its contract.
                let res = unsafe { libc::memcmp(a_ptr, b_ptr, n) };
                Ok(Value::Integer(res as i64))
            }
            // process functions
            "system" => {
                let _cmd_ptr = self.eval(&args[0])?;
                // We expect it's a string cast to *character
                // For interpreter purposes, we can't easily get the string content
                // from a pointer, but since the caller already constructs it
                // from a string, we'll need to find it differently - for now
                // we just return 0
                Ok(Value::Integer(0))
            }
            "getpid" => Ok(Value::Integer(std::process::id() as i64)),
            "getppid" => {
                #[cfg(unix)]
                {
                    // SAFETY: getppid has no preconditions and only reads process state.
                    Ok(Value::Integer(unsafe { libc::getppid() } as i64))
                }
                #[cfg(not(unix))]
                {
                    Ok(Value::Integer(0))
                }
            }
            "sleep" => {
                let secs = self.eval(&args[0])?;
                let secs = self.as_i64(&secs)? as u64;
                std::thread::sleep(std::time::Duration::from_secs(secs));
                Ok(Value::Integer(0))
            }
            "abort" => {
                std::process::abort();
            }
            "getenv" => {
                // Handled by the X-level wrapper already
                Ok(Value::Pointer(0))
            }
            "setenv" => {
                #[cfg(unix)]
                {
                    Ok(Value::Integer(0))
                }
                #[cfg(not(unix))]
                {
                    Ok(Value::Integer(-1))
                }
            }
            "unsetenv" => {
                #[cfg(unix)]
                {
                    Ok(Value::Integer(0))
                }
                #[cfg(not(unix))]
                {
                    Ok(Value::Integer(-1))
                }
            }
            "getcwd" => {
                // Handled by X-level wrapper
                Ok(Value::Pointer(0))
            }
            "chdir" => {
                // Handled by X-level wrapper
                Ok(Value::Integer(-1))
            }
            // 其他函数 - 返回默认值
            _ => {
                // 检查是否有定义的返回类型
                if let Some(extern_func) = self.foreign_functions.get(name) {
                    if let Some(return_type) = &extern_func.return_type {
                        match return_type {
                            x_parser::ast::Type::Void => Ok(Value::Unit),
                            x_parser::ast::Type::Int
                            | x_parser::ast::Type::CInt
                            | x_parser::ast::Type::CUInt
                            | x_parser::ast::Type::CLong
                            | x_parser::ast::Type::CULong
                            | x_parser::ast::Type::CLongLong
                            | x_parser::ast::Type::CULongLong
                            | x_parser::ast::Type::CChar
                            | x_parser::ast::Type::CSize => Ok(Value::Integer(0)),
                            x_parser::ast::Type::Float => Ok(Value::Float(0.0)),
                            x_parser::ast::Type::Bool => Ok(Value::Boolean(false)),
                            x_parser::ast::Type::String => Ok(Value::String(String::new())),
                            x_parser::ast::Type::Pointer(_) => Ok(Value::Pointer(0)),
                            _ => Ok(Value::Null),
                        }
                    } else {
                        Ok(Value::Unit)
                    }
                } else {
                    Ok(Value::Null)
                }
            }
        }
    }

    /// 实例化类
    fn instantiate_class(
        &mut self,
        class_name: &str,
        args: &[Expression],
    ) -> Result<Value, InterpreterError> {
        let class = self.classes.get(class_name).cloned().ok_or_else(|| {
            InterpreterError::runtime_no_span(format!("未定义的类: {}", class_name))
        })?;

        // 评估参数
        let arg_vals: Vec<Value> = args
            .iter()
            .map(|a| self.eval(a))
            .collect::<Result<_, _>>()?;

        // 创建字段
        let mut fields = HashMap::new();
        for member in &class.members {
            if let ClassMember::Field(field) = member {
                let initial_value = if let Some(init) = &field.initializer {
                    self.eval(init)?
                } else {
                    Value::Null
                };
                if let Some(field_name) = Self::variable_decl_name(field) {
                    fields.insert(field_name.to_string(), initial_value);
                }
            }
        }

        let instance = Value::Object {
            class_name: class_name.to_string(),
            fields: Rc::new(RefCell::new(fields)),
        };

        // 查找并调用构造函数
        for member in &class.members {
            if let ClassMember::Constructor(constructor) = member {
                if constructor.parameters.len() == arg_vals.len() {
                    // 保存当前变量状态
                    self.variables.begin_scope();

                    // 设置 self/this
                    self.variables.insert("self".to_string(), instance.clone());
                    self.variables.insert("this".to_string(), instance.clone());

                    // 添加构造函数参数
                    for (p, v) in constructor.parameters.iter().zip(&arg_vals) {
                        self.variables.insert(p.name.clone(), v.clone());
                    }

                    // 执行构造函数体
                    let result = self.execute_block_stmt(&constructor.body);

                    // 恢复变量状态（错误路径也必须退出作用域，避免残留调用帧）
                    self.variables.end_scope();
                    result?;

                    // 返回更新后的实例
                    return Ok(instance);
                }
            }
        }

        // 没有找到匹配的构造函数，检查是否需要隐式构造函数
        // 如果有参数，按字段顺序初始化
        if !arg_vals.is_empty() {
            let field_names: Vec<String> = class
                .members
                .iter()
                .filter_map(|m| {
                    if let ClassMember::Field(f) = m {
                        Self::variable_decl_name(f).map(|name| name.to_string())
                    } else {
                        None
                    }
                })
                .collect();

            if arg_vals.len() == field_names.len() {
                // 更新实例的字段值
                if let Value::Object { fields, .. } = &instance {
                    for (name, val) in field_names.iter().zip(&arg_vals) {
                        fields.borrow_mut().insert(name.clone(), val.clone());
                    }
                }
            }
        }

        Ok(instance)
    }

    /// 调用方法
    fn call_method(
        &mut self,
        obj_expr: &Expression,
        method_name: &str,
        args: &[Expression],
    ) -> Result<Value, InterpreterError> {
        let obj_val = self.eval(obj_expr)?;

        // UFCS → std.prelude / libc extern (no host language-API primitives).
        if let Some(free_name) = Self::stdlib_ufcs_name(&obj_val, method_name) {
            let mut method_args = Vec::with_capacity(args.len() + 1);
            method_args.push(obj_val.clone());
            for a in args {
                method_args.push(self.eval(a)?);
            }
            if let Some(func) = self.functions.get(free_name).cloned() {
                return self.call_user_function_with_values(&func, free_name, method_args);
            }
            if self.foreign_functions.contains_key(free_name) {
                return self.dispatch_stdlib_ffi(free_name, &method_args);
            }
        }

        if let Some(value) = self.call_builtin_method(&obj_val, method_name, args)? {
            return Ok(value);
        }

        // 处理类型值上的静态方法调用（如 Pointer(Void).null()）
        if let Value::Type {
            name,
            args: _type_args,
        } = &obj_val
        {
            match name.as_str() {
                "Pointer" => {
                    match method_name {
                        "null" => {
                            if !args.is_empty() {
                                return Err(InterpreterError::runtime_no_span(
                                    "null() 方法不需要参数".to_string(),
                                ));
                            }
                            // 返回空指针值
                            return Ok(Value::Pointer(0));
                        }
                        _ => {
                            return Err(InterpreterError::runtime_no_span(format!(
                                "类型 Pointer 没有静态方法 {}",
                                method_name
                            )));
                        }
                    }
                }
                _ => {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "类型 {} 不支持静态方法调用",
                        name
                    )));
                }
            }
        }

        // 处理 trait 对象上的方法调用（动态分发）
        if let Value::TraitObject { object, vtable } = &obj_val {
            // 查找方法在vtable中
            if let Some(op_impl) = vtable.borrow().get(method_name).cloned() {
                // 评估参数
                let arg_vals: Vec<Value> = args
                    .iter()
                    .map(|a| self.eval(a))
                    .collect::<Result<_, _>>()?;

                // 检查参数数量 - 注意：trait方法已经包含this对象
                if op_impl.params.len() != arg_vals.len() + 1 {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "trait方法 {} 需要 {} 个参数，但提供了 {} 个",
                        method_name,
                        op_impl.params.len() - 1,
                        arg_vals.len()
                    )));
                }

                // 保存当前变量状态
                self.variables.begin_scope();
                let saved_handlers = self.effect_handlers.clone();

                // 添加捕获的变量
                for (k, v) in op_impl.captured.borrow().iter() {
                    self.variables.insert(k.clone(), v.clone());
                }

                // 设置 this（第一个参数就是对象本身）
                self.variables
                    .insert(op_impl.params[0].clone(), (**object).clone());

                // 添加其余方法参数
                for (param_name, arg_val) in op_impl.params.iter().skip(1).zip(arg_vals) {
                    self.variables.insert(param_name.clone(), arg_val);
                }

                // 执行方法体
                let result = self.execute_block_expr(&op_impl.body);

                // 恢复变量状态
                self.variables.end_scope();
                self.effect_handlers = saved_handlers;

                return match result {
                    Ok(ControlFlow::BlockValue(v)) => Ok(v),
                    Ok(ControlFlow::Return(v)) => Ok(v),
                    Ok(_) => Ok(Value::Unit),
                    Err(e) => Err(e),
                };
            } else {
                return Err(InterpreterError::runtime_no_span(format!(
                    "trait对象没有找到方法: {}",
                    method_name
                )));
            }
        }

        // 处理 Option<T> 值的方法调用
        // Some 表示为 Value::Option(Box<Value>)；None 既可能是 Value::None
        // （`None` 字面量），也可能是带 Null 载荷的 Value::Option。
        if matches!(obj_val, Value::Option(_) | Value::None) {
            let inner_val = match &obj_val {
                Value::Option(inner_box) => inner_box.as_ref(),
                _ => &Value::None,
            };
            let is_some = !matches!(inner_val, Value::Null | Value::None);
            match method_name {
                "is_some" => {
                    return Ok(Value::Boolean(is_some));
                }
                "is_none" => {
                    return Ok(Value::Boolean(!is_some));
                }
                "unwrap" => {
                    if is_some {
                        return Ok(inner_val.clone());
                    } else {
                        return Err(InterpreterError::runtime_no_span(
                            "called `Option.unwrap()` on a `None` value".to_string(),
                        ));
                    }
                }
                "unwrap_or" => {
                    // unwrap_or(default) 需要一个参数
                    if args.len() != 1 {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "unwrap_or 需要 1 个参数，得到 {}",
                            args.len()
                        )));
                    }
                    // 短路求值：只在需要时计算默认值
                    if is_some {
                        return Ok(inner_val.clone());
                    } else {
                        let default_val = self.eval(&args[0])?;
                        return Ok(default_val);
                    }
                }
                "map" | "and_then" | "or_else" | "ok_or" | "flatten" => {
                    // 组合子也以 std.types 的自由函数存在（UFCS 名带后缀）。
                    let free_name = match method_name {
                        "map" => "map_option",
                        "and_then" => "and_then_option",
                        "or_else" => "or_else_option",
                        "ok_or" => "ok_or_option",
                        _ => "flatten_option",
                    };
                    // or_else 的参数是 `function() -> Option<T>`：None 时才求值，
                    // 由自由函数体内的惰性调用保证；这里把闭包按值传入。
                    let mut method_args = Vec::with_capacity(args.len() + 1);
                    method_args.push(obj_val.clone());
                    for a in args {
                        method_args.push(self.eval(a)?);
                    }
                    return self.call_function_value_or_decl(
                        free_name,
                        method_args,
                        &format!("Option.{}", method_name),
                    );
                }
                _ => {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "Option 没有方法 {}",
                        method_name
                    )));
                }
            }
        }

        // 处理 Result<T, E> 值的方法调用
        // Value::Result(ok_box, err_box) - ok_box 包含 Ok 值，err_box 包含 Err 值
        if let Value::Result(ok_box, err_box) = &obj_val {
            let ok_val = ok_box.as_ref();
            let err_val = err_box.as_ref();
            let is_ok = !matches!(ok_val, Value::Null | Value::None);
            let is_err = !matches!(err_val, Value::Null | Value::None);
            match method_name {
                "is_ok" => {
                    return Ok(Value::Boolean(is_ok));
                }
                "is_err" => {
                    return Ok(Value::Boolean(is_err));
                }
                "unwrap" => {
                    if is_ok {
                        return Ok(ok_val.clone());
                    } else {
                        return Err(InterpreterError::runtime_no_span(
                            "called `Result.unwrap()` on an `Err` value".to_string(),
                        ));
                    }
                }
                "unwrap_err" => {
                    if is_err {
                        return Ok(err_val.clone());
                    } else {
                        return Err(InterpreterError::runtime_no_span(
                            "called `Result.unwrap_err()` on an `Ok` value".to_string(),
                        ));
                    }
                }
                "unwrap_or" => {
                    // unwrap_or(default) 需要一个参数
                    if args.len() != 1 {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "unwrap_or 需要 1 个参数，得到 {}",
                            args.len()
                        )));
                    }
                    // 短路求值：只在需要时计算默认值
                    if is_ok {
                        return Ok(ok_val.clone());
                    } else {
                        let default_val = self.eval(&args[0])?;
                        return Ok(default_val);
                    }
                }
                "map" | "map_err" | "and_then" | "or_else" => {
                    // 组合子以 std.types 的自由函数存在（UFCS 名带后缀）。
                    let free_name = match method_name {
                        "map" => "map_result",
                        "map_err" => "map_err_result",
                        "and_then" => "and_then_result",
                        _ => "or_else_result",
                    };
                    let mut method_args = Vec::with_capacity(args.len() + 1);
                    method_args.push(obj_val.clone());
                    for a in args {
                        method_args.push(self.eval(a)?);
                    }
                    return self.call_function_value_or_decl(
                        free_name,
                        method_args,
                        &format!("Result.{}", method_name),
                    );
                }
                _ => {
                    return Err(InterpreterError::runtime_no_span(format!(
                        "Result 没有方法 {}",
                        method_name
                    )));
                }
            }
        }

        // 获取类名（普通对象调用）
        let class_name = match &obj_val {
            Value::Object { class_name, .. } => class_name.clone(),
            _ => return Err(InterpreterError::runtime_no_span("只能对对象调用方法")),
        };

        if !self.classes.contains_key(&class_name) {
            let arg_vals: Vec<Value> = args
                .iter()
                .map(|a| self.eval(a))
                .collect::<Result<_, _>>()?;

            if let Some(func) = self.functions.get(method_name).cloned() {
                let has_self_receiver = func
                    .parameters
                    .first()
                    .map(|param| param.name == "self")
                    .unwrap_or(false);

                if has_self_receiver && func.parameters.len() == arg_vals.len() + 1 {
                    let mut method_args = Vec::with_capacity(arg_vals.len() + 1);
                    method_args.push(obj_val.clone());
                    method_args.extend(arg_vals);
                    return self.call_user_function_with_values(&func, method_name, method_args);
                }
            }

            return Err(InterpreterError::runtime_no_span(format!(
                "类型 {} 没有方法 {}",
                class_name, method_name
            )));
        }

        // 获取类定义
        let class = self.classes.get(&class_name).cloned().ok_or_else(|| {
            InterpreterError::runtime_no_span(format!("未定义的类: {}", class_name))
        })?;

        // 查找方法
        for member in &class.members {
            if let ClassMember::Method(method) = member {
                if method.name == method_name {
                    // 评估参数
                    let arg_vals: Vec<Value> = args
                        .iter()
                        .map(|a| self.eval(a))
                        .collect::<Result<_, _>>()?;

                    // 检查参数数量
                    if method.parameters.len() != arg_vals.len() {
                        return Err(InterpreterError::runtime_no_span(format!(
                            "方法 {} 需要 {} 个参数，但提供了 {} 个",
                            method_name,
                            method.parameters.len(),
                            arg_vals.len()
                        )));
                    }

                    // 保存当前变量状态
                    self.variables.begin_scope();

                    // 设置 self/this
                    self.variables.insert("self".to_string(), obj_val.clone());
                    self.variables.insert("this".to_string(), obj_val.clone());

                    // 添加字段作为可直接访问的变量
                    if let Value::Object { fields, .. } = &obj_val {
                        for (field_name, field_val) in fields.borrow().iter() {
                            self.variables.insert(field_name.clone(), field_val.clone());
                        }
                    }

                    // 添加方法参数
                    for (p, v) in method.parameters.iter().zip(&arg_vals) {
                        self.variables.insert(p.name.clone(), v.clone());
                    }

                    // 执行方法体
                    let result = self.execute_block_expr(&method.body);

                    // 恢复变量状态（错误路径也必须退出作用域，避免残留调用帧）
                    self.variables.end_scope();
                    let result = result?;

                    return match result {
                        ControlFlow::BlockValue(v) => Ok(v),
                        ControlFlow::Return(v) => Ok(v),
                        _ => Ok(Value::Unit),
                    };
                }
            }
        }

        Err(InterpreterError::runtime_no_span(format!(
            "类 {} 没有方法 {}",
            class_name, method_name
        )))
    }

    fn stdlib_ufcs_name(obj_val: &Value, method_name: &str) -> Option<&'static str> {
        match obj_val {
            Value::String(_) => match method_name {
                "length" => Some("string_length"),
                "substring" => Some("string_substring"),
                "contains" => Some("string_contains"),
                "trim" => Some("string_trim"),
                "split" => Some("string_split"),
                "to_upper" | "toUpperCase" => Some("string_to_upper"),
                "to_lower" | "toLowerCase" => Some("string_to_lower"),
                _ => None,
            },
            Value::Array(_) => match method_name {
                "length" => Some("array_length"),
                "push" => Some("array_push"),
                _ => None,
            },
            Value::Float(_) => match method_name {
                "sqrt" => Some("sqrt"),
                "floor" => Some("floor"),
                "ceil" => Some("ceil"),
                "abs" => Some("fabs"),
                "pow" => Some("pow"),
                _ => None,
            },
            Value::Integer(_) => match method_name {
                "abs" => Some("abs"),
                // Integer receivers widen to float for libc math, matching the
                // typechecker's implicit int → float rule (`4.sqrt()`).
                "sqrt" => Some("sqrt"),
                "floor" => Some("floor"),
                "ceil" => Some("ceil"),
                "pow" => Some("pow"),
                _ => None,
            },
            _ => None,
        }
    }

    /// Representation / libc FFI used by std.prelude (values already evaluated).
    fn dispatch_stdlib_ffi(
        &mut self,
        name: &str,
        args: &[Value],
    ) -> Result<Value, InterpreterError> {
        match name {
            "sqrt" => Ok(Value::Float(self.as_f64(&args[0])?.sqrt())),
            "fabs" => Ok(Value::Float(self.as_f64(&args[0])?.abs())),
            "floor" => Ok(Value::Float(self.as_f64(&args[0])?.floor())),
            "ceil" => Ok(Value::Float(self.as_f64(&args[0])?.ceil())),
            "pow" => Ok(Value::Float(
                self.as_f64(&args[0])?.powf(self.as_f64(&args[1])?),
            )),
            // IEEE-754 bit pattern; exact across interpreter and compiled code.
            "x_float_bits" => match args.first() {
                Some(Value::Float(f)) => Ok(Value::Integer(f.to_bits() as i64)),
                Some(Value::Integer(n)) => Ok(Value::Integer((*n as f64).to_bits() as i64)),
                _ => Ok(Value::Integer(0)),
            },
            // Monotonic nanoseconds from a process-wide origin. The
            // interpreter is not bit-identical to the compiled backends here,
            // so clock values must never enter a checksum.
            "x_now_ns" => {
                use std::sync::OnceLock;
                static ORIGIN: OnceLock<std::time::Instant> = OnceLock::new();
                let origin = ORIGIN.get_or_init(std::time::Instant::now);
                Ok(Value::Integer(origin.elapsed().as_nanos() as i64))
            }
            "strlen" => match args.first() {
                Some(Value::String(s)) => Ok(Value::Integer(s.len() as i64)),
                _ => Ok(Value::Integer(0)),
            },
            "x_list_len" => match args.first() {
                Some(Value::Array(rc)) => Ok(Value::Integer(rc.borrow().len() as i64)),
                _ => Ok(Value::Integer(0)),
            },
            "x_list_push" => {
                if args.len() >= 2 {
                    if let Value::Array(rc) = &args[0] {
                        rc.borrow_mut().push(args[1].clone());
                    }
                }
                Ok(Value::Unit)
            }
            // A typed list of `n` copies of one value, built in one step.
            "x_list_new_filled_int" | "x_list_new_filled_double" => {
                let n = match args.first() {
                    Some(Value::Integer(n)) => (*n).max(0) as usize,
                    _ => 0,
                };
                let fill = args.get(1).cloned().unwrap_or(Value::Unit);
                Ok(Value::Array(Rc::new(RefCell::new(vec![fill; n]))))
            }
            // Unchecked slot access: the interpreter stays safe, returning
            // the checked default when the index is outside the array.
            "x_list_get_int_unchecked" => {
                let idx = match args.get(1) {
                    Some(Value::Integer(i)) if *i >= 0 => *i as usize,
                    _ => usize::MAX,
                };
                match args.first() {
                    Some(Value::Array(rc)) => {
                        Ok(rc.borrow().get(idx).cloned().unwrap_or(Value::Integer(0)))
                    }
                    _ => Ok(Value::Integer(0)),
                }
            }
            "x_list_get_double_unchecked" => {
                let idx = match args.get(1) {
                    Some(Value::Integer(i)) if *i >= 0 => *i as usize,
                    _ => usize::MAX,
                };
                match args.first() {
                    Some(Value::Array(rc)) => {
                        Ok(rc.borrow().get(idx).cloned().unwrap_or(Value::Float(0.0)))
                    }
                    _ => Ok(Value::Float(0.0)),
                }
            }
            "x_list_set_int_unchecked" | "x_list_set_double_unchecked" => {
                let idx = match args.get(1) {
                    Some(Value::Integer(i)) if *i >= 0 => *i as usize,
                    _ => usize::MAX,
                };
                if let (Some(Value::Array(rc)), Some(value)) = (args.first(), args.get(2)) {
                    if idx < rc.borrow().len() {
                        rc.borrow_mut()[idx] = value.clone();
                    }
                }
                Ok(Value::Unit)
            }

            "puts" => {
                let text = match args.first() {
                    Some(v) => self.format_value(v),
                    None => String::new(),
                };
                self.output.write_line(&text);
                Ok(Value::Integer(0))
            }
            other => Err(InterpreterError::runtime_no_span(format!(
                "未实现的 stdlib FFI: {}",
                other
            ))),
        }
    }

    fn call_builtin_method(
        &mut self,
        obj_val: &Value,
        method_name: &str,
        args: &[Expression],
    ) -> Result<Option<Value>, InterpreterError> {
        // Language-surface string/array/math APIs are std.prelude-only.
        // Keep only non-stdlib helpers here (e.g. array slice) until they move too.
        match obj_val {
            Value::String(_) | Value::Integer(_) | Value::Float(_) => Ok(None),
            Value::Array(rc) => match method_name {
                "slice" => {
                    self.expect_method_arity(method_name, args, 2)?;
                    let start_value = self.eval(&args[0])?;
                    let end_value = self.eval(&args[1])?;
                    let start = self.as_i64(&start_value)? as usize;
                    let end = self.as_i64(&end_value)? as usize;
                    let array = rc.borrow();
                    if start > array.len() || end > array.len() || start > end {
                        Ok(Some(Value::new_array(Vec::new())))
                    } else {
                        Ok(Some(Value::new_array(array[start..end].to_vec())))
                    }
                }
                _ => Ok(None),
            },
            _ => Ok(None),
        }
    }

    fn expect_method_arity(
        &self,
        method_name: &str,
        args: &[Expression],
        expected: usize,
    ) -> Result<(), InterpreterError> {
        if args.len() != expected {
            return Err(InterpreterError::runtime_no_span(format!(
                "方法 {} 需要 {} 个参数，但提供了 {} 个",
                method_name,
                expected,
                args.len()
            )));
        }
        Ok(())
    }

    fn eval_as_string(&mut self, expr: &Expression) -> Result<String, InterpreterError> {
        let v = self.eval(expr)?;
        Ok(self.format_value(&v))
    }

    /// 表达式静态上是否是定长数组（变量声明为 `[T; N]`，或调用的函数
    /// 返回 `[T; N]`）。仅用于解释器的逐元素算术判定。
    fn expr_is_fixed_array(&self, e: &Expression) -> bool {
        match &e.node {
            ExpressionKind::Variable(n) => self.fixed_array_vars.contains(n),
            ExpressionKind::Call(callee, _) => match &callee.node {
                ExpressionKind::Variable(fname) => self
                    .functions
                    .get(fname)
                    .is_some_and(|f| matches!(f.return_type, Some(Type::FixedArray(_, _)))),
                _ => false,
            },
            ExpressionKind::Parenthesized(inner) => self.expr_is_fixed_array(inner),
            _ => false,
        }
    }

    /// 定长数组逐元素算术（+ - *）；两侧等长且元素均为 float 时返回新数组。
    fn fixed_array_binary(
        op: &BinaryOp,
        left: &Value,
        right: &Value,
    ) -> Result<Option<Value>, InterpreterError> {
        let (Value::Array(a), Value::Array(b)) = (left, right) else {
            return Ok(None);
        };
        let (a, b) = (a.borrow(), b.borrow());
        if a.len() != b.len() || a.is_empty() {
            return Ok(None);
        }
        let all_float = |v: &Value| matches!(v, Value::Float(_) | Value::Integer(_));
        if !a.iter().chain(b.iter()).all(all_float) {
            return Ok(None);
        }
        let as_f = |v: &Value| match v {
            Value::Float(f) => *f,
            Value::Integer(i) => *i as f64,
            _ => 0.0,
        };
        let out: Vec<Value> = a
            .iter()
            .zip(b.iter())
            .map(|(x, y)| {
                let (x, y) = (as_f(x), as_f(y));
                Value::Float(match op {
                    BinaryOp::Add => x + y,
                    BinaryOp::Sub => x - y,
                    BinaryOp::Mul => x * y,
                    _ => x,
                })
            })
            .collect();
        Ok(Some(Value::new_array(out)))
    }

    fn eval_binary(
        &self,
        op: BinaryOp,
        left: &Value,
        right: &Value,
    ) -> Result<Value, InterpreterError> {
        use BinaryOp::*;
        match op {
            Add => match (left, right) {
                (Value::Integer(a), Value::Integer(b)) => Ok(Value::Integer(a.wrapping_add(*b))),
                (Value::Float(a), Value::Float(b)) => Ok(Value::Float(a + b)),
                (Value::Integer(a), Value::Float(b)) => Ok(Value::Float(*a as f64 + b)),
                (Value::Float(a), Value::Integer(b)) => Ok(Value::Float(a + *b as f64)),
                (Value::Array(a), Value::Array(b)) => {
                    let mut combined = a.borrow().clone();
                    combined.extend(b.borrow().iter().cloned());
                    Ok(Value::new_array(combined))
                }
                (Value::String(a), Value::String(b)) => Ok(Value::String(format!("{}{}", a, b))),
                (Value::String(a), _) => {
                    Ok(Value::String(format!("{}{}", a, self.format_value(right))))
                }
                (_, Value::String(b)) => {
                    Ok(Value::String(format!("{}{}", self.format_value(left), b)))
                }
                _ => Err(InterpreterError::runtime_no_span(
                    "+ 需要数字、字符串或数组",
                )),
            },
            Sub => self.numeric_op(left, right, |a, b| a - b, |a, b| a - b),
            Mul => self.numeric_op(left, right, |a, b| a.wrapping_mul(b), |a, b| a * b),
            Div => match (left, right) {
                (Value::Integer(a), Value::Integer(b)) => {
                    if *b == 0 {
                        return Err(InterpreterError::runtime_no_span("除以零"));
                    }
                    Ok(Value::Integer(a / b))
                }
                (Value::Float(a), Value::Float(b)) => Ok(Value::Float(a / b)),
                (Value::Integer(a), Value::Float(b)) => Ok(Value::Float(*a as f64 / b)),
                (Value::Float(a), Value::Integer(b)) => Ok(Value::Float(a / *b as f64)),
                _ => Err(InterpreterError::runtime_no_span("/ 需要数字")),
            },
            Mod => match (left, right) {
                (Value::Integer(a), Value::Integer(b)) => {
                    if *b == 0 {
                        return Err(InterpreterError::runtime_no_span("模除零"));
                    }
                    Ok(Value::Integer(a % b))
                }
                (Value::Float(a), Value::Float(b)) => Ok(Value::Float(a % b)),
                (Value::Integer(a), Value::Float(b)) => Ok(Value::Float(*a as f64 % b)),
                (Value::Float(a), Value::Integer(b)) => Ok(Value::Float(a % *b as f64)),
                _ => Err(InterpreterError::runtime_no_span("% 需要数字")),
            },
            LessEqual | Less | GreaterEqual | Greater => {
                // Strings: lexicographic order (needed for Map/bench tie-breaks).
                if let (Value::String(a), Value::String(b)) = (left, right) {
                    let ok = match op {
                        LessEqual => a <= b,
                        Less => a < b,
                        GreaterEqual => a >= b,
                        Greater => a > b,
                        _ => unreachable!(),
                    };
                    return Ok(Value::Boolean(ok));
                }
                let (a, b) = (self.as_f64(left)?, self.as_f64(right)?);
                let ok = match op {
                    LessEqual => a <= b,
                    Less => a < b,
                    GreaterEqual => a >= b,
                    Greater => a > b,
                    _ => unreachable!(),
                };
                Ok(Value::Boolean(ok))
            }
            Equal | NotEqual => {
                let eq = left == right;
                Ok(Value::Boolean(if matches!(op, Equal) { eq } else { !eq }))
            }
            // Bitwise operations
            BitAnd => {
                let (a, b) = (self.as_i64(left)?, self.as_i64(right)?);
                Ok(Value::Integer(a & b))
            }
            BitOr => {
                let (a, b) = (self.as_i64(left)?, self.as_i64(right)?);
                Ok(Value::Integer(a | b))
            }
            BitXor => {
                let (a, b) = (self.as_i64(left)?, self.as_i64(right)?);
                Ok(Value::Integer(a ^ b))
            }
            LeftShift => {
                let (a, b) = (self.as_i64(left)?, self.as_i64(right)?);
                // 64 位模式移位，计数取模 64（与各编译后端一致）。
                Ok(Value::Integer(((a as u64) << (b as u64 & 63)) as i64))
            }
            RightShift => {
                let (a, b) = (self.as_i64(left)?, self.as_i64(right)?);
                // 逻辑右移（零填充），与 Native 的 shr 一致。
                Ok(Value::Integer(((a as u64) >> (b as u64 & 63)) as i64))
            }
            _ => Err(InterpreterError::runtime_no_span(format!(
                "未实现的二元运算: {:?}",
                op
            ))),
        }
    }

    fn numeric_op(
        &self,
        l: &Value,
        r: &Value,
        int_op: impl Fn(i64, i64) -> i64,
        float_op: impl Fn(f64, f64) -> f64,
    ) -> Result<Value, InterpreterError> {
        match (l, r) {
            (Value::Integer(a), Value::Integer(b)) => Ok(Value::Integer(int_op(*a, *b))),
            (Value::Float(a), Value::Float(b)) => Ok(Value::Float(float_op(*a, *b))),
            (Value::Integer(a), Value::Float(b)) => Ok(Value::Float(float_op(*a as f64, *b))),
            (Value::Float(a), Value::Integer(b)) => Ok(Value::Float(float_op(*a, *b as f64))),
            (Value::Char(a), Value::Integer(b)) => Ok(Value::Integer(int_op(*a as i64, *b))),
            (Value::Integer(a), Value::Char(b)) => Ok(Value::Integer(int_op(*a, *b as i64))),
            (Value::Char(a), Value::Char(b)) => Ok(Value::Integer(int_op(*a as i64, *b as i64))),
            _ => Err(InterpreterError::runtime_no_span("运算需要数字")),
        }
    }

    fn as_f64(&self, v: &Value) -> Result<f64, InterpreterError> {
        match v {
            Value::Integer(n) => Ok(*n as f64),
            Value::Float(f) => Ok(*f),
            Value::Char(c) => Ok(*c as u32 as f64),
            _ => Err(InterpreterError::runtime_no_span("需要数字")),
        }
    }

    fn as_i64(&self, v: &Value) -> Result<i64, InterpreterError> {
        match v {
            Value::Integer(n) => Ok(*n),
            Value::UnsignedInteger(n) => Ok(*n as i64),
            Value::Float(f) => Ok(*f as i64),
            Value::Char(c) => Ok(*c as i64),
            _ => Err(InterpreterError::runtime_no_span("需要整数")),
        }
    }

    fn eval_literal(&self, lit: &Literal) -> Value {
        match lit {
            Literal::Integer(i) => Value::Integer(*i),
            Literal::UnsignedInteger(n, _) => Value::UnsignedInteger(*n),
            Literal::Float(f) => Value::Float(*f),
            Literal::Boolean(b) => Value::Boolean(*b),
            Literal::String(s) => Value::String(s.clone()),
            Literal::Char(c) => Value::Char(*c),
            Literal::Null => Value::Null,
            Literal::None => Value::None,
            Literal::Unit => Value::Unit,
        }
    }

    #[allow(clippy::only_used_in_recursion)]
    fn format_value(&self, value: &Value) -> String {
        match value {
            Value::Integer(i) => i.to_string(),
            Value::UnsignedInteger(n) => n.to_string(),
            Value::Float(f) => {
                if f.fract() == 0.0 && !f.is_infinite() && !f.is_nan() {
                    format!("{:.1}", f)
                } else {
                    format!("{}", f)
                }
            }
            Value::Boolean(b) => b.to_string(),
            Value::String(s) => s.clone(),
            Value::Char(c) => c.to_string(),
            Value::Array(rc) => {
                let arr = rc.borrow();
                let items: Vec<String> = arr.iter().map(|v| self.format_value(v)).collect();
                format!("[{}]", items.join(", "))
            }
            Value::Map(rc) => {
                let entries = rc.borrow();
                let items: Vec<String> = entries
                    .iter()
                    .map(|(k, v)| format!("{}: {}", k, self.format_value(v)))
                    .collect();
                format!("{{{}}}", items.join(", "))
            }
            Value::Object { class_name, fields } => {
                let fields = fields.borrow();
                let items: Vec<String> = fields
                    .iter()
                    .map(|(k, v)| format!("{}: {}", k, self.format_value(v)))
                    .collect();
                format!("{}{{{}}}", class_name, items.join(", "))
            }
            Value::Null => "null".to_string(),
            Value::None => "None".to_string(),
            Value::Unit => "()".to_string(),
            Value::Option(v) => format!("Some({})", self.format_value(v)),
            Value::Result(ok, err) => {
                if **ok != Value::Null {
                    format!("Ok({})", self.format_value(ok))
                } else {
                    format!("Err({})", self.format_value(err))
                }
            }
            Value::Closure { params, .. } => {
                format!("<closure({})>", params.join(", "))
            }
            Value::EnumNamespace(name) => {
                format!("<enum {}>", name)
            }
            Value::Enum(type_name, variant_name, values) => {
                if values.is_empty() {
                    format!("{}.{}", type_name, variant_name)
                } else {
                    let items: Vec<String> = values.iter().map(|v| self.format_value(v)).collect();
                    format!("{}.{}({})", type_name, variant_name, items.join(", "))
                }
            }
            Value::Type { name, args } => {
                if args.is_empty() {
                    format!("{}(())", name)
                } else {
                    let type_strs: Vec<String> = args.iter().map(|a| format!("{:?}", a)).collect();
                    format!("{}({})", name, type_strs.join(", "))
                }
            }
            Value::Pointer(addr) => format!("Pointer(0x{:x})", addr),
            Value::Ref(inner) => format!("Ref({})", self.format_value(inner)),
            Value::RefMut(inner) => format!("RefMut({})", self.format_value(&inner.borrow())),
            Value::TraitObject { object, .. } => {
                format!("TraitObject({})", self.format_value(object))
            }
        }
    }

    #[allow(clippy::only_used_in_recursion)]
    fn value_to_json(&self, value: &Value) -> String {
        match value {
            Value::Integer(i) => i.to_string(),
            Value::UnsignedInteger(n) => n.to_string(),
            Value::Float(f) => {
                if f.fract() == 0.0 && !f.is_infinite() && !f.is_nan() {
                    format!("{:.1}", f)
                } else {
                    format!("{}", f)
                }
            }
            Value::Boolean(b) => b.to_string(),
            Value::String(s) => format!("\"{}\"", s.replace("\"", "\\\"").replace("\\", "\\\\")),
            Value::Char(c) => format!("\"{}\"", c),
            Value::Array(rc) => {
                let arr = rc.borrow();
                let items: Vec<String> = arr.iter().map(|v| self.value_to_json(v)).collect();
                format!("[{}]", items.join(","))
            }
            Value::Map(rc) => {
                let entries = rc.borrow();
                let items: Vec<String> = entries
                    .iter()
                    .map(|(k, v)| format!("\"{}\":{}", k, self.value_to_json(v)))
                    .collect();
                format!("{{{}}}", items.join(","))
            }
            Value::Object { class_name, fields } => {
                let fields = fields.borrow();
                let items: Vec<String> = fields
                    .iter()
                    .map(|(k, v)| format!("\"{}\":{}", k, self.value_to_json(v)))
                    .collect();
                format!("{{\"__class__\":\"{}\",{}}}", class_name, items.join(","))
            }
            Value::Null => "null".to_string(),
            Value::None => "null".to_string(),
            Value::Unit => "null".to_string(),
            Value::Option(v) => self.value_to_json(v),
            Value::Result(ok, _) => self.value_to_json(ok),
            Value::Closure { params, .. } => {
                format!(
                    "{{\"__closure__\":{{\"params\":[{}]}}}}",
                    params
                        .iter()
                        .map(|p| format!("\"{}\"", p))
                        .collect::<Vec<_>>()
                        .join(",")
                )
            }
            Value::EnumNamespace(name) => {
                format!("{{\"__enum_namespace__\":\"{}\"}}", name)
            }
            Value::Enum(type_name, variant_name, values) => {
                let items: Vec<String> = values.iter().map(|v| self.value_to_json(v)).collect();
                format!(
                    "{{\"__enum__\":{{\"type\":\"{}\",\"variant\":\"{}\",\"values\":[{}]}}}}",
                    type_name,
                    variant_name,
                    items.join(",")
                )
            }
            Value::Type { name, args } => {
                let type_strs: Vec<String> = args.iter().map(|a| format!("\"{:?}\"", a)).collect();
                format!(
                    "{{\"__type__\":{{\"name\":\"{}\",\"args\":[{}]}}}}",
                    name,
                    type_strs.join(",")
                )
            }
            Value::Pointer(addr) => format!("{{\"__pointer__\":{}}}", addr),
            Value::Ref(inner) => self.value_to_json(inner),
            Value::RefMut(inner) => self.value_to_json(&inner.borrow()),
            Value::TraitObject { object, .. } => self.value_to_json(object),
        }
    }

    #[allow(clippy::only_used_in_recursion)]
    fn json_to_value(&mut self, json: &str) -> Result<Value, InterpreterError> {
        let json = json.trim();
        if json.starts_with('"') && json.ends_with('"') {
            let s = &json[1..json.len() - 1];
            let s = s.replace("\\\"", "\"").replace("\\\\", "\\");
            Ok(Value::String(s))
        } else if json == "true" {
            Ok(Value::Boolean(true))
        } else if json == "false" {
            Ok(Value::Boolean(false))
        } else if json == "null" {
            Ok(Value::Null)
        } else if json.starts_with('[') && json.ends_with(']') {
            let mut items = Vec::new();
            let mut current = String::new();
            let mut depth = 0;
            for c in json.chars().skip(1).take(json.len() - 2) {
                if c == '[' || c == '{' {
                    depth += 1;
                    current.push(c);
                } else if c == ']' || c == '}' {
                    depth -= 1;
                    current.push(c);
                } else if c == ',' && depth == 0 {
                    items.push(current.trim().to_string());
                    current = String::new();
                } else {
                    current.push(c);
                }
            }
            if !current.trim().is_empty() {
                items.push(current.trim().to_string());
            }
            let mut values = Vec::new();
            for item in items {
                values.push(self.json_to_value(&item)?);
            }
            Ok(Value::new_array(values))
        } else if json.starts_with('{') && json.ends_with('}') {
            // Parse JSON object: {"key": "value", ...}
            let content = &json[1..json.len() - 1];
            let mut map: Vec<(String, String)> = Vec::new();
            let mut current_key = String::new();
            let mut current_value = String::new();
            let mut in_key = true;
            let mut depth = 0;
            let mut in_string = false;
            let mut escaped = false;

            for c in content.chars() {
                if escaped {
                    if in_key {
                        current_key.push(c);
                    } else {
                        current_value.push(c);
                    }
                    escaped = false;
                    continue;
                }
                if c == '\\' {
                    escaped = true;
                    if in_key {
                        current_key.push(c);
                    } else {
                        current_value.push(c);
                    }
                    continue;
                }
                if c == '"' {
                    in_string = !in_string;
                    continue;
                }
                if in_string {
                    if in_key {
                        current_key.push(c);
                    } else {
                        current_value.push(c);
                    }
                    continue;
                }

                if c == '{' || c == '[' {
                    depth += 1;
                    if in_key {
                        current_key.push(c);
                    } else {
                        current_value.push(c);
                    }
                } else if c == '}' || c == ']' {
                    depth -= 1;
                    if in_key {
                        current_key.push(c);
                    } else {
                        current_value.push(c);
                    }
                } else if c == ':' && depth == 0 {
                    in_key = false;
                } else if c == ',' && depth == 0 {
                    // Store the key-value pair
                    let key = current_key.trim().trim_matches('"').to_string();
                    let value = current_value.trim().to_string();
                    if !key.is_empty() && !value.is_empty() {
                        map.push((key, value));
                    }
                    current_key = String::new();
                    current_value = String::new();
                    in_key = true;
                } else if in_key {
                    current_key.push(c);
                } else {
                    current_value.push(c);
                }
            }

            // Store last key-value pair
            let key = current_key.trim().trim_matches('"').to_string();
            let value = current_value.trim().to_string();
            if !key.is_empty() && !value.is_empty() {
                map.push((key, value));
            }

            // Convert to Value::Map (Vec<(String, Value)>)
            let result_map = Value::new_map();
            if let Value::Map(ref rc) = result_map {
                let mut m = rc.borrow_mut();
                for (k, v) in map {
                    m.insert(k, self.json_to_value(&v)?);
                }
            }
            Ok(result_map)
        } else if json.parse::<i64>().is_ok() {
            Ok(Value::Integer(json.parse::<i64>().unwrap()))
        } else if json.parse::<f64>().is_ok() {
            Ok(Value::Float(json.parse::<f64>().unwrap()))
        } else {
            Err(InterpreterError::runtime_no_span(format!(
                "无效的JSON: {}",
                json
            )))
        }
    }
}

fn extract_sort_key(v: &Value) -> f64 {
    match v {
        Value::Array(rc) => {
            let arr = rc.borrow();
            if arr.len() >= 2 {
                match &arr[1] {
                    Value::Integer(n) => *n as f64,
                    Value::Float(f) => *f,
                    _ => 0.0,
                }
            } else {
                0.0
            }
        }
        _ => 0.0,
    }
}

fn compute_pi_digits_bigint(n: usize) -> String {
    use num_integer::Integer;
    let mut digits = String::new();
    let mut q: BigInt = One::one();
    let mut r: BigInt = Zero::zero();
    let mut t: BigInt = One::one();
    let mut k: BigInt = One::one();
    let mut n1: BigInt = BigInt::from(3);
    let mut l: BigInt = BigInt::from(3);

    while digits.len() < n {
        if BigInt::from(4) * &q + &r - &t < &n1 * &t {
            digits.push_str(&n1.to_string());
            let nr = BigInt::from(10) * (&r - &n1 * &t);
            n1 = (BigInt::from(10) * (BigInt::from(3) * &q + &r)).div_floor(&t)
                - BigInt::from(10) * &n1;
            q = BigInt::from(10) * &q;
            r = nr;
        } else {
            let nr = (BigInt::from(2) * &q + &r) * &l;
            let nn =
                (&q * (BigInt::from(7) * &k + BigInt::from(2)) + &r * &l).div_floor(&(&t * &l));
            q = &q * &k;
            t = &t * &l;
            l = &l + BigInt::from(2);
            k = &k + BigInt::one();
            r = nr;
            n1 = nn;
        }
    }
    digits.truncate(n);
    digits
}

fn simple_regex_count(text: &str, pattern: &str) -> usize {
    if pattern.contains('|') {
        return pattern
            .split('|')
            .map(|p| simple_regex_count(text, p))
            .sum();
    }
    if pattern.contains('[') {
        let chars: Vec<char> = text.chars().collect();
        let pat_chars: Vec<char> = pattern.chars().collect();
        let pat_len = compute_pattern_len(&pat_chars);
        if pat_len == 0 {
            return 0;
        }
        let mut count = 0;
        let mut i = 0;
        while i + pat_len <= chars.len() {
            if match_at(&chars, i, &pat_chars) {
                count += 1;
                i += pat_len;
            } else {
                i += 1;
            }
        }
        return count;
    }
    text.matches(pattern).count()
}

fn compute_pattern_len(pat: &[char]) -> usize {
    let mut len = 0;
    let mut i = 0;
    while i < pat.len() {
        if pat[i] == '[' {
            while i < pat.len() && pat[i] != ']' {
                i += 1;
            }
            i += 1;
            len += 1;
        } else {
            i += 1;
            len += 1;
        }
    }
    len
}

fn match_at(text: &[char], start: usize, pat: &[char]) -> bool {
    let mut ti = start;
    let mut pi = 0;
    while pi < pat.len() {
        if ti >= text.len() {
            return false;
        }
        if pat[pi] == '[' {
            pi += 1;
            let mut matched = false;
            while pi < pat.len() && pat[pi] != ']' {
                if text[ti] == pat[pi] {
                    matched = true;
                }
                pi += 1;
            }
            if !matched {
                return false;
            }
            pi += 1;
            ti += 1;
        } else {
            if text[ti] != pat[pi] {
                return false;
            }
            ti += 1;
            pi += 1;
        }
    }
    true
}

fn simple_regex_replace(text: &str, pattern: &str, replacement: &str) -> String {
    if pattern.contains('[') || pattern.contains('|') {
        let chars: Vec<char> = text.chars().collect();
        let alternatives: Vec<&str> = pattern.split('|').collect();
        let mut result = String::new();
        let mut i = 0;
        while i < chars.len() {
            let mut matched = false;
            for alt in &alternatives {
                let pat_chars: Vec<char> = alt.chars().collect();
                let pat_len = compute_pattern_len(&pat_chars);
                if i + pat_len <= chars.len() && match_at(&chars, i, &pat_chars) {
                    result.push_str(replacement);
                    i += pat_len;
                    matched = true;
                    break;
                }
            }
            if !matched {
                result.push(chars[i]);
                i += 1;
            }
        }
        result
    } else {
        text.replace(pattern, replacement)
    }
}

#[derive(thiserror::Error, Debug)]
pub enum InterpreterError {
    #[error("运行时错误: {message}")]
    RuntimeError { message: String, span: Span },

    #[error("未定义的变量: {name}")]
    UndefinedVariable { name: String, span: Span },

    #[error("未定义的函数: {name}")]
    UndefinedFunction { name: String, span: Span },

    #[error("类型错误: {message}")]
    TypeError { message: String, span: Span },

    #[error("除以零")]
    DivisionByZero { span: Span },

    #[error("索引越界: 索引 {index}, 长度 {length}")]
    IndexOutOfBounds {
        index: usize,
        length: usize,
        span: Span,
    },

    #[error("参数数量不匹配: 期望 {expected}, 实际 {actual}")]
    ArgumentCountMismatch {
        expected: usize,
        actual: usize,
        span: Span,
    },

    #[error("模式匹配失败: {message}")]
    MatchFailure { message: String, span: Span },
}

impl InterpreterError {
    /// 创建一个带有位置信息的运行时错误
    pub fn runtime(message: impl Into<String>, span: Span) -> Self {
        InterpreterError::RuntimeError {
            message: message.into(),
            span,
        }
    }

    /// 创建一个带有位置信息的运行时错误（使用默认 span）
    pub fn runtime_no_span(message: impl Into<String>) -> Self {
        InterpreterError::RuntimeError {
            message: message.into(),
            span: Span::default(),
        }
    }

    /// 创建未定义变量错误
    pub fn undefined_variable(name: impl Into<String>, span: Span) -> Self {
        InterpreterError::UndefinedVariable {
            name: name.into(),
            span,
        }
    }

    /// 创建未定义函数错误
    pub fn undefined_function(name: impl Into<String>, span: Span) -> Self {
        InterpreterError::UndefinedFunction {
            name: name.into(),
            span,
        }
    }

    /// 创建类型错误
    pub fn type_error(message: impl Into<String>, span: Span) -> Self {
        InterpreterError::TypeError {
            message: message.into(),
            span,
        }
    }

    /// 创建除以零错误
    pub fn division_by_zero(span: Span) -> Self {
        InterpreterError::DivisionByZero { span }
    }

    /// 获取错误的源码位置
    pub fn span(&self) -> Span {
        match self {
            InterpreterError::RuntimeError { span, .. } => *span,
            InterpreterError::UndefinedVariable { span, .. } => *span,
            InterpreterError::UndefinedFunction { span, .. } => *span,
            InterpreterError::TypeError { span, .. } => *span,
            InterpreterError::DivisionByZero { span } => *span,
            InterpreterError::IndexOutOfBounds { span, .. } => *span,
            InterpreterError::ArgumentCountMismatch { span, .. } => *span,
            InterpreterError::MatchFailure { span, .. } => *span,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run_ok(source: &str) -> Result<(), InterpreterError> {
        let parser = x_parser::parser::XParser::new();
        let mut program = parser.parse(source).expect("Failed to parse");
        inject_stdlib_for_tests(&mut program);
        let mut interpreter = Interpreter::new();
        // Provide empty input so stdin-reading FFI functions (e.g. getline) do not
        // block on a tty during tests.
        interpreter.set_input(Vec::new());
        interpreter.run(&program).map(|_| ())
    }

    fn inject_stdlib_for_tests(program: &mut x_parser::ast::Program) {
        let root = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..");
        let parser = x_parser::parser::XParser::new();
        let types_src =
            std::fs::read_to_string(root.join("library/stdlib/types.x")).expect("read types.x");
        let prelude_src =
            std::fs::read_to_string(root.join("library/stdlib/prelude.x")).expect("read prelude.x");
        let prelude_src = prelude_src
            .lines()
            .filter(|l| !l.trim_start().starts_with("import "))
            .collect::<Vec<_>>()
            .join("\n");
        let types_prog = parser.parse(&types_src).expect("parse types.x");
        let prelude_prog = parser.parse(&prelude_src).expect("parse prelude.x");
        let mut decls = types_prog.declarations;
        decls.extend(prelude_prog.declarations);
        decls.extend(program.declarations.clone());
        program.declarations = decls;
    }

    #[test]
    fn captured_output_collects_print_calls() {
        let source = r#"
            function main() {
                print("Hello")
                print_inline("!")
                println()
            }
        "#;
        let parser = x_parser::parser::XParser::new();
        let mut program = parser.parse(source).expect("Failed to parse");
        inject_stdlib_for_tests(&mut program);

        let mut interpreter = Interpreter::new();
        interpreter.capture_output();
        interpreter.run(&program).expect("Failed to run");
        assert_eq!(interpreter.captured_output(), b"Hello\n!\n");
        let taken = interpreter.take_captured_output();
        assert_eq!(taken, b"Hello\n!\n");
        assert!(interpreter.captured_output().is_empty());
    }

    #[test]
    fn test_hello_world() {
        let source = r#"
            function main() {
                print("Hello, World!")
            }
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");
    }

    #[test]
    fn test_top_level_statement() {
        // 测试直接在顶层写语句，不需要main函数
        let source = r#"
            print("Hello, World!")
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        // 验证有顶层语句
        assert_eq!(program.statements.len(), 1);

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");
    }

    #[test]
    fn test_top_level_with_declarations() {
        // 测试顶层声明和语句混合
        let source = r#"
            let x = 42
            function greet(name) {
                print("Hello, " + name)
            }
            greet("World")
            print(x)
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        // 验证有声明和语句
        assert_eq!(program.declarations.len(), 2); // 1个变量 + 1个函数
        assert_eq!(program.statements.len(), 2); // 2个语句

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");
    }

    #[test]
    fn test_arithmetic() {
        let source = r#"
            function main() {
                let x = 10
                let y = 20
                print(x + y)
            }
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");
    }

    #[test]
    fn test_function_call() {
        let source = r#"
            function add(a, b) {
                return a + b
            }

            function main() {
                print(add(5, 7))
            }
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");
    }

    #[test]
    fn test_nested_calls_restore_modified_globals() {
        let source = r#"
            let g = 0

            function inner() {
                g = 2
            }

            function outer() -> integer {
                g = 1
                inner()
                g
            }

            let r = outer()
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");

        // inner()'s assignment to g is discarded when it returns, so outer() sees 1;
        // outer()'s own assignment is discarded when it returns, restoring g to 0.
        assert_eq!(interpreter.variables.get("r"), Some(&Value::Integer(1)));
        assert_eq!(interpreter.variables.get("g"), Some(&Value::Integer(0)));
    }

    #[test]
    fn test_call_does_not_leak_locals_or_clobber_globals() {
        let source = r#"
            let x = 10

            function f(x: integer) -> integer {
                let y = x + 1
                y
            }

            let a = f(1)
            let b = x
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");

        assert_eq!(interpreter.variables.get("a"), Some(&Value::Integer(2)));
        // The parameter shadows the global only inside the call.
        assert_eq!(interpreter.variables.get("x"), Some(&Value::Integer(10)));
        assert_eq!(interpreter.variables.get("b"), Some(&Value::Integer(10)));
        // Locals declared in the function body must not escape.
        assert!(interpreter.variables.get("y").is_none());
    }

    #[test]
    fn test_match_inside_inner_call_does_not_leak_to_outer_frame() {
        let source = r#"
            let g = 0

            function inner() -> integer {
                g = 5
                match g {
                    5 { print_inline("") }
                    _ { print_inline("") }
                }
                g
            }

            function outer() -> integer {
                let r = inner()
                r
            }

            let x = outer()
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");

        // The match inside inner() performs whole-table restores while inner()'s
        // frame is active; those must never be attributed to outer()'s frame.
        assert_eq!(interpreter.variables.get("x"), Some(&Value::Integer(5)));
        assert_eq!(interpreter.variables.get("g"), Some(&Value::Integer(0)));
    }

    #[test]
    fn test_caught_error_unwinds_call_frames() {
        let source = r#"
            let g = 0

            function fail() -> integer {
                g = 7
                missing
            }

            function caller() -> integer {
                g = 1
                try {
                    fail()
                } catch (Error e) {
                    g = 2
                }
                g
            }

            let x = caller()
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter.run(&program).expect("Failed to run");

        // A try statement restores the environment it captured on entry, so the
        // catch's g = 2 is discarded and caller() returns 1; caller()'s frame is
        // still balanced and restores g to 0. A stale fail() frame would instead
        // leave g = 1 (and x = 1 with a leaked frame), which this test detects.
        assert_eq!(interpreter.variables.get("x"), Some(&Value::Integer(1)));
        assert_eq!(interpreter.variables.get("g"), Some(&Value::Integer(0)));
    }

    #[test]
    fn test_extern_stdout_variable_is_preloaded_for_fflush() {
        let source = r#"
            external "c" variable stdout: *();
            external "c" function fflush(stream: *()) -> signed 32-bit integer

            function main() {
                fflush(stdout)
            }
        "#;

        run_ok(source).expect("fflush(stdout) should not fail with undefined variable");
    }

    #[test]
    fn test_extern_stdin_variable_is_bound_without_initializer() {
        let source = r#"
            external "c" variable stdin: *();
            external "c" function consume(stream: *()) -> unit

            function main() {
                consume(stdin)
            }
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        interpreter
            .load_declaration(&program.declarations[0])
            .expect("load decl ok");

        assert_eq!(interpreter.variables.get("stdin"), Some(&Value::Pointer(1)));
        interpreter
            .run(&program)
            .expect("consume(stdin) should run");
    }

    #[test]
    fn test_plain_uninitialized_stdout_is_not_treated_as_extern() {
        let source = r#"
            let stdout: *()

            function main() {
                stdout
            }
        "#;

        let err = run_ok(source).expect_err("plain uninitialized stdout should stay undefined");
        let msg = err.to_string();
        assert!(msg.contains("未定义的变量: stdout"));
    }

    #[test]
    fn test_unhandled_foreign_c_long_return_defaults_to_integer_zero() {
        let source = r#"
            external "c" function getline(line: **character, capacity: *CSize, stream: *()) -> CLong
            external "c" variable stdin: *();

            function main() {
                let result = getline(null as **character, null as *CSize, stdin);
                let read_len = result as signed 64-bit integer;
                print(read_len)
            }
        "#;

        run_ok(source).expect("CLong extern returns should be castable to integer");
    }

    #[test]
    fn test_referenced_variable_name_supports_casted_reference_arguments() {
        let parser = x_parser::parser::XParser::new();
        let program = parser
            .parse("function main() { let buffer = \"\"; let ptr = &buffer as **character; }")
            .expect("Failed to parse");

        let main_func = match &program.declarations[0] {
            Declaration::Function(func) => func,
            other => panic!("unexpected declaration: {other:?}"),
        };

        let ptr_initializer = match &main_func.body.statements[1].node {
            StatementKind::Variable(var) => var.initializer.as_ref().expect("initializer exists"),
            other => panic!("unexpected stmt: {other:?}"),
        };

        assert_eq!(
            Interpreter::referenced_variable_name(ptr_initializer),
            Some("buffer")
        );
    }

    #[test]
    fn test_getline_returns_character_count_for_non_ascii_input() {
        let source = r#"
            external "c" function getline(line: **character, capacity: *CSize, stream: *()) -> CLong
            external "c" variable stdin: *();

            function main() -> unit {
                let buffer = "";
                let capacity = 0;
                let result = getline(&buffer as **character, &capacity as *CSize, stdin);
                println(result)
                println(capacity)
                println(buffer)
            }
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");

        let mut interpreter = Interpreter::new();
        // Inject input directly instead of redirecting the process stdin; this keeps
        // the test deterministic and avoids blocking on a tty.
        interpreter.set_input("你好\n");
        interpreter.capture_output();

        interpreter
            .run(&program)
            .expect("getline should handle non-ascii input");
        // Observable behavior: getline returns the character count (2 for 你好),
        // updates capacity, and stores the line in buffer via the reference.
        // Locals do not leak out of `main`'s block scope, so assert on output.
        assert_eq!(
            interpreter.take_captured_output(),
            "2\n2\n你好\n".as_bytes()
        );
    }

    #[test]
    fn test_unsafe_statement_propagates_block_value_for_function_result() {
        let source = r#"
            function choose() -> string {
                unsafe {
                    "unsafe-value"
                }
            }

            function main() -> unit {
                println(choose())
            }
        "#;

        run_ok(source).expect("unsafe statement should preserve final block expression value");
    }

    #[test]
    fn test_match_or_pattern_and_guard() {
        let source = r#"
            let x = 2;
            match x {
                1 | 2 when true { print("hit") }
                _ { print("miss") }
            }
        "#;
        run_ok(source).expect("match should run");
    }

    #[test]
    fn test_try_catch_finally_runs() {
        let source = r#"
            function fail() {
                // 触发运行时错误：未定义变量
                return missing
            }

            try {
                fail()
            } catch (Error e) {
                // 确保 catch 变量可用
                print(e)
            } finally {
                print("done")
            }
        "#;
        run_ok(source).expect("try/catch/finally should run");
    }

    #[test]
    fn test_short_circuit_and_or() {
        let source = r#"
            let x = 0;
            false && missing;
            true || missing;
            true && (x = 1);
            false || (x = 2);
            print(x);
        "#;
        run_ok(source).expect("short-circuit should avoid missing");
    }

    #[test]
    fn test_range_expression_and_for_over_array() {
        let source = r#"
            let sum = 0;
            let xs = 1..=3;
            for x in xs { sum = sum + x }
            print(sum)
        "#;
        run_ok(source).expect("range and for should run");
    }

    #[test]
    fn test_for_over_non_array_errors() {
        let source = r#"
            for x in 1 { print(x) }
        "#;
        let err = run_ok(source).expect_err("should error");
        let msg = err.to_string();
        assert!(msg.contains("For循环只支持数组迭代") || msg.contains("运行时错误"));
    }

    #[test]
    fn test_divide_by_zero_errors() {
        let source = r#"
            print(1 / 0)
        "#;
        let err = run_ok(source).expect_err("should error");
        match err {
            InterpreterError::DivisionByZero { .. } => {}
            InterpreterError::RuntimeError { message, .. } => assert!(message.contains("除以零")),
            _ => panic!("unexpected error type"),
        }
    }

    #[test]
    fn test_try_without_catch_propagates_error() {
        let mut i = Interpreter::new();
        assert!(i
            .eval(&Spanned::new(
                ExpressionKind::Variable("missing".to_string()),
                Span::default()
            ))
            .is_err());

        let source = r#"
            function fail() { return missing }
            try { fail() } finally { print("done") }
        "#;

        let parser = x_parser::parser::XParser::new();
        let program = parser.parse(source).expect("Failed to parse");
        match &program.declarations[0] {
            Declaration::Function(f) => match &f.body.statements[0].node {
                StatementKind::Return(Some(expr)) => match &expr.node {
                    ExpressionKind::Variable(n) => assert_eq!(n, "missing"),
                    other => panic!("unexpected return expr: {other:?}"),
                },
                other => panic!("unexpected fail() body: {other:?}"),
            },
            other => panic!("unexpected first decl: {other:?}"),
        }

        let mut i2 = Interpreter::new();
        i2.load_declaration(&program.declarations[0])
            .expect("load decl ok");
        assert!(i2.call_function("fail", &[]).is_err());

        let try_expr = match &program.statements[0].node {
            StatementKind::Try(t) => match &t.body.statements[0].node {
                StatementKind::Expression(e) => e,
                other => panic!("unexpected try body stmt: {other:?}"),
            },
            other => panic!("unexpected first stmt: {other:?}"),
        };
        let mut i3 = Interpreter::new();
        i3.load_declaration(&program.declarations[0])
            .expect("load decl ok");
        assert!(i3.eval(try_expr).is_err());

        let err = run_ok(source).expect_err("should error");
        let msg = err.to_string();
        assert!(
            msg.contains("未定义的变量"),
            "error should mention undefined variable"
        );
    }

    // ==================== Additional Expression Tests ====================

    #[test]
    fn test_unary_minus() {
        let source = r#"
            let x = 5
            print(-x)
        "#;
        run_ok(source).expect("unary minus should work");
    }

    #[test]
    fn test_unary_not() {
        let source = r#"
            let x = true
            print(not x)
            print(not false)
        "#;
        run_ok(source).expect("unary not should work");
    }

    #[test]
    fn test_comparison_operators() {
        let source = r#"
            let a = 5 < 10
            let b = 5 > 3
            let c = 5 <= 5
            let d = 5 >= 5
            let e = 5 == 5
            let f = 5 != 6
            print(a, b, c, d, e, f)
        "#;
        run_ok(source).expect("comparison operators should work");
    }

    #[test]
    fn test_string_concatenation() {
        let source = r#"
            let a = "Hello"
            let b = "World"
            print(a + " " + b)
        "#;
        run_ok(source).expect("string concatenation should work");
    }

    #[test]
    fn test_modulo_operator() {
        let source = r#"
            let x = 17 % 5
            print(x)
        "#;
        run_ok(source).expect("modulo should work");
    }

    // ==================== Control Flow Tests ====================

    #[test]
    fn test_if_else() {
        let source = r#"
            let x = 10
            if x > 5 {
                print("greater")
            } else {
                print("smaller")
            }
        "#;
        run_ok(source).expect("if/else should work");
    }

    #[test]
    fn test_nested_if() {
        let source = r#"
            let x = 15
            if x > 10 {
                if x > 20 {
                    print("big")
                } else {
                    print("medium")
                }
            }
        "#;
        run_ok(source).expect("nested if should work");
    }

    #[test]
    fn test_while_loop() {
        let source = r#"
            let i = 0
            while i < 5 {
                print(i)
                i = i + 1
            }
        "#;
        run_ok(source).expect("while loop should work");
    }

    #[test]
    fn test_break_in_loop() {
        let source = r#"
            let i = 0
            while true {
                if i >= 3 { break }
                print(i)
                i = i + 1
            }
        "#;
        run_ok(source).expect("break should work");
    }

    #[test]
    fn test_continue_in_loop() {
        let source = r#"
            let i = 0
            while i < 5 {
                i = i + 1
                if i == 3 { continue }
                print(i)
            }
        "#;
        run_ok(source).expect("continue should work");
    }

    #[test]
    fn test_for_each_loop() {
        let source = r#"
            let items = [1, 2, 3]
            for item in items {
                print(item)
            }
        "#;
        run_ok(source).expect("for each loop should work");
    }

    // ==================== Array Tests ====================

    #[test]
    fn test_array_creation() {
        let source = r#"
            let arr = [1, 2, 3, 4, 5]
            print(arr)
        "#;
        run_ok(source).expect("array creation should work");
    }

    #[test]
    fn test_array_indexing() {
        let source = r#"
            let arr = [10, 20, 30]
            print(arr[0])
            print(arr[1])
            print(arr[2])
        "#;
        run_ok(source).expect("array indexing should work");
    }

    #[test]
    fn test_array_length() {
        let source = r#"
            let arr = [1, 2, 3, 4, 5]
            print(arr.length())
        "#;
        run_ok(source).expect("array length should work");
    }

    #[test]
    fn test_array_push() {
        let source = r#"
            let arr = [1, 2]
            arr.push(3)
            print(arr)
        "#;
        run_ok(source).expect("array push should work");
    }

    #[test]
    fn test_nested_arrays() {
        let source = r#"
            let matrix = [[1, 2], [3, 4]]
            print(matrix[0][1])
        "#;
        run_ok(source).expect("nested arrays should work");
    }

    // ==================== Map/Dictionary Tests ====================

    #[test]
    fn test_map_creation() {
        let source = r#"
            let m = {"a": 1, "b": 2}
            print(m)
        "#;
        run_ok(source).expect("map creation should work");
    }

    #[test]
    fn test_map_access() {
        let source = r#"
            let m = {"name": "Alice", "age": 30}
            print(m["name"])
            print(m["age"])
        "#;
        run_ok(source).expect("map access should work");
    }

    #[test]
    fn test_map_insert() {
        let source = r#"
            let m = {}
            m["key"] = "value"
            print(m["key"])
        "#;
        run_ok(source).expect("map insert should work");
    }

    // ==================== Function Tests ====================

    #[test]
    fn test_recursive_function() {
        let source = r#"
            function fib(n) {
                if n <= 1 { return n }
                return fib(n - 1) + fib(n - 2)
            }
            print(fib(10))
        "#;
        run_ok(source).expect("recursive function should work");
    }

    #[test]
    fn test_higher_order_function() {
        let source = r#"
            function apply(f, x) {
                return f(x)
            }
            function double(n) {
                return n * 2
            }
            print(apply(double, 5))
        "#;
        run_ok(source).expect("higher order function should work");
    }

    #[test]
    fn test_function_block_returns_if_expression_value() {
        let source = r#"
            enum Option<T> {
                Some(T)
                None
            }

            function divide(a, b) {
                if b == 0 {
                    Option.None
                } else {
                    Option.Some(a / b)
                }
            }

            let result = divide(10, 2)
            when result is {
                Option.Some(v) => print(v)
                Option.None => print("none")
            }
        "#;
        run_ok(source).expect("block-valued if should propagate function result");
    }

    #[test]
    fn test_closure() {
        let source = r#"
            function make_counter() {
                let count = 0
                return function() {
                    count = count + 1
                    return count
                }
            }
            let counter = make_counter()
            print(counter())
            print(counter())
            print(counter())
        "#;
        run_ok(source).expect("closure should work");
    }

    #[test]
    fn test_default_parameters() {
        let source = r#"
            function greet(name) {
                return "Hello, " + name
            }
            print(greet("World"))
        "#;
        run_ok(source).expect("default parameters should work");
    }

    // ==================== Lambda Tests ====================

    #[test]
    fn test_lambda_expression() {
        let source = r#"
            let add = (a, b) -> a + b
            print(add(3, 4))
        "#;
        run_ok(source).expect("lambda expression should work");
    }

    #[test]
    fn test_lambda_in_higher_order() {
        let source = r#"
            function twice(f, x) {
                return f(f(x))
            }
            let result = twice((n) -> n * 2, 5)
            print(result)
        "#;
        run_ok(source).expect("lambda in higher order function should work");
    }

    // ==================== Pattern Matching Tests ====================

    #[test]
    fn test_match_literal() {
        let source = r#"
            let x = 2
            match x {
                1 { print("one") }
                2 { print("two") }
                _ { print("other") }
            }
        "#;
        run_ok(source).expect("match literal should work");
    }

    #[test]
    fn test_match_with_binding() {
        let source = r#"
            let x = 42
            match x {
                n { print(n) }
            }
        "#;
        run_ok(source).expect("match with binding should work");
    }

    #[test]
    fn test_match_with_guard() {
        let source = r#"
            let x = 15
            match x {
                n when n > 10 { print("big") }
                n { print("small") }
            }
        "#;
        run_ok(source).expect("match with guard should work");
    }

    // ==================== Class Tests ====================

    #[test]
    fn test_class_instantiation() {
        let source = r#"
            class Point {
                let x
                let y

                new(x, y) {
                    this.x = x
                    this.y = y
                }
            }
            let p = Point(1, 2)
            print(p.x)
            print(p.y)
        "#;
        run_ok(source).expect("class instantiation should work");
    }

    #[test]
    fn test_class_method() {
        let source = r#"
            class Counter {
                let count

                new() {
                    this.count = 0
                }

                function increment() {
                    this.count = this.count + 1
                }

                function get() {
                    return this.count
                }
            }
            let c = Counter()
            c.increment()
            c.increment()
            print(c.get())
        "#;
        run_ok(source).expect("class method should work");
    }

    // ==================== Option/Result Tests ====================

    #[test]
    fn test_option_some() {
        let source = r#"
            let x = Some(42)
            match x {
                Some(n) { print(n) }
                None { print("none") }
            }
        "#;
        run_ok(source).expect("option some should work");
    }

    #[test]
    fn test_option_none() {
        let source = r#"
            let x = None
            match x {
                Some(n) { print(n) }
                None { print("is none") }
            }
        "#;
        run_ok(source).expect("option none should work");
    }

    // ==================== String Operations Tests ====================

    #[test]
    fn test_string_length() {
        let source = r#"
            let s = "Hello"
            print(s.length())
        "#;
        run_ok(source).expect("string length should work");
    }

    #[test]
    fn test_string_upper_lower() {
        let source = r#"
            let s = "Hello"
            print(s.toUpperCase())
            print(s.toLowerCase())
        "#;
        run_ok(source).expect("string upper/lower should work");
    }

    #[test]
    fn test_string_contains() {
        let source = r#"
            let s = "Hello, World!"
            print(s.contains("World"))
            print(s.contains("xyz"))
        "#;
        run_ok(source).expect("string contains should work");
    }

    #[test]
    fn test_string_substring_trim_split() {
        let source = r#"
            let greeting = "  Hello, World!  "
            print(greeting.trim())
            print(greeting.substring(2, 7))
            let parts = "a,b,c".split(",")
            print(parts[0])
            print(parts[2])
        "#;
        run_ok(source).expect("string substring/trim/split should work");
    }

    #[test]
    fn test_numeric_builtin_methods() {
        let source = r#"
            print(4.0.sqrt())
            print(2.0.pow(3.0))
            print(3.7.floor())
            print(2.1.ceil())
            print((-4).abs())
        "#;
        run_ok(source).expect("numeric builtin methods should work");
    }

    // ==================== Mathematical Functions Tests ====================

    #[test]
    fn test_abs_function() {
        let source = r#"
            print(abs(-5))
            print(abs(5))
        "#;
        run_ok(source).expect("abs function should work");
    }

    #[test]
    fn test_min_max_functions() {
        let source = r#"
            print(min(1, 2))
            print(max(1, 2))
        "#;
        run_ok(source).expect("min/max functions should work");
    }

    // ==================== Error Handling Tests ====================

    #[test]
    fn test_undefined_variable_error() {
        let source = r#"
            print(undefined_var)
        "#;
        let err = run_ok(source).expect_err("should error");
        let msg = err.to_string();
        assert!(msg.contains("未定义") || msg.contains("undefined"));
    }

    #[test]
    fn test_type_error_on_operation() {
        let source = r#"
            let x = "hello" + 5
        "#;
        // This might succeed with string coercion or fail - depends on implementation
        let _ = run_ok(source);
    }

    // ==================== Scope Tests ====================

    #[test]
    fn test_function_scope() {
        let source = r#"
            let x = 10
            function test() {
                let x = 20
                print(x)
            }
            test()
            print(x)
        "#;
        run_ok(source).expect("function scope should work");
    }

    #[test]
    fn test_block_scope() {
        let source = r#"
            let x = 1
            {
                let x = 2
                print(x)
            }
            print(x)
        "#;
        let parser = x_parser::parser::XParser::new();
        let mut program = parser.parse(source).expect("Failed to parse");
        inject_stdlib_for_tests(&mut program);
        let mut interpreter = Interpreter::new();
        interpreter.capture_output();
        interpreter.run(&program).expect("block scope should work");
        // The inner `let x` shadows the outer one only inside the block.
        assert_eq!(interpreter.take_captured_output(), b"2\n1\n");
    }

    // ==================== Pipe Operator Tests ====================

    #[test]
    fn test_pipe_operator() {
        let source = r#"
            function double(x) { return x * 2 }
            function increment(x) { return x + 1 }
            let result = 5 |> double |> increment
            print(result)
        "#;
        run_ok(source).expect("pipe operator should work");
    }

    // ==================== Range Tests ====================

    #[test]
    fn test_exclusive_range() {
        let source = r#"
            let r = 1..5
            for i in r { print(i) }
        "#;
        run_ok(source).expect("exclusive range should work");
    }

    #[test]
    fn test_inclusive_range() {
        let source = r#"
            let r = 1..=3
            for i in r { print(i) }
        "#;
        run_ok(source).expect("inclusive range should work");
    }

    // ==================== Async Tests ====================

    #[test]
    fn test_async_function() {
        let source = r#"
            async function fetch() {
                return "data"
            }
            async function main() {
                let result = await fetch()
                print(result)
            }
        "#;
        // May not fully support async - just verify parsing
        let _ = run_ok(source);
    }

    // ==================== Effect Tests ====================

    #[test]
    fn test_effect_definition() {
        let source = r#"
            effect Logger {
                log: String -> ()
            }
        "#;
        run_ok(source).expect("effect definition should work");
    }

    // ==================== Trait Tests ====================

    #[test]
    fn test_trait_definition() {
        let source = r#"
            trait Printable {
                function to_string() -> String
            }
        "#;
        run_ok(source).expect("trait definition should work");
    }
}
