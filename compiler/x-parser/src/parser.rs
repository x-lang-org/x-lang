use crate::ast::{
    spanned, BinaryOp, Block, CatchClause, ClassDecl, ClassMember, ClassModifiers, ConstructorDecl,
    Declaration, DoWhileStatement, Effect, EffectDecl, EnumDecl, EnumVariant, EnumVariantData,
    ExportDecl, Expression, ExpressionKind, ExternFunctionDecl, ForStatement, FunctionDecl,
    IfStatement, ImplementDecl, ImportDecl, ImportSymbol, LayoutAttr, Literal, MatchCase,
    MatchStatement, MethodModifiers, ModuleDecl, Newtype, Parameter, Pattern, Program, RecordDecl,
    Statement, StatementKind, TraitDecl, TryStatement, Type, TypeAlias, TypeConstraint,
    TypeParameter, UnaryOp, UnsignedWidth, VariableDecl, Visibility, WaitType, WhileStatement,
};
use crate::errors::ParseError;
use x_base::CancellationToken;
use x_lexer::span::Span;
use x_lexer::token::Token;
use x_lexer::TokenIterator;

/// Recursive-descent parser for X source files.
///
/// A parser created with [`XParser::with_cancel`] polls the token at
/// declaration and statement boundaries and stops with
/// [`ParseError::Cancelled`]; [`XParser::new`] never polls.
#[derive(Debug, Default)]
pub struct XParser {
    cancel: Option<CancellationToken>,
}

/// 数字字面量允许 `_` 作为可读性分隔符（`1_000_000`、`0xFF_FF`、`1_000.5`）；
/// lexer 原样保留下划线，解析前统一去掉。
fn strip_digit_separators(s: &str) -> String {
    s.chars().filter(|c| *c != '_').collect()
}

impl XParser {
    fn token_to_identifier_name(&self, token: Token) -> Option<String> {
        match token {
            Token::Ident(name) => Some(name),
            Token::Operation => Some("operation".to_string()),
            Token::Eq => Some("eq".to_string()),
            Token::Ne => Some("ne".to_string()),
            Token::SelfLower => Some("self".to_string()),
            // 关键字也可以作为标识符名称用于变量绑定/模式匹配
            Token::Val => Some("val".to_string()),
            Token::Let => Some("let".to_string()),
            Token::Given => Some("given".to_string()),
            Token::Await => Some("await".to_string()),
            Token::Needs => Some("needs".to_string()),
            _ => None,
        }
    }

    #[allow(clippy::new_without_default)]
    pub fn new() -> Self {
        Self::default()
    }

    /// Creates a parser that stops when `cancel` is signalled.
    #[must_use]
    pub fn with_cancel(cancel: CancellationToken) -> Self {
        Self {
            cancel: Some(cancel),
        }
    }

    fn check_cancel(&self) -> Result<(), ParseError> {
        match &self.cancel {
            Some(cancel) if cancel.is_cancelled() => Err(ParseError::Cancelled),
            _ => Ok(()),
        }
    }

    pub fn parse(&self, input: &str) -> Result<Program, ParseError> {
        let mut token_iter = TokenIterator::new(input);
        self.parse_program(&mut token_iter)
    }

    fn err(&self, msg: impl Into<String>, ti: &TokenIterator) -> ParseError {
        ParseError::SyntaxError {
            message: msg.into(),
            span: ti.last_span,
        }
    }

    fn expect_token(&self, ti: &mut TokenIterator, expected: &str) -> Result<Token, ParseError> {
        match ti.next() {
            Some(Ok((tok, _))) => Ok(tok),
            Some(Err(e)) => Err(self.err(e.to_string(), ti)),
            None => Err(self.err(format!("期望 {}，但到达文件末尾", expected), ti)),
        }
    }

    /// 获取当前的 Span
    fn current_span(&self, ti: &TokenIterator) -> Span {
        ti.last_span.unwrap_or_default()
    }

    /// 创建带位置信息的表达式
    fn mk_expr(&self, ti: &TokenIterator, kind: ExpressionKind) -> Expression {
        spanned(kind, self.current_span(ti))
    }

    /// 创建带指定位置的表达式
    #[allow(dead_code)]
    fn mk_expr_from_span(&self, kind: ExpressionKind, span: Span) -> Expression {
        spanned(kind, span)
    }

    /// 创建带位置信息的语句
    fn mk_stmt(&self, ti: &TokenIterator, kind: StatementKind) -> Statement {
        spanned(kind, self.current_span(ti))
    }

    fn parse_program(&self, ti: &mut TokenIterator) -> Result<Program, ParseError> {
        let mut declarations = Vec::new();
        let mut statements = Vec::new();

        while let Some(token_result) = ti.peek().cloned() {
            self.check_cancel()?;
            match token_result {
                Ok((token, _)) if Self::is_function_decl_token(&token) => {
                    ti.next();
                    declarations.push(Declaration::Function(self.parse_function(
                        ti,
                        false,
                        MethodModifiers::default(),
                    )?));
                }
                Ok((Token::AtSign, _)) => {
                    // 跳过装饰器: @decorator 或 @decorator(args)
                    ti.next(); // consume @
                    self.expect_token(ti, "装饰器名称")?;
                    // 跳过可选的参数 (装饰器调用)
                    if matches!(ti.peek(), Some(Ok((Token::LeftParen, _)))) {
                        ti.next(); // consume (
                        let mut paren_depth = 1;
                        while paren_depth > 0 {
                            match ti.next() {
                                Some(Ok((Token::LeftParen, _))) => paren_depth += 1,
                                Some(Ok((Token::RightParen, _))) => paren_depth -= 1,
                                Some(Ok(_)) => {}
                                _ => break,
                            }
                        }
                    }
                    // 检查是否有分号结束（单行装饰器语法）
                    if matches!(ti.peek(), Some(Ok((Token::Semicolon, _)))) {
                        ti.next();
                    }
                    // 继续解析下一个声明
                }
                Ok((Token::Let, _)) => {
                    ti.next();
                    let is_constant = self.eat_constant(ti);
                    let m = self.eat_mut(ti);
                    let mut var = self.parse_variable(ti, m)?;
                    var.is_constant = is_constant;
                    declarations.push(Declaration::Variable(var));
                }
                Ok((Token::Constant, _)) => {
                    ti.next();
                    let mut var = self.parse_variable(ti, false)?;
                    var.is_constant = true;
                    declarations.push(Declaration::Variable(var));
                }
                Ok((Token::Val, _)) => {
                    ti.next();
                    declarations.push(Declaration::Variable(self.parse_variable(ti, false)?));
                }
                Ok((Token::Var, _)) => {
                    ti.next();
                    declarations.push(Declaration::Variable(self.parse_variable(ti, true)?));
                }
                Ok((Token::Const, _)) => {
                    ti.next();
                    declarations.push(Declaration::Variable(self.parse_variable(ti, false)?));
                }
                Ok((Token::Static, _)) => {
                    ti.next();
                    let is_mutable = self.eat_mut(ti);
                    declarations.push(Declaration::Variable(self.parse_variable(ti, is_mutable)?));
                }
                Ok((Token::Type, _)) => {
                    ti.next();
                    declarations.push(Declaration::TypeAlias(self.parse_type_alias(ti)?));
                }
                Ok((Token::Newtype, _)) => {
                    ti.next();
                    declarations.push(Declaration::Newtype(self.parse_newtype(ti)?));
                }
                Ok((Token::Import, _)) => {
                    ti.next();
                    declarations.push(Declaration::Import(self.parse_import(ti)?));
                }
                Ok((Token::Module, _)) => {
                    ti.next();
                    declarations.push(Declaration::Module(self.parse_module(ti)?));
                }
                Ok((Token::Export, _)) => {
                    ti.next();
                    // Check if export is a modifier followed by a declaration (export function, export class, etc.)
                    match ti.peek().cloned() {
                        Some(Ok((token, _))) if Self::is_function_decl_token(&token) => {
                            ti.next();
                            let func =
                                self.parse_function(ti, false, MethodModifiers::default())?;
                            // Add export by adding an export declaration for the function name
                            let name = func.name.clone();
                            declarations.push(Declaration::Function(func));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Class, _))) => {
                            ti.next();
                            let class = self.parse_class(ti)?;
                            let name = class.name.clone();
                            declarations.push(Declaration::Class(class));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Enum, _))) => {
                            ti.next();
                            let enum_ = self.parse_enum(ti)?;
                            let name = enum_.name.clone();
                            declarations.push(Declaration::Enum(enum_));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Type, _))) => {
                            ti.next();
                            let alias = self.parse_type_alias(ti)?;
                            let name = alias.name.clone();
                            declarations.push(Declaration::TypeAlias(alias));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Newtype, _))) => {
                            ti.next();
                            let newtype = self.parse_newtype(ti)?;
                            let name = newtype.name.clone();
                            declarations.push(Declaration::Newtype(newtype));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Trait, _))) | Some(Ok((Token::Interface, _))) => {
                            ti.next();
                            let trait_ = self.parse_trait(ti)?;
                            let name = trait_.name.clone();
                            declarations.push(Declaration::Trait(trait_));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Struct, _))) | Some(Ok((Token::Record, _))) => {
                            ti.next();
                            let record = self.parse_record(ti)?;
                            let name = record.name.clone();
                            declarations.push(Declaration::Record(record));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Effect, _))) => {
                            ti.next();
                            let effect = self.parse_effect(ti)?;
                            let name = effect.name.clone();
                            declarations.push(Declaration::Effect(effect));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        Some(Ok((Token::Let, _)))
                        | Some(Ok((Token::Constant, _)))
                        | Some(Ok((Token::Val, _)))
                        | Some(Ok((Token::Var, _)))
                        | Some(Ok((Token::Const, _)))
                        | Some(Ok((Token::Static, _))) => {
                            let next_tok = ti.next().unwrap().unwrap().0;
                            let var = match next_tok {
                                Token::Let => {
                                    let is_constant = self.eat_constant(ti);
                                    let m = self.eat_mut(ti);
                                    let mut v = self.parse_variable(ti, m)?;
                                    v.is_constant = is_constant;
                                    v
                                }
                                Token::Constant => {
                                    let mut v = self.parse_variable(ti, false)?;
                                    v.is_constant = true;
                                    v
                                }
                                Token::Val => self.parse_variable(ti, false)?,
                                Token::Var => self.parse_variable(ti, true)?,
                                Token::Const => {
                                    let mut v = self.parse_variable(ti, false)?;
                                    v.is_constant = true;
                                    v
                                }
                                Token::Static => {
                                    let is_mutable = self.eat_mut(ti);
                                    self.parse_variable(ti, is_mutable)?
                                }
                                _ => unreachable!(),
                            };
                            let name = match var.simple_name() {
                                Some(n) => n.to_string(),
                                None => {
                                    return Err(self.err("期望导出变量有简单名称".to_string(), ti))
                                }
                            };
                            declarations.push(Declaration::Variable(var));
                            declarations.push(Declaration::Export(ExportDecl {
                                symbol: name,
                                span: self.current_span(ti),
                            }));
                        }
                        _ => {
                            // Traditional export declaration: export name;
                            declarations.push(Declaration::Export(self.parse_export(ti)?));
                        }
                    }
                }
                Ok((Token::Class, _)) => {
                    ti.next();
                    declarations.push(Declaration::Class(self.parse_class(ti)?));
                }
                Ok((Token::Struct, _)) | Ok((Token::Record, _)) => {
                    ti.next();
                    declarations.push(Declaration::Record(self.parse_record(ti)?));
                }
                Ok((Token::Trait, _)) => {
                    ti.next();
                    declarations.push(Declaration::Trait(self.parse_trait(ti)?));
                }
                Ok((Token::Implement, _)) => {
                    ti.next();
                    declarations.push(Declaration::Implement(self.parse_implement(ti)?));
                }
                Ok((Token::Interface, _)) => {
                    ti.next();
                    // interface 是 trait 的别名
                    declarations.push(Declaration::Trait(self.parse_trait(ti)?));
                }
                Ok((Token::Effect, _)) => {
                    ti.next();
                    declarations.push(Declaration::Effect(self.parse_effect(ti)?));
                }
                Ok((Token::Enum, _)) => {
                    ti.next();
                    declarations.push(Declaration::Enum(self.parse_enum(ti)?));
                }
                Ok((Token::Extern, _)) | Ok((Token::Foreign, _)) | Ok((Token::External, _)) => {
                    ti.next();
                    declarations.push(self.parse_extern_declaration(ti)?);
                }
                Ok((Token::Async, _)) => {
                    ti.next();
                    match ti.peek().cloned() {
                        Some(Ok((token, _))) if Self::is_function_decl_token(&token) => {
                            ti.next();
                            declarations.push(Declaration::Function(self.parse_function(
                                ti,
                                true,
                                MethodModifiers::default(),
                            )?));
                        }
                        _ => return Err(self.err("期望 'function' 在 'async' 之后", ti)),
                    }
                }
                Ok((Token::Public, _))
                | Ok((Token::Private, _))
                | Ok((Token::Protected, _))
                | Ok((Token::Internal, _)) => {
                    ti.next();
                    match ti.peek().cloned() {
                        Some(Ok((token, _))) if Self::is_function_decl_token(&token) => {
                            ti.next();
                            declarations.push(Declaration::Function(self.parse_function(
                                ti,
                                false,
                                MethodModifiers::default(),
                            )?));
                        }
                        _ => return Err(self.err("期望声明在可见性修饰符之后", ti)),
                    }
                }
                Ok((Token::Semicolon, _)) => {
                    ti.next();
                }
                Ok((Token::RightBrace, _)) => break,
                Ok(_) => {
                    // 尝试解析为顶级语句
                    let stmt = self.parse_statement(ti)?;
                    statements.push(stmt);
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }
        // Use a default span for now; in a more complete implementation,
        // we would track the start and end positions of the entire program
        let span = Span::default();
        Ok(Program {
            declarations,
            statements,
            span,
        })
    }

    fn is_function_decl_token(token: &Token) -> bool {
        matches!(token, Token::Function) || matches!(token, Token::Ident(name) if name == "fn")
    }

    fn parse_module(&self, ti: &mut TokenIterator) -> Result<ModuleDecl, ParseError> {
        let mut module_name = String::new();

        // 支持多级模块名：std.types 或 std::types
        let first_token = self.expect_token(ti, "模块名")?;
        match first_token {
            Token::Ident(n) => {
                module_name.push_str(&n);

                // 处理点号或双冒号分隔的路径
                loop {
                    match ti.peek() {
                        Some(Ok((Token::Dot, _))) => {
                            ti.next();
                            module_name.push('.');

                            let next_token = self.expect_token(ti, "标识符")?;
                            match next_token {
                                Token::Ident(name) => {
                                    module_name.push_str(&name);
                                }
                                _ => {
                                    return Err(self
                                        .err(format!("期望标识符，但得到 {:?}", next_token), ti));
                                }
                            }
                        }
                        Some(Ok((Token::DoubleColon, _))) => {
                            ti.next();
                            module_name.push_str("::");

                            let next_token = self.expect_token(ti, "标识符")?;
                            match next_token {
                                Token::Ident(name) => {
                                    module_name.push_str(&name);
                                }
                                _ => {
                                    return Err(self
                                        .err(format!("期望标识符，但得到 {:?}", next_token), ti));
                                }
                            }
                        }
                        _ => {
                            break;
                        }
                    }
                }
            }
            t => return Err(self.err(format!("期望模块名，但得到 {:?}", t), ti)),
        }

        self.eat_semi(ti);
        Ok(ModuleDecl {
            name: module_name,
            span: self.current_span(ti),
        })
    }

    fn parse_export(&self, ti: &mut TokenIterator) -> Result<ExportDecl, ParseError> {
        let symbol = match self.expect_token(ti, "导出符号")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望导出符号，但得到 {:?}", t), ti)),
        };
        self.eat_semi(ti);
        Ok(ExportDecl {
            symbol,
            span: self.current_span(ti),
        })
    }

    fn parse_import(&self, ti: &mut TokenIterator) -> Result<ImportDecl, ParseError> {
        let mut module_path = String::new();

        // 解析模块路径
        let token = self.expect_token(ti, "标识符或字符串")?;
        match token {
            Token::Ident(name) => {
                module_path.push_str(&name);

                // 处理点号或双冒号分隔的路径
                loop {
                    match ti.peek() {
                        Some(Ok((Token::Dot, _))) => {
                            let mut probe = ti.clone();
                            probe.next(); // consume '.'
                            match probe.peek() {
                                Some(Ok((Token::LeftBrace, _)))
                                | Some(Ok((Token::Asterisk, _))) => {
                                    break;
                                }
                                _ => {
                                    ti.next();
                                    module_path.push('.');

                                    let next_token = self.expect_token(ti, "标识符")?;
                                    match next_token {
                                        Token::Ident(name) => {
                                            module_path.push_str(&name);
                                        }
                                        _ => {
                                            return Err(self.err(
                                                format!("期望标识符，但得到 {:?}", next_token),
                                                ti,
                                            ));
                                        }
                                    }
                                }
                            }
                        }
                        Some(Ok((Token::DoubleColon, _))) => {
                            let mut probe = ti.clone();
                            probe.next(); // consume '::'
                            match probe.peek() {
                                Some(Ok((Token::LeftBrace, _)))
                                | Some(Ok((Token::Asterisk, _))) => {
                                    break;
                                }
                                _ => {
                                    ti.next();
                                    module_path.push_str("::");

                                    let next_token = self.expect_token(ti, "标识符")?;
                                    match next_token {
                                        Token::Ident(name) => {
                                            module_path.push_str(&name);
                                        }
                                        _ => {
                                            return Err(self.err(
                                                format!("期望标识符，但得到 {:?}", next_token),
                                                ti,
                                            ));
                                        }
                                    }
                                }
                            }
                        }
                        _ => {
                            break;
                        }
                    }
                }
            }
            Token::StringContent(path) => {
                // 处理字符串形式的路径
                module_path = path;
            }
            _ => {
                return Err(self.err(format!("期望标识符或字符串，但得到 {:?}", token), ti));
            }
        }

        let mut symbols = Vec::new();

        // 解析导入符号
        match ti.peek() {
            // 处理 import module as Alias 别名语法
            Some(Ok((Token::As, _))) => {
                ti.next(); // consume 'as'
                let alias_token = self.expect_token(ti, "标识符（别名）")?;
                match alias_token {
                    Token::Ident(alias_name) => {
                        // 带别名的单一导入，把模块路径最后一个分量作为符号别名
                        symbols.push(ImportSymbol::Named(module_path.clone(), Some(alias_name)));
                    }
                    _ => {
                        return Err(
                            self.err(format!("期望标识符（别名），但得到 {:?}", alias_token), ti)
                        );
                    }
                }
            }
            Some(Ok((Token::Dot, _))) | Some(Ok((Token::DoubleColon, _))) => {
                ti.next();

                match ti.peek() {
                    Some(Ok((Token::Asterisk, _))) => {
                        // 通配导入: import module.*
                        ti.next();
                        symbols.push(ImportSymbol::All);
                    }
                    Some(Ok((Token::LeftBrace, _))) => {
                        // 选择导入: import module.{a, b, c}
                        ti.next();

                        loop {
                            let token = self.expect_token(ti, "标识符")?;
                            match token {
                                Token::Ident(name) => {
                                    let mut alias = None;

                                    match ti.peek() {
                                        Some(Ok((Token::Ident(ref s), _))) if s == "as" => {
                                            ti.next();
                                            let alias_token = self.expect_token(ti, "标识符")?;
                                            match alias_token {
                                                Token::Ident(alias_name) => {
                                                    alias = Some(alias_name);
                                                }
                                                _ => {
                                                    return Err(self.err(
                                                        format!(
                                                            "期望标识符，但得到 {:?}",
                                                            alias_token
                                                        ),
                                                        ti,
                                                    ));
                                                }
                                            }
                                        }
                                        _ => {}
                                    }

                                    symbols.push(ImportSymbol::Named(name, alias));

                                    match ti.peek() {
                                        Some(Ok((Token::Comma, _))) => {
                                            ti.next();
                                        }
                                        Some(Ok((Token::RightBrace, _))) => {
                                            ti.next();
                                            break;
                                        }
                                        _ => {
                                            return Err(self.err("期望 , 或 }", ti));
                                        }
                                    }
                                }
                                _ => {
                                    return Err(
                                        self.err(format!("期望标识符，但得到 {:?}", token), ti)
                                    );
                                }
                            }
                        }
                    }
                    _ => {
                        return Err(self.err("期望 * 或 {", ti));
                    }
                }
            }
            _ => {
                // 单一导入: import module
                symbols.push(ImportSymbol::All);
            }
        }

        // 吃掉分号
        self.eat_semi(ti);

        Ok(ImportDecl {
            module_path,
            symbols,
            span: self.current_span(ti),
        })
    }

    fn eat_mut(&self, ti: &mut TokenIterator) -> bool {
        if matches!(ti.peek(), Some(Ok((Token::Mut, _))))
            || matches!(ti.peek(), Some(Ok((Token::Mutable, _))))
        {
            ti.next();
            true
        } else {
            false
        }
    }

    fn eat_constant(&self, ti: &mut TokenIterator) -> bool {
        if matches!(ti.peek(), Some(Ok((Token::Const, _))))
            || matches!(ti.peek(), Some(Ok((Token::Constant, _))))
        {
            ti.next();
            true
        } else {
            false
        }
    }

    /// 解析类型参数列表 <T, U: Trait>
    fn parse_type_parameters(
        &self,
        ti: &mut TokenIterator,
    ) -> Result<Vec<TypeParameter>, ParseError> {
        // 检查是否有 < 开始类型参数列表
        if !matches!(ti.peek(), Some(Ok((Token::LessThan, _)))) {
            return Ok(Vec::new());
        }

        ti.next(); // 消费 <
        let mut type_params = Vec::new();

        loop {
            // 解析类型参数名
            let name = match self.expect_token(ti, "类型参数名")? {
                Token::Ident(n) => n,
                t => return Err(self.err(format!("期望类型参数名，但得到 {:?}", t), ti)),
            };

            // 解析可选的类型约束 T: Trait
            let constraints = if matches!(ti.peek(), Some(Ok((Token::Colon, _)))) {
                ti.next(); // 消费 :
                self.parse_type_constraints(ti)?
            } else {
                Vec::new()
            };

            type_params.push(TypeParameter {
                name,
                constraints,
                span: self.current_span(ti),
            });

            // 检查是继续还是结束
            match ti.peek() {
                Some(Ok((Token::Comma, _))) => {
                    ti.next();
                }
                Some(Ok((Token::GreaterThan, _))) => {
                    ti.next();
                    break;
                }
                // 处理 >> 在类型参数列表中应拆分为两个 > 的情况
                Some(Ok((Token::RightShift, span))) => {
                    let span = *span;
                    ti.next(); // 消费 >>
                               // 当前级别消耗一个 >，另一个 > 放回预取缓冲区
                    ti.set_peek(
                        Token::GreaterThan,
                        Span {
                            start: span.start + 1,
                            end: span.end,
                        },
                    );
                    break;
                }
                _ => return Err(self.err("期望 , 或 >", ti)),
            }
        }

        Ok(type_params)
    }

    /// 解析类型约束 Trait1 + Trait2
    fn parse_type_constraints(
        &self,
        ti: &mut TokenIterator,
    ) -> Result<Vec<TypeConstraint>, ParseError> {
        let mut constraints = Vec::new();

        loop {
            let trait_name = match self.expect_token(ti, "Trait 名")? {
                Token::Ident(n) => n,
                t => return Err(self.err(format!("期望 Trait 名，但得到 {:?}", t), ti)),
            };

            constraints.push(TypeConstraint {
                trait_name,
                span: self.current_span(ti),
            });

            // 检查是否有 + 继续更多约束
            if matches!(ti.peek(), Some(Ok((Token::Plus, _)))) {
                ti.next();
            } else {
                break;
            }
        }

        Ok(constraints)
    }

    fn parse_function_where_constraints(
        &self,
        ti: &mut TokenIterator,
        type_parameters: &mut [TypeParameter],
    ) -> Result<(), ParseError> {
        if !matches!(ti.peek(), Some(Ok((Token::Where, _)))) {
            return Ok(());
        }

        ti.next();

        loop {
            let param_name = match self.expect_token(ti, "类型参数名")? {
                Token::Ident(name) => name,
                t => return Err(self.err(format!("期望类型参数名，但得到 {:?}", t), ti)),
            };

            match self.expect_token(ti, ":")? {
                Token::Colon => {}
                t => return Err(self.err(format!("期望 ':'，但得到 {:?}", t), ti)),
            }

            let constraints = self.parse_type_constraints(ti)?;
            let type_param = type_parameters
                .iter_mut()
                .find(|param| param.name == param_name)
                .ok_or_else(|| self.err(format!("未定义的类型参数约束: {}", param_name), ti))?;
            type_param.constraints.extend(constraints);

            if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                ti.next();
            } else {
                break;
            }
        }

        Ok(())
    }

    /// 解析效果列表 with IO, Async
    fn parse_effects(&self, ti: &mut TokenIterator) -> Result<Vec<Effect>, ParseError> {
        if !matches!(ti.peek(), Some(Ok((Token::With, _)))) {
            return Ok(Vec::new());
        }

        ti.next(); // 消费 with
        let mut effects = Vec::new();

        loop {
            let effect_name = match self.expect_token(ti, "效果名")? {
                Token::Ident(n) => n,
                t => return Err(self.err(format!("期望效果名，但得到 {:?}", t), ti)),
            };

            // 将效果名转换为 Effect 枚举
            let effect = match effect_name.as_str() {
                "IO" => Effect::IO,
                "Async" => Effect::Async,
                "NonDet" => Effect::NonDet,
                "State" => {
                    // 检查是否有 <Type> 参数
                    if matches!(ti.peek(), Some(Ok((Token::LessThan, _)))) {
                        ti.next();
                        let state_type = match self.expect_token(ti, "状态类型")? {
                            Token::Ident(n) => n,
                            t => return Err(self.err(format!("期望状态类型，但得到 {:?}", t), ti)),
                        };
                        if !matches!(ti.peek(), Some(Ok((Token::GreaterThan, _)))) {
                            return Err(self.err("期望 >", ti));
                        }
                        ti.next();
                        Effect::State(state_type)
                    } else {
                        Effect::Custom(effect_name)
                    }
                }
                "Throws" => {
                    // 检查是否有 <Type> 参数
                    if matches!(ti.peek(), Some(Ok((Token::LessThan, _)))) {
                        ti.next();
                        let error_type = match self.expect_token(ti, "错误类型")? {
                            Token::Ident(n) => n,
                            t => return Err(self.err(format!("期望错误类型，但得到 {:?}", t), ti)),
                        };
                        if !matches!(ti.peek(), Some(Ok((Token::GreaterThan, _)))) {
                            return Err(self.err("期望 >", ti));
                        }
                        ti.next();
                        Effect::Throws(error_type)
                    } else {
                        Effect::Custom(effect_name)
                    }
                }
                _ => Effect::Custom(effect_name),
            };

            effects.push(effect);

            // 检查是否有更多效果
            if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                ti.next();
            } else {
                break;
            }
        }

        Ok(effects)
    }

    fn parse_function(
        &self,
        ti: &mut TokenIterator,
        is_async: bool,
        modifiers: MethodModifiers,
    ) -> Result<FunctionDecl, ParseError> {
        let name = match self.expect_token(ti, "函数名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望函数名，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let mut type_parameters = self.parse_type_parameters(ti)?;

        match self.expect_token(ti, "(")? {
            Token::LeftParen => {}
            t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
        }

        let parameters = self.parse_param_list(ti)?;

        // 支持 -> 或 : 作为返回类型分隔符
        let return_type = if matches!(ti.peek(), Some(&Ok((Token::Arrow, _))))
            || matches!(ti.peek(), Some(&Ok((Token::Colon, _))))
        {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };

        self.parse_function_where_constraints(ti, &mut type_parameters)?;

        // 解析效果注解 with IO, Async
        let effects = self.parse_effects(ti)?;

        let body = if matches!(ti.peek(), Some(&Ok((Token::Semicolon, _)))) {
            // 方法签名：没有方法体
            ti.next();
            Block { statements: vec![] }
        } else if matches!(ti.peek(), Some(&Ok((Token::RightBrace, _)))) {
            // 接口方法：没有方法体，也没有分号
            Block { statements: vec![] }
        } else if matches!(ti.peek(), Some(&Ok((Token::Equals, _)))) {
            ti.next();
            let expr = self.parse_expression(ti)?;
            self.eat_semi(ti);
            Block {
                statements: vec![self.mk_stmt(ti, StatementKind::Expression(expr))],
            }
        } else {
            match self.expect_token(ti, "{")? {
                Token::LeftBrace => {}
                t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
            }
            self.parse_block(ti)?
        };

        Ok(FunctionDecl {
            name,
            type_parameters,
            parameters,
            return_type,
            effects,
            body,
            is_async,
            modifiers,
            span: self.current_span(ti),
        })
    }

    fn parse_extern_abi(&self, ti: &mut TokenIterator) -> Result<String, ParseError> {
        let abi = if matches!(ti.peek(), Some(Ok((Token::StringQuote, _)))) {
            // Full string syntax: "c"
            ti.next(); // consume opening StringQuote

            let s = match ti.next() {
                Some(Ok((Token::StringContent(content), _))) => content,
                Some(Ok((Token::StringQuote, _))) => {
                    // Empty string
                    String::new()
                }
                _ => return Err(self.err("期望字符串内容", ti)),
            };

            // Expect closing string quote
            match ti.next() {
                Some(Ok((Token::StringQuote, _))) => {}
                _ => return Err(self.err("期望闭合字符串引号", ti)),
            }

            s
        } else if matches!(ti.peek(), Some(Ok((Token::StringContent(_), _)))) {
            // Already have content directly
            match ti.next() {
                Some(Ok((Token::StringContent(s), _))) => s,
                _ => return Err(self.err("期望 ABI 字符串", ti)),
            }
        } else {
            "C".to_string() // default ABI
        };

        Ok(abi)
    }

    fn parse_extern_declaration(&self, ti: &mut TokenIterator) -> Result<Declaration, ParseError> {
        let abi = self.parse_extern_abi(ti)?;

        match self.expect_token(ti, "function 或 variable")? {
            Token::Function => Ok(Declaration::ExternFunction(
                self.parse_extern_function(ti, abi)?,
            )),
            Token::Ident(kind) if kind == "variable" => {
                Ok(Declaration::Variable(self.parse_extern_variable(ti, abi)?))
            }
            t => Err(self.err(format!("期望 'function' 或 'variable'，但得到 {:?}", t), ti)),
        }
    }

    fn parse_extern_variable(
        &self,
        ti: &mut TokenIterator,
        abi: String,
    ) -> Result<VariableDecl, ParseError> {
        let name = match self.expect_token(ti, "变量名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望变量名，但得到 {:?}", t), ti)),
        };

        match self.expect_token(ti, ":")? {
            Token::Colon => {}
            t => return Err(self.err(format!("期望 ':'，但得到 {:?}", t), ti)),
        }

        let type_annot = Some(self.parse_type(ti)?);
        self.eat_semi(ti);

        Ok(VariableDecl {
            pattern: Pattern::Variable(name),
            is_mutable: false,
            is_constant: false,
            extern_abi: Some(abi),
            type_annot,
            initializer: None,
            visibility: Visibility::default(),
            span: self.current_span(ti),
        })
    }

    /// Parse extern function declaration
    /// extern "ABI" function name(params) -> return_type
    /// extern function name(params) -> return_type  (default to "C" ABI)
    fn parse_extern_function(
        &self,
        ti: &mut TokenIterator,
        abi: String,
    ) -> Result<ExternFunctionDecl, ParseError> {
        // Parse function name
        let name = match self.expect_token(ti, "函数名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望函数名，但得到 {:?}", t), ti)),
        };

        // Parse type parameters <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        // Parse parameters
        match self.expect_token(ti, "(")? {
            Token::LeftParen => {}
            t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
        }

        let mut parameters = Vec::new();
        let mut is_variadic = false;

        // Check for empty parameter list
        if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
            ti.next();
        } else {
            loop {
                // Check for variadic marker: ... or .. followed by .
                // The lexer tokenizes ... as RangeExclusive (..) followed by Dot (.)
                if matches!(ti.peek(), Some(Ok((Token::RangeExclusive, _)))) {
                    // ... is tokenized as RangeExclusive (..) followed by Dot (.)
                    ti.next(); // consume ..
                    if matches!(ti.peek(), Some(Ok((Token::Dot, _)))) {
                        ti.next(); // consume final .
                        is_variadic = true;
                        // Expect closing paren
                        match self.expect_token(ti, ")")? {
                            Token::RightParen => {}
                            t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                        }
                        break;
                    } else {
                        return Err(self.err("期望 ...", ti));
                    }
                } else if matches!(ti.peek(), Some(Ok((Token::Dot, _)))) {
                    // Alternative: three separate dots
                    ti.next();
                    if matches!(ti.peek(), Some(Ok((Token::Dot, _)))) {
                        ti.next();
                        if matches!(ti.peek(), Some(Ok((Token::Dot, _)))) {
                            ti.next();
                            is_variadic = true;
                            // Expect closing paren
                            match self.expect_token(ti, ")")? {
                                Token::RightParen => {}
                                t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                            }
                            break;
                        } else {
                            return Err(self.err("期望 ...", ti));
                        }
                    } else {
                        return Err(self.err("期望 ...", ti));
                    }
                }

                let param_name = match self.expect_token(ti, "参数名")? {
                    Token::Ident(n) => n,
                    Token::Operation => "operation".to_string(),
                    Token::SelfLower => "self".to_string(),
                    t => return Err(self.err(format!("期望参数名，但得到 {:?}", t), ti)),
                };

                let type_annot = if matches!(ti.peek(), Some(Ok((Token::Colon, _)))) {
                    ti.next();
                    Some(self.parse_type(ti)?)
                } else {
                    None
                };

                parameters.push(Parameter {
                    name: param_name,
                    type_annot,
                    default: None,
                    span: self.current_span(ti),
                });

                match ti.peek() {
                    Some(Ok((Token::Comma, _))) => {
                        ti.next();
                    }
                    Some(Ok((Token::RightParen, _))) => {
                        ti.next();
                        break;
                    }
                    _ => return Err(self.err("期望 , 或 )", ti)),
                }
            }
        }

        // Parse optional return type
        let return_type = if matches!(ti.peek(), Some(Ok((Token::Arrow, _))))
            || matches!(ti.peek(), Some(Ok((Token::Colon, _))))
        {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };

        // Expect semicolon
        self.eat_semi(ti);

        Ok(ExternFunctionDecl {
            abi,
            type_parameters,
            name,
            parameters,
            return_type,
            is_variadic,
            span: self.current_span(ti),
        })
    }

    fn parse_lambda_param(
        &self,
        ti: &mut TokenIterator,
    ) -> Result<(String, Option<Type>, Span), ParseError> {
        let name = match self.expect_token(ti, "参数名")? {
            Token::Ident(n) => n,
            Token::Operation => "operation".to_string(),
            t => return Err(self.err(format!("期望参数名，但得到 {:?}", t), ti)),
        };

        let type_annot = if matches!(ti.peek(), Some(&Ok((Token::Colon, _)))) {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };

        Ok((name, type_annot, self.current_span(ti)))
    }

    fn parse_param_list(&self, ti: &mut TokenIterator) -> Result<Vec<Parameter>, ParseError> {
        let mut params = Vec::new();
        if matches!(ti.peek(), Some(&Ok((Token::RightParen, _)))) {
            ti.next();
            return Ok(params);
        }
        loop {
            let name = match self.expect_token(ti, "参数名")? {
                Token::Ident(n) => n,
                Token::Operation => "operation".to_string(),
                Token::SelfLower => "self".to_string(),
                Token::RightParen => break,
                t => return Err(self.err(format!("期望参数名，但得到 {:?}", t), ti)),
            };
            let type_annot = if matches!(ti.peek(), Some(&Ok((Token::Colon, _)))) {
                ti.next();
                Some(self.parse_type(ti)?)
            } else {
                None
            };
            params.push(Parameter {
                name,
                type_annot,
                default: None,
                span: self.current_span(ti),
            });
            match ti.peek() {
                Some(&Ok((Token::Comma, _))) => {
                    ti.next();
                }
                Some(&Ok((Token::RightParen, _))) => {
                    ti.next();
                    break;
                }
                _ => return Err(self.err("期望 , 或 )", ti)),
            }
        }
        Ok(params)
    }

    fn parse_variable(
        &self,
        ti: &mut TokenIterator,
        is_mutable: bool,
    ) -> Result<VariableDecl, ParseError> {
        let pattern = self.parse_pattern(ti)?;
        let type_annot = if matches!(ti.peek(), Some(Ok((Token::Colon, _)))) {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };
        let initializer = if matches!(ti.peek(), Some(Ok((Token::Equals, _)))) {
            ti.next();
            Some(self.parse_expression(ti)?)
        } else {
            None
        };
        Ok(VariableDecl {
            pattern,
            is_mutable,
            is_constant: false,
            extern_abi: None,
            type_annot,
            initializer,
            visibility: Visibility::default(),
            span: self.current_span(ti),
        })
    }

    fn parse_block(&self, ti: &mut TokenIterator) -> Result<Block, ParseError> {
        let mut statements = Vec::new();
        let mut closed = false;
        while let Some(token_result) = ti.peek() {
            self.check_cancel()?;
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    closed = true;
                    break;
                }
                _ => {
                    let stmt = self.parse_statement(ti)?;
                    statements.push(stmt);
                }
            }
        }
        if !closed {
            return Err(self.err("语法错误: 未闭合的大括号 `{`", ti));
        }
        Ok(Block { statements })
    }

    fn parse_statement(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        while matches!(ti.peek(), Some(Ok((Token::Semicolon, _)))) {
            ti.next();
        }

        // 允许尾随分号：`;` 之后直接 EOF（或 block 结束）不应报 "期望表达式"
        if ti.peek().is_none() || matches!(ti.peek(), Some(Ok((Token::RightBrace, _)))) {
            return Ok(self.mk_stmt(
                ti,
                StatementKind::Expression(self.mk_expr(ti, ExpressionKind::Literal(Literal::Unit))),
            ));
        }

        match ti.peek() {
            Some(Ok((Token::Return, _))) => {
                ti.next();
                let expr = if matches!(
                    ti.peek(),
                    Some(Ok((Token::Semicolon, _))) | Some(Ok((Token::RightBrace, _))) | None
                ) {
                    None
                } else {
                    Some(self.parse_expression(ti)?)
                };
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Return(expr)))
            }
            Some(Ok((Token::If, _))) => {
                ti.next();
                self.parse_if(ti)
            }
            Some(Ok((Token::While, _))) => {
                ti.next();
                self.parse_while(ti)
            }
            Some(Ok((Token::For, _))) => {
                ti.next();
                self.parse_for(ti)
            }
            Some(Ok((Token::Function, _))) => {
                let mut probe = ti.clone();
                probe.next();
                if matches!(probe.peek(), Some(Ok((Token::Ident(_), _)))) {
                    ti.next();
                    let func = self.parse_function(ti, false, MethodModifiers::default())?;
                    Ok(self.mk_stmt(ti, StatementKind::Function(func)))
                } else {
                    let expr = self.parse_expression(ti)?;
                    self.eat_semi(ti);
                    Ok(self.mk_stmt(ti, StatementKind::Expression(expr)))
                }
            }
            Some(Ok((Token::Let, _))) => {
                ti.next();
                let is_constant = self.eat_constant(ti);
                let m = self.eat_mut(ti);
                let mut var = self.parse_variable(ti, m)?;
                var.is_constant = is_constant;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Variable(var)))
            }
            Some(Ok((Token::Constant, _))) => {
                ti.next();
                let mut var = self.parse_variable(ti, false)?;
                var.is_constant = true;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Variable(var)))
            }
            Some(Ok((Token::Val, _))) => {
                ti.next();
                let var = self.parse_variable(ti, false)?;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Variable(var)))
            }
            Some(Ok((Token::Var, _))) => {
                ti.next();
                let var = self.parse_variable(ti, true)?;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Variable(var)))
            }
            Some(Ok((Token::Const, _))) => {
                ti.next();
                let var = self.parse_variable(ti, false)?;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Variable(var)))
            }
            Some(Ok((Token::Try, _))) => {
                ti.next();
                self.parse_try(ti)
            }
            Some(Ok((Token::Match, _))) => {
                ti.next();
                self.parse_match(ti)
            }
            Some(Ok((Token::When, _))) => {
                let mut probe = ti.clone();
                probe.next(); // consume when
                let _ = self.parse_expression(&mut probe)?;
                if matches!(probe.peek(), Some(Ok((Token::Is, _)))) {
                    let expr = self.parse_expression(ti)?;
                    self.eat_semi(ti);
                    Ok(self.mk_stmt(ti, StatementKind::Expression(expr)))
                } else {
                    match self.expect_token(&mut probe, "{")? {
                        Token::LeftBrace => {}
                        t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                    }
                    let _ = self.parse_block(&mut probe)?;

                    if matches!(probe.peek(), Some(Ok((Token::Else, _)))) {
                        let expr = self.parse_expression(ti)?;
                        self.eat_semi(ti);
                        Ok(self.mk_stmt(ti, StatementKind::Expression(expr)))
                    } else {
                        ti.next();
                        let condition = self.parse_expression(ti)?;
                        match self.expect_token(ti, "{")? {
                            Token::LeftBrace => {}
                            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                        }
                        let body_block = self.parse_block(ti)?;
                        let body_expr = if let Some(stmt) = body_block.statements.last() {
                            match &stmt.node {
                                StatementKind::Expression(expr) => expr.clone(),
                                _ => self.mk_expr(ti, ExpressionKind::Block(body_block.clone())),
                            }
                        } else {
                            self.mk_expr(ti, ExpressionKind::Literal(Literal::Unit))
                        };
                        Ok(self.mk_stmt(ti, StatementKind::WhenGuard(condition, body_expr)))
                    }
                }
            }
            Some(Ok((Token::Break, _))) => {
                ti.next();
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Break))
            }
            Some(Ok((Token::Continue, _))) => {
                ti.next();
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Continue))
            }
            Some(Ok((Token::Ident(ref s), _))) if s == "do" => {
                ti.next();
                self.parse_do_while(ti)
            }
            Some(Ok((Token::Defer, _))) => {
                ti.next();
                let expr = self.parse_expression(ti)?;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Defer(expr)))
            }
            Some(Ok((Token::Yield, _))) => {
                ti.next();
                let expr = if matches!(
                    ti.peek(),
                    Some(Ok((Token::Semicolon, _))) | Some(Ok((Token::RightBrace, _))) | None
                ) {
                    None
                } else {
                    Some(self.parse_expression(ti)?)
                };
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Yield(expr)))
            }
            Some(Ok((Token::Loop, _))) => {
                ti.next();
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let body = self.parse_block(ti)?;
                Ok(self.mk_stmt(ti, StatementKind::Loop(body)))
            }
            Some(Ok((Token::Unsafe, _))) => {
                ti.next();
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let body = self.parse_block(ti)?;
                Ok(self.mk_stmt(ti, StatementKind::Unsafe(body)))
            }
            _ => {
                let expr = self.parse_expression(ti)?;
                self.eat_semi(ti);
                Ok(self.mk_stmt(ti, StatementKind::Expression(expr)))
            }
        }
    }

    fn parse_try(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }
        let body = self.parse_block(ti)?;

        let mut catch_clauses = Vec::new();
        while matches!(ti.peek(), Some(Ok((Token::Catch, _)))) {
            ti.next();
            let mut exception_type = None;
            let mut variable_name = None;

            if matches!(ti.peek(), Some(Ok((Token::LeftParen, _)))) {
                ti.next();
                let t1 = self.expect_token(ti, "异常类型或变量名")?;
                match t1 {
                    Token::Ident(n) => {
                        exception_type = Some(n);
                    }
                    t => return Err(self.err(format!("期望标识符，但得到 {:?}", t), ti)),
                }

                if matches!(ti.peek(), Some(Ok((Token::Ident(_), _)))) {
                    let t2 = self.expect_token(ti, "变量名")?;
                    match t2 {
                        Token::Ident(n) => variable_name = Some(n),
                        t => return Err(self.err(format!("期望标识符，但得到 {:?}", t), ti)),
                    }
                }

                match self.expect_token(ti, ")")? {
                    Token::RightParen => {}
                    t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                }
            }

            match self.expect_token(ti, "{")? {
                Token::LeftBrace => {}
                t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
            }
            let cb = self.parse_block(ti)?;
            catch_clauses.push(CatchClause {
                exception_type,
                variable_name,
                body: cb,
            });
        }

        let finally_block = if matches!(ti.peek(), Some(Ok((Token::Finally, _)))) {
            ti.next();
            match self.expect_token(ti, "{")? {
                Token::LeftBrace => {}
                t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
            }
            Some(self.parse_block(ti)?)
        } else {
            None
        };

        Ok(self.mk_stmt(
            ti,
            StatementKind::Try(TryStatement {
                body,
                catch_clauses,
                finally_block,
            }),
        ))
    }

    fn parse_match(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        let expression = self.parse_expression(ti)?;
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let mut cases = Vec::new();
        while let Some(token_result) = ti.peek() {
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    break;
                }
                Ok((Token::Comma, _)) => {
                    // 跳过分隔逗号
                    ti.next();
                }
                Ok(_) => {
                    let pattern = self.parse_pattern(ti)?;
                    let guard = if matches!(ti.peek(), Some(Ok((Token::When, _)))) {
                        ti.next();
                        Some(self.parse_expression(ti)?)
                    } else {
                        None
                    };
                    // 支持 => 或 { 两种语法
                    let body = if matches!(ti.peek(), Some(Ok((Token::FatArrow, _)))) {
                        ti.next();
                        if matches!(ti.peek(), Some(Ok((Token::LeftBrace, _)))) {
                            ti.next();
                            let block = self.parse_block(ti)?;
                            if matches!(
                                ti.peek(),
                                Some(Ok((Token::Comma, _))) | Some(Ok((Token::Semicolon, _)))
                            ) {
                                ti.next();
                            }
                            block
                        } else {
                            let expr = self.parse_expression(ti)?;
                            // 跳过可选的分隔符（逗号或分号）
                            if matches!(
                                ti.peek(),
                                Some(Ok((Token::Comma, _))) | Some(Ok((Token::Semicolon, _)))
                            ) {
                                ti.next();
                            }
                            Block {
                                statements: vec![self.mk_stmt(ti, StatementKind::Expression(expr))],
                            }
                        }
                    } else {
                        match self.expect_token(ti, "{")? {
                            Token::LeftBrace => {}
                            t => return Err(self.err(format!("期望 {{ 或 =>，但得到 {:?}", t), ti)),
                        }
                        self.parse_block(ti)?
                    };
                    cases.push(MatchCase {
                        pattern,
                        body,
                        guard,
                    });
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        Ok(self.mk_stmt(
            ti,
            StatementKind::Match(MatchStatement { expression, cases }),
        ))
    }

    fn parse_pattern(&self, ti: &mut TokenIterator) -> Result<Pattern, ParseError> {
        // 支持通配符/变量/字面量/枚举构造器/数组/元组/或模式
        // `mut` 绑定修饰符在模式中仅影响可变性，这里消费并忽略它，
        // 绑定名本身按普通变量模式处理（例如 `Ok(mut file)`）。
        while matches!(ti.peek(), Some(Ok((Token::Mut, _)))) {
            ti.next();
        }
        let first = self.expect_token(ti, "pattern")?;
        let mut pat = if let Some(name) = self.token_to_identifier_name(first.clone()) {
            if name == "_" {
                Pattern::Wildcard
            } else {
                match ti.peek() {
                    Some(Ok((Token::Dot, _))) => {
                        ti.next();
                        let variant_name = match self.expect_token(ti, "变体名")? {
                            Token::Ident(n) => n,
                            t => return Err(self.err(format!("期望变体名，但得到 {:?}", t), ti)),
                        };
                        let args = if matches!(ti.peek(), Some(Ok((Token::LeftParen, _)))) {
                            ti.next();
                            let mut patterns = Vec::new();
                            loop {
                                if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                                    ti.next();
                                    break;
                                }
                                let p = self.parse_pattern(ti)?;
                                patterns.push(p);
                                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                                    ti.next();
                                }
                            }
                            patterns
                        } else {
                            Vec::new()
                        };
                        Pattern::EnumConstructor(name, variant_name, args)
                    }
                    Some(Ok((Token::LeftParen, _))) => {
                        ti.next();
                        let mut patterns = Vec::new();
                        loop {
                            if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                                ti.next();
                                break;
                            }
                            let p = self.parse_pattern(ti)?;
                            patterns.push(p);
                            if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                                ti.next();
                            }
                        }
                        Pattern::EnumConstructor("".to_string(), name, patterns)
                    }
                    _ => Pattern::Variable(name),
                }
            }
        } else {
            match first {
                Token::True => Pattern::Literal(Literal::Boolean(true)),
                Token::False => Pattern::Literal(Literal::Boolean(false)),
                Token::Null => Pattern::Literal(Literal::Null),
                Token::DecimalInt(s) => Pattern::Literal(Literal::Integer(
                    strip_digit_separators(&s).parse().unwrap_or(0),
                )),
                Token::HexInt(s) => Pattern::Literal(Literal::Integer(
                    i64::from_str_radix(&strip_digit_separators(&s), 16).unwrap_or(0),
                )),
                Token::OctInt(s) => Pattern::Literal(Literal::Integer(
                    i64::from_str_radix(&strip_digit_separators(&s), 8).unwrap_or(0),
                )),
                Token::BinInt(s) => Pattern::Literal(Literal::Integer(
                    i64::from_str_radix(&strip_digit_separators(&s), 2).unwrap_or(0),
                )),
                Token::Float(s) => Pattern::Literal(Literal::Float(
                    strip_digit_separators(&s).parse().unwrap_or(0.0),
                )),
                Token::StringContent(s) => Pattern::Literal(Literal::String(s)),
                Token::CharContent(s) => {
                    let c = s.chars().next().unwrap_or('\0');
                    Pattern::Literal(Literal::Char(c))
                }
                Token::StringQuote | Token::MultilineStringQuote => {
                    let string_expr = self.parse_string(ti)?;
                    match string_expr.node {
                        ExpressionKind::Literal(Literal::String(s)) => {
                            Pattern::Literal(Literal::String(s))
                        }
                        other => {
                            return Err(
                                self.err(format!("字符串模式必须是字面量，但得到 {:?}", other), ti)
                            )
                        }
                    }
                }
                Token::LeftBracket => {
                    let mut patterns = Vec::new();
                    if matches!(ti.peek(), Some(Ok((Token::RightBracket, _)))) {
                        ti.next();
                        return Ok(Pattern::Array(patterns));
                    }
                    loop {
                        let p = self.parse_pattern(ti)?;
                        patterns.push(p);
                        match ti.peek() {
                            Some(Ok((Token::Comma, _))) => {
                                ti.next();
                                if matches!(ti.peek(), Some(Ok((Token::RightBracket, _)))) {
                                    ti.next();
                                    break;
                                }
                            }
                            Some(Ok((Token::RightBracket, _))) => {
                                ti.next();
                                break;
                            }
                            _ => return Err(self.err("期望 ',' 或 ']' 在数组模式中", ti)),
                        }
                    }
                    Pattern::Array(patterns)
                }
                Token::LeftParen => {
                    let mut patterns = Vec::new();
                    if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                        ti.next();
                        return Ok(Pattern::Tuple(patterns));
                    }
                    loop {
                        let p = self.parse_pattern(ti)?;
                        patterns.push(p);
                        match ti.peek() {
                            Some(Ok((Token::Comma, _))) => {
                                ti.next();
                                if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                                    ti.next();
                                    break;
                                }
                            }
                            Some(Ok((Token::RightParen, _))) => {
                                ti.next();
                                break;
                            }
                            _ => return Err(self.err("期望 ',' 或 ')' 在元组模式中", ti)),
                        }
                    }
                    Pattern::Tuple(patterns)
                }
                t => return Err(self.err(format!("不支持的 pattern 起始标记: {:?}", t), ti)),
            }
        };

        while matches!(ti.peek(), Some(Ok((Token::VerticalBar, _)))) {
            ti.next();
            let rhs = self.parse_pattern(ti)?;
            pat = Pattern::Or(Box::new(pat), Box::new(rhs));
        }
        Ok(pat)
    }

    fn eat_semi(&self, ti: &mut TokenIterator) {
        if matches!(ti.peek(), Some(Ok((Token::Semicolon, _)))) {
            ti.next();
        }
    }

    fn parse_if(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        let condition = self.parse_expression(ti)?;

        // SPEC.md: 支持 if condition then { ... } 和 if condition { ... } 两种语法
        // 可选的 then 关键字
        if matches!(ti.peek(), Some(Ok((Token::Then, _)))) {
            ti.next(); // 消费 then
        }

        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }
        let then_block = self.parse_block(ti)?;
        let else_block = if matches!(ti.peek(), Some(Ok((Token::Else, _)))) {
            ti.next();
            if matches!(ti.peek(), Some(Ok((Token::If, _)))) {
                ti.next();
                let nested = self.parse_if(ti)?;
                Some(Block {
                    statements: vec![nested],
                })
            } else {
                // 可选的 then 关键字在 else 分支
                if matches!(ti.peek(), Some(Ok((Token::Then, _)))) {
                    ti.next();
                }
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                Some(self.parse_block(ti)?)
            }
        } else {
            None
        };
        Ok(self.mk_stmt(
            ti,
            StatementKind::If(IfStatement {
                condition,
                then_block,
                else_block,
            }),
        ))
    }

    fn parse_while(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        let condition = self.parse_expression(ti)?;
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }
        let body = self.parse_block(ti)?;
        Ok(self.mk_stmt(ti, StatementKind::While(WhileStatement { condition, body })))
    }

    fn parse_do_while(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }
        let body = self.parse_block(ti)?;
        match self.expect_token(ti, "while")? {
            Token::While => {}
            Token::Ident(ref s) if s == "while" => {}
            t => return Err(self.err(format!("期望 while，但得到 {:?}", t), ti)),
        }
        match self.expect_token(ti, "(")? {
            Token::LeftParen => {}
            t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
        }
        let condition = self.parse_expression(ti)?;
        match self.expect_token(ti, ")")? {
            Token::RightParen => {}
            t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
        }
        self.eat_semi(ti);
        Ok(self.mk_stmt(
            ti,
            StatementKind::DoWhile(DoWhileStatement { body, condition }),
        ))
    }

    fn parse_type_alias(&self, ti: &mut TokenIterator) -> Result<TypeAlias, ParseError> {
        let name = match self.expect_token(ti, "类型名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望类型名，但得到 {:?}", t), ti)),
        };

        // 处理泛型参数
        let mut type_parameters = Vec::new();
        if matches!(ti.peek(), Some(Ok((Token::LessThan, _)))) {
            ti.next();
            while !matches!(ti.peek(), Some(Ok((Token::GreaterThan, _)))) {
                match self.expect_token(ti, "类型参数名")? {
                    Token::Ident(param_name) => type_parameters.push(param_name),
                    t => return Err(self.err(format!("期望类型参数名，但得到 {:?}", t), ti)),
                }
                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                }
            }
            ti.next();
        }

        match self.expect_token(ti, "=")? {
            Token::Equals => {}
            t => return Err(self.err(format!("期望 =，但得到 {:?}", t), ti)),
        }

        let aliased_type = self.parse_type(ti)?;
        self.eat_semi(ti);

        Ok(TypeAlias {
            name,
            type_parameters,
            type_: aliased_type,
            span: self.current_span(ti),
        })
    }

    fn parse_newtype(&self, ti: &mut TokenIterator) -> Result<Newtype, ParseError> {
        let name = match self.expect_token(ti, "新类型名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望新类型名，但得到 {:?}", t), ti)),
        };

        let mut type_parameters = Vec::new();
        if matches!(ti.peek(), Some(Ok((Token::LessThan, _)))) {
            ti.next();
            while !matches!(ti.peek(), Some(Ok((Token::GreaterThan, _)))) {
                match self.expect_token(ti, "类型参数名")? {
                    Token::Ident(param_name) => type_parameters.push(param_name),
                    t => return Err(self.err(format!("期望类型参数名，但得到 {:?}", t), ti)),
                }
                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                }
            }
            ti.next();
        }

        match self.expect_token(ti, "=")? {
            Token::Equals => {}
            t => return Err(self.err(format!("期望 =，但得到 {:?}", t), ti)),
        }

        let type_ = self.parse_type(ti)?;
        self.eat_semi(ti);

        Ok(Newtype {
            name,
            type_parameters,
            type_,
            span: self.current_span(ti),
        })
    }

    fn parse_for(&self, ti: &mut TokenIterator) -> Result<Statement, ParseError> {
        // SPEC.md: for each item in collection { }
        // 也支持: for item in collection { } (向后兼容)
        // 也支持: for (index, item) in collection { } 元组模式
        // 可选的 each 关键字
        if matches!(ti.peek(), Some(Ok((Token::Each, _)))) {
            ti.next(); // 消费 each
        }

        let pattern = self.parse_pattern(ti)?;
        match self.expect_token(ti, "in")? {
            Token::Ident(ref s) if s == "in" => {}
            Token::In => {}
            t => return Err(self.err(format!("期望 in，但得到 {:?}", t), ti)),
        }
        let iterator = self.parse_expression(ti)?;
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }
        let body = self.parse_block(ti)?;
        Ok(self.mk_stmt(
            ti,
            StatementKind::For(ForStatement {
                pattern,
                iterator,
                body,
            }),
        ))
    }

    // ── Expression parsing (precedence climbing) ──

    fn parse_expression(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        self.check_cancel()?;
        self.parse_assignment(ti)
    }

    fn parse_pipe(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut expr = self.parse_null_coalescing(ti)?;
        while matches!(ti.peek(), Some(&Ok((Token::Pipe, _)))) {
            ti.next();
            let right = self.parse_null_coalescing(ti)?;
            expr = self.mk_expr(
                ti,
                ExpressionKind::Pipe(Box::new(expr), vec![Box::new(right)]),
            );
        }
        Ok(expr)
    }

    fn parse_null_coalescing(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut expr = self.parse_or(ti)?;
        while matches!(ti.peek(), Some(&Ok((Token::DoubleQuestionMark, _)))) {
            ti.next();
            let right = self.parse_or(ti)?;
            expr = self.mk_expr(
                ti,
                ExpressionKind::NullCoalescing(Box::new(expr), Box::new(right)),
            );
        }
        Ok(expr)
    }

    fn parse_assignment(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let expr = self.parse_pipe(ti)?;
        if matches!(ti.peek(), Some(&Ok((Token::Equals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            return Ok(self.mk_expr(ti, ExpressionKind::Assign(Box::new(expr), Box::new(rhs))));
        }
        if matches!(ti.peek(), Some(&Ok((Token::PlusEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::Add, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::MinusEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::Sub, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::AsteriskEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::Mul, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::SlashEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::Div, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::PercentEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::Mod, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        // Bitwise compound assignments
        if matches!(ti.peek(), Some(&Ok((Token::AmpersandEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::BitAnd, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::PipeEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::BitOr, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::CaretEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::BitXor, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::LeftShiftEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::LeftShift, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        if matches!(ti.peek(), Some(&Ok((Token::RightShiftEquals, _)))) {
            ti.next();
            let rhs = self.parse_assignment(ti)?;
            let expanded = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::RightShift, Box::new(expr.clone()), Box::new(rhs)),
            );
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::Assign(Box::new(expr), Box::new(expanded)),
            ));
        }
        Ok(expr)
    }

    fn parse_or(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_and(ti)?;
        // Handle both || and 'or' keyword
        while matches!(
            ti.peek(),
            Some(&Ok((Token::OrOr, _))) | Some(&Ok((Token::Or, _)))
        ) {
            ti.next();
            let right = self.parse_and(ti)?;
            left = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::Or, Box::new(left), Box::new(right)),
            );
        }
        Ok(left)
    }

    fn parse_and(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_comparison(ti)?;
        // Handle both && and 'and' keyword
        while matches!(
            ti.peek(),
            Some(&Ok((Token::AndAnd, _))) | Some(&Ok((Token::And, _)))
        ) {
            ti.next();
            let right = self.parse_comparison(ti)?;
            left = self.mk_expr(
                ti,
                ExpressionKind::Binary(BinaryOp::And, Box::new(left), Box::new(right)),
            );
        }
        Ok(left)
    }

    fn parse_comparison(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_bitwise(ti)?;
        loop {
            let op = match ti.peek() {
                Some(&Ok((Token::LessThanEquals, _))) => BinaryOp::LessEqual,
                Some(&Ok((Token::GreaterThanEquals, _))) => BinaryOp::GreaterEqual,
                Some(&Ok((Token::LessThan, _))) => BinaryOp::Less,
                Some(&Ok((Token::GreaterThan, _))) => BinaryOp::Greater,
                Some(&Ok((Token::DoubleEquals, _))) => BinaryOp::Equal,
                Some(&Ok((Token::NotEquals, _))) => BinaryOp::NotEqual,
                Some(&Ok((Token::Eq, _))) => BinaryOp::Equal, // eq keyword
                Some(&Ok((Token::Ne, _))) => BinaryOp::NotEqual, // ne keyword
                _ => break,
            };
            ti.next();
            let right = self.parse_bitwise(ti)?;
            left = self.mk_expr(
                ti,
                ExpressionKind::Binary(op, Box::new(left), Box::new(right)),
            );
        }
        Ok(left)
    }

    /// Parse bitwise operations: &, |, ^
    /// Precedence: after shift, before comparison
    fn parse_bitwise(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_shift(ti)?;
        loop {
            let op = match ti.peek() {
                Some(&Ok((Token::Ampersand, _))) => BinaryOp::BitAnd,
                Some(&Ok((Token::VerticalBar, _))) => BinaryOp::BitOr,
                Some(&Ok((Token::Caret, _))) => BinaryOp::BitXor,
                _ => break,
            };
            ti.next();
            let right = self.parse_shift(ti)?;
            left = self.mk_expr(
                ti,
                ExpressionKind::Binary(op, Box::new(left), Box::new(right)),
            );
        }
        Ok(left)
    }

    /// Parse shift operations: <<, >>
    /// Precedence: after additive, before bitwise
    fn parse_shift(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_additive(ti)?;
        loop {
            let op = match ti.peek() {
                Some(&Ok((Token::LeftShift, _))) => BinaryOp::LeftShift,
                Some(&Ok((Token::RightShift, _))) => BinaryOp::RightShift,
                _ => break,
            };
            ti.next();
            let right = self.parse_additive(ti)?;
            left = self.mk_expr(
                ti,
                ExpressionKind::Binary(op, Box::new(left), Box::new(right)),
            );
        }
        Ok(left)
    }

    fn parse_additive(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_multiplicative(ti)?;
        loop {
            match ti.peek() {
                Some(&Ok((Token::Plus, _))) => {
                    ti.next();
                    if matches!(ti.peek(), Some(&Ok((Token::Plus, _)))) {
                        ti.next();
                    }
                    let right = self.parse_multiplicative(ti)?;
                    left = self.mk_expr(
                        ti,
                        ExpressionKind::Binary(BinaryOp::Add, Box::new(left), Box::new(right)),
                    );
                }
                Some(&Ok((Token::Minus, _))) => {
                    ti.next();
                    let right = self.parse_multiplicative(ti)?;
                    left = self.mk_expr(
                        ti,
                        ExpressionKind::Binary(BinaryOp::Sub, Box::new(left), Box::new(right)),
                    );
                }
                _ => break,
            }
        }
        Ok(left)
    }

    fn parse_multiplicative(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_cast(ti)?;
        loop {
            let op = match ti.peek() {
                Some(&Ok((Token::Asterisk, _))) => BinaryOp::Mul,
                Some(&Ok((Token::Slash, _))) => BinaryOp::Div,
                Some(&Ok((Token::Percent, _))) => BinaryOp::Mod,
                _ => break,
            };
            ti.next();
            let right = self.parse_cast(ti)?;
            left = self.mk_expr(
                ti,
                ExpressionKind::Binary(op, Box::new(left), Box::new(right)),
            );
        }
        Ok(left)
    }

    /// Handle casting: expression `expr as Type`
    fn parse_cast(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut left = self.parse_unary(ti)?;
        while matches!(ti.peek(), Some(&Ok((Token::As, _)))) {
            ti.next();
            // Right-hand side is a type
            let ty = self.parse_type(ti)?;
            left = self.mk_expr(ti, ExpressionKind::Cast(Box::new(left), ty));
        }
        Ok(left)
    }

    fn parse_unary(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        match ti.peek() {
            Some(&Ok((Token::Minus, _))) => {
                ti.next();
                let operand = self.parse_unary(ti)?;
                Ok(self.mk_expr(
                    ti,
                    ExpressionKind::Unary(UnaryOp::Negate, Box::new(operand)),
                ))
            }
            Some(&Ok((Token::NotOperator, _))) | Some(&Ok((Token::Not, _))) => {
                ti.next();
                let operand = self.parse_unary(ti)?;
                Ok(self.mk_expr(ti, ExpressionKind::Unary(UnaryOp::Not, Box::new(operand))))
            }
            Some(&Ok((Token::Tilde, _))) => {
                ti.next();
                let operand = self.parse_unary(ti)?;
                Ok(self.mk_expr(
                    ti,
                    ExpressionKind::Unary(UnaryOp::BitNot, Box::new(operand)),
                ))
            }
            Some(&Ok((Token::Ampersand, _))) => {
                // Reference: &expr or &mut expr
                ti.next();
                let is_mut = matches!(
                    ti.peek(),
                    Some(&Ok((Token::Mut, _))) | Some(&Ok((Token::Mutable, _)))
                );
                if is_mut {
                    ti.next();
                }
                let operand = self.parse_unary(ti)?;
                if is_mut {
                    Ok(self.mk_expr(
                        ti,
                        ExpressionKind::Unary(UnaryOp::MutableReference, Box::new(operand)),
                    ))
                } else {
                    Ok(self.mk_expr(
                        ti,
                        ExpressionKind::Unary(UnaryOp::Reference, Box::new(operand)),
                    ))
                }
            }
            Some(&Ok((Token::Wait, _))) => {
                ti.next();
                self.parse_wait_expression(ti)
            }
            _ => self.parse_postfix(ti),
        }
    }

    /// Parse wait expression: wait expr, wait together { ... }, wait race { ... }, wait timeout(n) { ... }
    fn parse_wait_expression(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        match ti.peek() {
            // wait together { e1, e2, ... }
            Some(&Ok((Token::Concurrently, _))) => {
                ti.next();
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let exprs = self.parse_wait_expr_list(ti)?;
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}，但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(ti, ExpressionKind::Wait(WaitType::Concurrently, exprs)))
            }
            // wait race { e1, e2, ... }
            Some(&Ok((Token::Race, _))) => {
                ti.next();
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let exprs = self.parse_wait_expr_list(ti)?;
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}，但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(ti, ExpressionKind::Wait(WaitType::Race, exprs)))
            }
            // wait timeout(duration) { expr }
            Some(&Ok((Token::Timeout, _))) => {
                ti.next();
                match self.expect_token(ti, "(")? {
                    Token::LeftParen => {}
                    t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
                }
                let timeout_expr = self.parse_expression(ti)?;
                match self.expect_token(ti, ")")? {
                    Token::RightParen => {}
                    t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                }
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let exprs = self.parse_wait_expr_list(ti)?;
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}，但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(
                    ti,
                    ExpressionKind::Wait(WaitType::Timeout(Box::new(timeout_expr)), exprs),
                ))
            }
            // wait atomic { expr } - 原子执行，不会被其他线程中断
            Some(&Ok((Token::Atomic, _))) => {
                ti.next();
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let exprs = self.parse_wait_expr_list(ti)?;
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}，但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(ti, ExpressionKind::Wait(WaitType::Atomic, exprs)))
            }
            // wait retry { expr } - 自动重试
            Some(&Ok((Token::Retry, _))) => {
                ti.next();
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let exprs = self.parse_wait_expr_list(ti)?;
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}，但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(ti, ExpressionKind::Wait(WaitType::Retry, exprs)))
            }
            // wait expr (single await)
            _ => {
                let operand = self.parse_postfix(ti)?;
                Ok(self.mk_expr(ti, ExpressionKind::Wait(WaitType::Single, vec![operand])))
            }
        }
    }

    /// Parse comma-separated expressions inside wait { ... }
    fn parse_wait_expr_list(&self, ti: &mut TokenIterator) -> Result<Vec<Expression>, ParseError> {
        let mut exprs = Vec::new();
        // Handle empty list
        if matches!(ti.peek(), Some(&Ok((Token::RightBrace, _)))) {
            return Ok(exprs);
        }
        loop {
            let expr = self.parse_expression(ti)?;
            exprs.push(expr);
            match ti.peek() {
                Some(&Ok((Token::Comma, _))) => {
                    ti.next();
                }
                Some(&Ok((Token::RightBrace, _))) => break,
                _ => break,
            }
        }
        Ok(exprs)
    }

    /// 判断 postfix `(` 之前是否跨了换行：`ti.last_span` 是上一表达式的
    /// 结束偏移，peek 的 `(` 起点与之之间的源码若含 `\n`，则本行是新语句。
    fn expression_then_newline_before_lparen(ti: &mut TokenIterator) -> bool {
        let prev_end = match ti.last_span {
            Some(span) => span.end,
            None => return false,
        };
        let lparen_start = match ti.peek() {
            Some(Ok((_, span))) => span.start,
            _ => return false,
        };
        if lparen_start <= prev_end || lparen_start > ti.source.len() {
            return false;
        }
        ti.source[prev_end..lparen_start].contains('\n')
    }

    fn parse_postfix(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut expr = self.parse_primary(ti)?;
        loop {
            match ti.peek() {
                Some(Ok((Token::LeftParen, _))) => {
                    // 换行敏感：`f(x)` 的 `(` 若与上一行表达式之间隔了换行，
                    // 则本行是新的语句（如 `let w = xs[0]` 下一行 `(x & 1) == 1`），
                    // 不应被合并成对上一行值的调用。这消除了细微的解析歧义
                    // （旧行为会把下一行括号表达式当成上一行的调用实参）。
                    if Self::expression_then_newline_before_lparen(ti) {
                        break;
                    }
                    ti.next();
                    let args = self.parse_call_arguments(ti)?;
                    expr = self.mk_expr(ti, ExpressionKind::Call(Box::new(expr), args));
                }
                Some(Ok((Token::LeftBracket, _))) => {
                    ti.next();
                    let index = self.parse_expression(ti)?;
                    match self.expect_token(ti, "]")? {
                        Token::RightBracket => {}
                        t => return Err(self.err(format!("期望 ]，但得到 {:?}", t), ti)),
                    }
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Member(Box::new(expr), format!("__index__{}", 0)),
                    );
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Call(
                            Box::new(
                                self.mk_expr(ti, ExpressionKind::Variable("__index__".to_string())),
                            ),
                            vec![
                                {
                                    if let ExpressionKind::Member(inner, _) = expr.node {
                                        *inner
                                    } else {
                                        unreachable!()
                                    }
                                },
                                index,
                            ],
                        ),
                    );
                }
                Some(Ok((Token::Dot, _))) => {
                    ti.next();
                    let member = match ti.peek() {
                        Some(Ok((Token::Ident(n), _))) => n.clone(),
                        // 允许关键字作为成员名（如 .null, .true, .false 等）
                        Some(Ok((Token::Null, _))) => "null".to_string(),
                        Some(Ok((Token::True, _))) => "true".to_string(),
                        Some(Ok((Token::False, _))) => "false".to_string(),
                        Some(Ok((Token::Operation, _))) => "operation".to_string(),
                        Some(Ok((t, _))) => {
                            return Err(self.err(format!("期望成员名，但得到 {:?}", t), ti));
                        }
                        None => return Err(self.err("意外的输入结束", ti)),
                        Some(Err(e)) => return Err(self.err(e.to_string(), ti)),
                    };
                    ti.next(); // 消费成员名 token
                    expr = self.mk_expr(ti, ExpressionKind::Member(Box::new(expr), member));
                }
                Some(Ok((Token::RangeExclusive, _))) => {
                    ti.next();
                    let right = self.parse_primary(ti)?;
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Range(Box::new(expr), Box::new(right), false),
                    );
                }
                Some(Ok((Token::RangeInclusive, _))) => {
                    ti.next();
                    let right = self.parse_primary(ti)?;
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Range(Box::new(expr), Box::new(right), true),
                    );
                }
                Some(Ok((Token::QuestionMark, _))) => {
                    // ? 错误传播运算符
                    ti.next();
                    expr = self.mk_expr(ti, ExpressionKind::TryPropagate(Box::new(expr)));
                }
                Some(Ok((Token::QuestionMarkDot, _))) => {
                    // ?. 可选链成员访问
                    ti.next();
                    let member = match ti.peek() {
                        Some(Ok((Token::Ident(n), _))) => n.clone(),
                        // 允许关键字作为成员名
                        Some(Ok((Token::Null, _))) => "null".to_string(),
                        Some(Ok((Token::True, _))) => "true".to_string(),
                        Some(Ok((Token::False, _))) => "false".to_string(),
                        Some(Ok((Token::Operation, _))) => "operation".to_string(),
                        Some(Ok((t, _))) => {
                            return Err(self.err(format!("期望成员名，但得到 {:?}", t), ti));
                        }
                        None => return Err(self.err("意外的输入结束", ti)),
                        Some(Err(e)) => return Err(self.err(e.to_string(), ti)),
                    };
                    ti.next();
                    expr = self.mk_expr(ti, ExpressionKind::OptionalChain(Box::new(expr), member));
                }
                Some(Ok((Token::DoubleColon, _))) => {
                    // Enum::Variant - enum variant constructor access
                    ti.next();
                    let variant = match ti.peek() {
                        Some(Ok((Token::Ident(n), _))) => n.clone(),
                        // Allow keywords as variant names
                        Some(Ok((Token::Null, _))) => "null".to_string(),
                        Some(Ok((Token::True, _))) => "true".to_string(),
                        Some(Ok((Token::False, _))) => "false".to_string(),
                        Some(Ok((t, _))) => {
                            return Err(self.err(format!("期望变体名，但得到 {:?}", t), ti));
                        }
                        None => return Err(self.err("意外的输入结束", ti)),
                        Some(Err(e)) => return Err(self.err(e.to_string(), ti)),
                    };
                    ti.next();
                    expr = self.mk_expr(ti, ExpressionKind::Member(Box::new(expr), variant));
                }
                Some(Ok((Token::LeftBrace, _))) => {
                    // Record constructor: TypeName { field: value, ... }
                    // The expression must be a type name (variable reference to a record type)
                    // Extract the type name from the expression
                    let type_name = match &expr.node {
                        ExpressionKind::Variable(name) => name.clone(),
                        ExpressionKind::Member(_, member) => {
                            // Handle nested: module.Type { ... }
                            // For now just use the final member name as the record name
                            // Full name resolution happens later during type checking
                            member.clone()
                        }
                        _ => {
                            // This { doesn't belong to us (it's probably the start of a block
                            // like in if condition { ... } or while condition { ... })
                            // Break out of the postfix loop and let the outer syntax handle it
                            break;
                        }
                    };

                    // Try to parse record constructor - if it fails, this { was actually
                    // the start of a block (like for/if/while body), so we restore the iterator to before consuming {
                    // and break, leaving the { for the outer parser to handle.
                    // This perfectly disambiguates cases like `for x in arr {` where arr is a variable identifier
                    // but the { needs to start the loop body not a record constructor.
                    let saved_state = (*ti).clone();
                    ti.next(); // consume {
                    match self.parse_record_constructor_fields(ti) {
                        Ok(fields) => {
                            // Successfully parsed - this is really a record constructor
                            expr = self.mk_expr(ti, ExpressionKind::Record(type_name, fields));
                        }
                        Err(_) => {
                            // Failed to parse - restore to before consuming {
                            *ti = saved_state;
                            // this { is probably the start of a block - break out of postfix loop
                            // leaving { for the outer parser to handle
                            break;
                        }
                    }
                }
                _ => break,
            }
        }
        Ok(expr)
    }

    /// 从已有表达式继续解析后缀操作
    #[allow(dead_code)]
    fn parse_postfix_continue(
        &self,
        ti: &mut TokenIterator,
        mut expr: Expression,
    ) -> Result<Expression, ParseError> {
        loop {
            match ti.peek() {
                Some(Ok((Token::LeftParen, _))) => {
                    ti.next();
                    let args = self.parse_call_arguments(ti)?;
                    expr = self.mk_expr(ti, ExpressionKind::Call(Box::new(expr), args));
                }
                Some(Ok((Token::LeftBracket, _))) => {
                    ti.next();
                    let index = self.parse_expression(ti)?;
                    match self.expect_token(ti, "]")? {
                        Token::RightBracket => {}
                        t => return Err(self.err(format!("期望 ]，但得到 {:?}", t), ti)),
                    }
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Member(Box::new(expr), format!("__index__{}", 0)),
                    );
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Call(
                            Box::new(
                                self.mk_expr(ti, ExpressionKind::Variable("__index__".to_string())),
                            ),
                            vec![
                                {
                                    if let ExpressionKind::Member(inner, _) = expr.node {
                                        *inner
                                    } else {
                                        unreachable!()
                                    }
                                },
                                index,
                            ],
                        ),
                    );
                }
                Some(Ok((Token::Dot, _))) => {
                    ti.next();
                    let member = match ti.peek() {
                        Some(Ok((Token::Ident(n), _))) => n.clone(),
                        // 允许关键字作为成员名（如 .null, .true, .false 等）
                        Some(Ok((Token::Null, _))) => "null".to_string(),
                        Some(Ok((Token::True, _))) => "true".to_string(),
                        Some(Ok((Token::False, _))) => "false".to_string(),
                        Some(Ok((Token::Operation, _))) => "operation".to_string(),
                        Some(Ok((t, _))) => {
                            return Err(self.err(format!("期望成员名，但得到 {:?}", t), ti));
                        }
                        None => return Err(self.err("意外的输入结束", ti)),
                        Some(Err(e)) => return Err(self.err(e.to_string(), ti)),
                    };
                    ti.next(); // 消费成员名 token
                    expr = self.mk_expr(ti, ExpressionKind::Member(Box::new(expr), member));
                }
                Some(Ok((Token::RangeExclusive, _))) => {
                    ti.next();
                    let right = self.parse_primary(ti)?;
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Range(Box::new(expr), Box::new(right), false),
                    );
                }
                Some(Ok((Token::RangeInclusive, _))) => {
                    ti.next();
                    let right = self.parse_primary(ti)?;
                    expr = self.mk_expr(
                        ti,
                        ExpressionKind::Range(Box::new(expr), Box::new(right), true),
                    );
                }
                Some(Ok((Token::QuestionMark, _))) => {
                    ti.next();
                    expr = self.mk_expr(ti, ExpressionKind::TryPropagate(Box::new(expr)));
                }
                Some(Ok((Token::LeftBrace, _))) => {
                    // Record constructor: TypeName { field: value, ... }
                    // The expression must be a type name (variable reference to a record type)
                    // Extract the type name from the expression
                    let type_name = match &expr.node {
                        ExpressionKind::Variable(name) => name.clone(),
                        ExpressionKind::Member(_, member) => {
                            // Handle nested: module.Type { ... }
                            // For now just use the final member name as the record name
                            // Full name resolution happens later during type checking
                            member.clone()
                        }
                        _ => {
                            // This { doesn't belong to us (it's probably the start of a block
                            // like in if condition { ... } or while condition { ... })
                            // Break out of the postfix loop and let the outer syntax handle it
                            break;
                        }
                    };

                    // Try to parse record constructor - if it fails, this { was actually
                    // the start of a block (like for/if/while body), so we restore the iterator to before consuming {
                    // and break, leaving the { for the outer parser to handle.
                    // This perfectly disambiguates cases like `for x in arr { where arr is a variable identifier
                    // but the { needs to start the loop body not a record constructor.
                    let saved_state = (*ti).clone();
                    ti.next(); // consume {
                    match self.parse_record_constructor_fields(ti) {
                        Ok(fields) => {
                            // Successfully parsed - this is really a record constructor
                            expr = self.mk_expr(ti, ExpressionKind::Record(type_name, fields));
                        }
                        Err(_) => {
                            // Failed to parse - this { is probably the start of a block
                            // Restore iterator to before consuming { and break out of postfix loop
                            *ti = saved_state;
                            break;
                        }
                    }
                }
                _ => break,
            }
        }
        Ok(expr)
    }

    fn parse_primary(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let tok = self.expect_token(ti, "表达式")?;
        match tok {
            Token::DecimalInt(s) => {
                let n: i64 = strip_digit_separators(&s)
                    .parse()
                    .map_err(|_| self.err("无效整数", ti))?;
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Integer(n))))
            }
            Token::HexInt(s) => {
                // 0x 字面量按 64 位无符号位型解析：0xFFFF_FFFF_FFFF_FFFF 等
                // 超出 i64::MAX 的掩码常量按二进制补码落到 i64。
                let cleaned = strip_digit_separators(&s);
                let n: i64 = if let Ok(v) = i64::from_str_radix(&cleaned, 16) {
                    v
                } else {
                    u64::from_str_radix(&cleaned, 16)
                        .map(|v| v as i64)
                        .map_err(|_| self.err("无效十六进制整数", ti))?
                };
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Integer(n))))
            }
            Token::OctInt(s) => {
                let n: i64 = i64::from_str_radix(&strip_digit_separators(&s), 8)
                    .map_err(|_| self.err("无效八进制整数", ti))?;
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Integer(n))))
            }
            Token::BinInt(s) => {
                let n: i64 = i64::from_str_radix(&strip_digit_separators(&s), 2)
                    .map_err(|_| self.err("无效二进制整数", ti))?;
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Integer(n))))
            }
            // 带后缀的整数字面量：英文全称（如 `255 unsigned 8-bit integer`）
            Token::SuffixInt(s, suffix) => {
                let s = strip_digit_separators(&s);
                let make_int = |bits: u64, width: UnsignedWidth| {
                    ExpressionKind::Literal(Literal::UnsignedInteger(bits, width))
                };
                let make_signed = |n: i64| ExpressionKind::Literal(Literal::Integer(n));
                match suffix.as_str() {
                    "unsigned 8-bit integer" => {
                        let n: u8 = s.parse().map_err(|_| self.err("无效无符号 8 位整数", ti))?;
                        Ok(self.mk_expr(ti, make_int(n as u64, UnsignedWidth::W8)))
                    }
                    "unsigned 16-bit integer" => {
                        let n: u16 = s
                            .parse()
                            .map_err(|_| self.err("无效无符号 16 位整数", ti))?;
                        Ok(self.mk_expr(ti, make_int(n as u64, UnsignedWidth::W16)))
                    }
                    "unsigned 32-bit integer" => {
                        let n: u32 = s
                            .parse()
                            .map_err(|_| self.err("无效无符号 32 位整数", ti))?;
                        Ok(self.mk_expr(ti, make_int(n as u64, UnsignedWidth::W32)))
                    }
                    "unsigned 64-bit integer" => {
                        let n: u64 = s
                            .parse()
                            .map_err(|_| self.err("无效无符号 64 位整数", ti))?;
                        Ok(self.mk_expr(ti, make_int(n, UnsignedWidth::W64)))
                    }
                    "unsigned 128-bit integer" => {
                        let n: u64 = s
                            .parse()
                            .map_err(|_| self.err("无效无符号 128 位整数", ti))?;
                        Ok(self.mk_expr(ti, make_int(n, UnsignedWidth::W64)))
                    }
                    "signed 8-bit integer"
                    | "signed 16-bit integer"
                    | "signed 32-bit integer"
                    | "signed 64-bit integer"
                    | "signed 128-bit integer" => {
                        let n: i64 = s.parse().map_err(|_| self.err("无效有符号整数", ti))?;
                        Ok(self.mk_expr(ti, make_signed(n)))
                    }
                    _ => Err(self.err(format!("未知的整数后缀: {}", suffix), ti)),
                }
            }
            Token::Float(s) => {
                let f: f64 = strip_digit_separators(&s)
                    .parse()
                    .map_err(|_| self.err("无效浮点数", ti))?;
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Float(f))))
            }
            Token::True => Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Boolean(true)))),
            Token::False => Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Boolean(false)))),
            Token::Null => Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Null))),

            Token::Await => {
                // await expression
                let expr = self.parse_postfix(ti)?;
                Ok(self.mk_expr(ti, ExpressionKind::Await(Box::new(expr))))
            }

            Token::StringQuote | Token::MultilineStringQuote => self.parse_string(ti),
            Token::RawStringQuote => self.parse_raw_string(ti),
            Token::StringContent(c) => {
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::String(c))))
            }
            Token::CharContent(c) => {
                let ch = c.chars().next().unwrap_or('\0');
                Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Char(ch))))
            }
            token if self.token_to_identifier_name(token.clone()).is_some() => {
                let name = self
                    .token_to_identifier_name(token)
                    .expect("checked identifier-like token");
                // 检查是否是 lambda: identifier -> expr
                if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                    ti.next(); // 消费 ->
                    let params = vec![Parameter {
                        name,
                        type_annot: None,
                        default: None,
                        span: self.current_span(ti),
                    }];
                    let body_expr = self.parse_expression(ti)?;
                    let block = Block {
                        statements: vec![self.mk_stmt(ti, StatementKind::Expression(body_expr))],
                    };
                    return Ok(self.mk_expr(ti, ExpressionKind::Lambda(params, block)));
                }
                // 检查是否是函数调用
                if matches!(ti.peek(), Some(Ok((Token::LeftParen, _)))) {
                    // Some/None/Ok/Err 等作为枚举构造函数处理
                    ti.next();
                    let (positional_args, named_fields) =
                        self.parse_call_or_record_arguments(ti)?;
                    if let Some(fields) = named_fields {
                        // Record construction: TypeName(field1: value1, field2: value2)
                        Ok(self.mk_expr(ti, ExpressionKind::Record(name, fields)))
                    } else {
                        // Regular function call (including enum constructors like Some, None, Ok, Err)
                        Ok(self.mk_expr(
                            ti,
                            ExpressionKind::Call(
                                Box::new(self.mk_expr(ti, ExpressionKind::Variable(name))),
                                positional_args,
                            ),
                        ))
                    }
                } else {
                    Ok(self.mk_expr(ti, ExpressionKind::Variable(name)))
                }
            }
            // self 关键字 - 表示当前实例
            Token::SelfLower => Ok(self.mk_expr(ti, ExpressionKind::Variable("self".to_string()))),
            // Self 关键字 - 表示自身类型（在类型上下文中使用）
            Token::SelfUpper => Ok(self.mk_expr(ti, ExpressionKind::Variable("Self".to_string()))),
            // if-then-else 表达式 (需要 then 关键字)
            Token::If => self.parse_if_expr(ti),
            Token::When => self.parse_when(ti),
            Token::Match => {
                let stmt = self.parse_match(ti)?;
                if let StatementKind::Match(match_stmt) = stmt.node {
                    return Ok(self.mk_expr(
                        ti,
                        ExpressionKind::Match(Box::new(match_stmt.expression), match_stmt.cases),
                    ));
                }
                unreachable!("parse_match should return Match statement")
            }
            Token::Given => {
                // given expression { ... match cases ... }
                let discriminant = self.parse_expression(ti)?;
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }
                let mut cases = Vec::new();
                while let Some(token_result) = ti.peek() {
                    match token_result {
                        Ok((Token::RightBrace, _)) => {
                            ti.next();
                            break;
                        }
                        Ok((Token::Is, _)) => {
                            ti.next();
                            let pattern = self.parse_pattern(ti)?;
                            match self.expect_token(ti, "=>")? {
                                Token::FatArrow => {}
                                t => return Err(self.err(format!("期望 =>，但得到 {:?}", t), ti)),
                            }
                            let body_expr = self.parse_expression(ti)?;
                            // 将表达式包装为单个语句的块
                            let body = Block {
                                statements: vec![
                                    self.mk_stmt(ti, StatementKind::Expression(body_expr))
                                ],
                            };
                            cases.push(MatchCase {
                                pattern,
                                guard: None,
                                body,
                            });
                            // 可选逗号分隔
                            if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                                ti.next();
                            }
                        }
                        Ok((Token::When, _)) => {
                            // guard 模式: is pattern when condition => body
                            ti.next();
                            let pattern = self.parse_pattern(ti)?;
                            let guard = self.parse_expression(ti)?;
                            match self.expect_token(ti, "=>")? {
                                Token::FatArrow => {}
                                t => return Err(self.err(format!("期望 =>，但得到 {:?}", t), ti)),
                            }
                            let body_expr = self.parse_expression(ti)?;
                            // 将表达式包装为单个语句的块
                            let body = Block {
                                statements: vec![
                                    self.mk_stmt(ti, StatementKind::Expression(body_expr))
                                ],
                            };
                            cases.push(MatchCase {
                                pattern,
                                guard: Some(guard),
                                body,
                            });
                            if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                                ti.next();
                            }
                        }
                        _ => {
                            return Err(self.err("期望 is 开始匹配分支，或 } 结束匹配", ti));
                        }
                    }
                }
                Ok(self.mk_expr(ti, ExpressionKind::Match(Box::new(discriminant), cases)))
            }
            Token::LeftParen => {
                if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                    // 处理空括号 () 作为 Unit 类型
                    ti.next();
                    // 检查是否是空参数 lambda: () -> expr
                    if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                        ti.next(); // 消费 ->
                        let body_expr = self.parse_expression(ti)?;
                        let block = Block {
                            statements: vec![self.mk_stmt(ti, StatementKind::Expression(body_expr))],
                        };
                        return Ok(self.mk_expr(ti, ExpressionKind::Lambda(Vec::new(), block)));
                    }
                    Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::Unit)))
                } else {
                    // 尝试解析为 lambda 参数或表达式
                    let first = self.parse_expression(ti)?;

                    // 检查是否后面跟着逗号（多参数 lambda）、冒号（带类型注解的参数）或右括号
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _))))
                        || matches!(ti.peek(), Some(Ok((Token::Colon, _))))
                    {
                        // 可能是多参数 lambda
                        let mut params = vec![];

                        // 检查第一个是否是变量
                        if let ExpressionKind::Variable(name) = first.node.clone() {
                            params.push(Parameter {
                                name,
                                type_annot: None,
                                default: None,
                                span: first.span,
                            });
                        } else {
                            // 不是参数列表，解析为元组/数组
                            // 回退：将 first 作为第一个元素，继续解析
                            let mut elements = vec![first];
                            while matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                                ti.next();
                                if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                                    break;
                                }
                                elements.push(self.parse_expression(ti)?);
                            }
                            match self.expect_token(ti, ")")? {
                                Token::RightParen => {}
                                t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                            }
                            // 返回元组表达式
                            if elements.len() == 1 {
                                return Ok(self.mk_expr(
                                    ti,
                                    ExpressionKind::Parenthesized(Box::new(elements.remove(0))),
                                ));
                            }
                            // 多个元素返回元组
                            return Ok(self.mk_expr(ti, ExpressionKind::Tuple(elements)));
                        }

                        // 检查第一个参数后面是否有类型注解 (a: type)
                        if matches!(ti.peek(), Some(Ok((Token::Colon, _)))) {
                            ti.next(); // consume ':'
                            if let Some(p) = params.first_mut() {
                                p.type_annot = Some(self.parse_type(ti)?);
                            }
                        }

                        // 继续解析更多参数
                        while matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                            ti.next();
                            if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                                break;
                            }
                            // 解析参数: 支持类型注解
                            let (name, type_annot, span) = self.parse_lambda_param(ti)?;
                            params.push(Parameter {
                                name,
                                type_annot,
                                default: None,
                                span,
                            });
                        }

                        // 消费右括号
                        match self.expect_token(ti, ")")? {
                            Token::RightParen => {}
                            t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                        }

                        // 检查是否是 lambda (后面跟着 ->)
                        if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                            ti.next(); // 消费 ->
                            let body_expr = self.parse_expression(ti)?;
                            let block = Block {
                                statements: vec![
                                    self.mk_stmt(ti, StatementKind::Expression(body_expr))
                                ],
                            };
                            Ok(self.mk_expr(ti, ExpressionKind::Lambda(params, block)))
                        } else {
                            // 不是 lambda，是语法错误（多参数必须有 ->）
                            Err(self.err("期望 ->", ti))
                        }
                    } else {
                        // 单个表达式
                        match self.expect_token(ti, ")")? {
                            Token::RightParen => {}
                            t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                        }
                        // 检查是否是单参数 lambda
                        if let ExpressionKind::Variable(name) = first.node.clone() {
                            if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                                ti.next(); // 消费 ->
                                let params = vec![Parameter {
                                    name,
                                    type_annot: None,
                                    default: None,
                                    span: first.span,
                                }];
                                let body_expr = self.parse_expression(ti)?;
                                let block = Block {
                                    statements: vec![
                                        self.mk_stmt(ti, StatementKind::Expression(body_expr))
                                    ],
                                };
                                return Ok(self.mk_expr(ti, ExpressionKind::Lambda(params, block)));
                            }
                        }
                        Ok(self.mk_expr(ti, ExpressionKind::Parenthesized(Box::new(first))))
                    }
                }
            }
            Token::LeftBracket => {
                let mut elems = Vec::new();
                if !matches!(ti.peek(), Some(Ok((Token::RightBracket, _)))) {
                    loop {
                        elems.push(self.parse_expression(ti)?);
                        match ti.peek() {
                            Some(Ok((Token::Comma, _))) => {
                                ti.next();
                                if matches!(ti.peek(), Some(Ok((Token::RightBracket, _)))) {
                                    break;
                                }
                            }
                            _ => break,
                        }
                    }
                }
                match self.expect_token(ti, "]")? {
                    Token::RightBracket => {}
                    t => return Err(self.err(format!("期望 ]，但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(ti, ExpressionKind::Array(elems)))
            }
            Token::LeftBrace => {
                // 智能区分：代码块 vs 字典字面量
                // 规则：
                // 1. 如果接下来是语句关键字 (let/if/while/for/return/break/continue/match/...) → 代码块
                // 2. 如果接下来是 }  → 不能区分空块和空字典，暂按字典处理（因为 x = {} 需要字典语义）
                // 3. 如果接下来是标识符或字符串，再向后再看一个 token，如果是 : 或 => → 字典
                // 4. 否则按字典尝试（解析失败就是语法错误）
                let is_block = matches!(
                    ti.peek(),
                    Some(Ok((Token::Let, _)))
                        | Some(Ok((Token::Const, _)))
                        | Some(Ok((Token::Var, _)))
                        | Some(Ok((Token::Mut, _)))
                        | Some(Ok((Token::If, _)))
                        | Some(Ok((Token::While, _)))
                        | Some(Ok((Token::For, _)))
                        | Some(Ok((Token::Return, _)))
                        | Some(Ok((Token::Break, _)))
                        | Some(Ok((Token::Continue, _)))
                        | Some(Ok((Token::Match, _)))
                        | Some(Ok((Token::Given, _)))
                        | Some(Ok((Token::New, _)))
                        | Some(Ok((Token::Import, _)))
                        | Some(Ok((Token::Export, _)))
                        | Some(Ok((Token::Module, _)))
                        | Some(Ok((Token::Use, _)))
                        | Some(Ok((Token::Try, _)))
                        | Some(Ok((Token::Catch, _)))
                        | Some(Ok((Token::Finally, _)))
                        | Some(Ok((Token::Await, _)))
                        | Some(Ok((Token::When, _)))
                        | Some(Ok((Token::Async, _)))
                        | Some(Ok((Token::Atomic, _)))
                        | Some(Ok((Token::Concurrently, _)))
                );
                if is_block {
                    let block = self.parse_block(ti)?;
                    return Ok(self.mk_expr(ti, ExpressionKind::Block(block)));
                }
                // 解析字典字面量
                let mut pairs = Vec::new();
                if !matches!(ti.peek(), Some(Ok((Token::RightBrace, _)))) {
                    loop {
                        // 解析键
                        let key = self.expect_token(ti, "键")?;
                        let key_expr = match key {
                            Token::Ident(name) => {
                                self.mk_expr(ti, ExpressionKind::Literal(Literal::String(name)))
                            }
                            Token::Operation => self.mk_expr(
                                ti,
                                ExpressionKind::Literal(Literal::String("operation".to_string())),
                            ),
                            Token::StringQuote | Token::MultilineStringQuote => {
                                self.parse_string(ti)?
                            }
                            Token::StringContent(s) => {
                                self.mk_expr(ti, ExpressionKind::Literal(Literal::String(s)))
                            }
                            _ => return Err(self.err(format!("期望键，但得到 {:?}", key), ti)),
                        };

                        // 解析 => 或 : (支持两种分隔符)
                        match self.expect_token(ti, "=> 或 :")? {
                            Token::FatArrow | Token::Colon => {}
                            t => return Err(self.err(format!("期望 => 或 :，但得到 {:?}", t), ti)),
                        }

                        // 解析值
                        let value = self.parse_expression(ti)?;
                        pairs.push((key_expr, value));

                        match ti.peek() {
                            Some(Ok((Token::Comma, _))) => {
                                ti.next();
                            }
                            _ => break,
                        }
                    }
                }
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}, 但得到 {:?}", t), ti)),
                }
                Ok(self.mk_expr(ti, ExpressionKind::Dictionary(pairs)))
            }
            Token::Function => {
                // Lambda 表达式: function(params) -> expr 或 function(params) { block }
                // 解析参数列表
                match self.expect_token(ti, "(")? {
                    Token::LeftParen => {}
                    t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
                }
                let params = self.parse_param_list(ti)?;

                // 检查是 -> expr 还是 { block }
                if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                    // function(params) -> expr 形式
                    ti.next();
                    let expr = self.parse_expression(ti)?;
                    // 将单个表达式包装为 Block
                    let block = Block {
                        statements: vec![self.mk_stmt(ti, StatementKind::Expression(expr))],
                    };
                    Ok(self.mk_expr(ti, ExpressionKind::Lambda(params, block)))
                } else if matches!(ti.peek(), Some(Ok((Token::LeftBrace, _)))) {
                    // function(params) { block } 形式
                    ti.next();
                    let block = self.parse_block(ti)?;
                    Ok(self.mk_expr(ti, ExpressionKind::Lambda(params, block)))
                } else {
                    Err(self.err("期望 -> 或 { 在 lambda 参数之后", ti))
                }
            }
            Token::Handle => {
                // handle expr with { EffectName -> handler, ... }
                // 解析被处理的表达式
                let inner_expr = self.parse_expression(ti)?;

                // 期望 with 关键字
                match self.expect_token(ti, "with")? {
                    Token::With => {}
                    t => return Err(self.err(format!("期望 with，但得到 {:?}", t), ti)),
                }

                // 期望 {
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }

                // 解析 effect handlers
                let mut handlers = Vec::new();
                if !matches!(ti.peek(), Some(Ok((Token::RightBrace, _)))) {
                    loop {
                        // 解析 effect 名称
                        let effect_name = match self.expect_token(ti, "effect name")? {
                            Token::Ident(name) => name,
                            t => {
                                return Err(
                                    self.err(format!("期望 effect 名称，但得到 {:?}", t), ti)
                                )
                            }
                        };

                        // 期望 ->
                        match self.expect_token(ti, "->")? {
                            Token::Arrow => {}
                            t => return Err(self.err(format!("期望 ->，但得到 {:?}", t), ti)),
                        }

                        // 解析 handler 表达式
                        let handler_expr = self.parse_expression(ti)?;
                        handlers.push((effect_name, handler_expr));

                        match ti.peek() {
                            Some(Ok((Token::Comma, _))) => {
                                ti.next();
                            }
                            _ => break,
                        }
                    }
                }

                // 期望 }
                match self.expect_token(ti, "}")? {
                    Token::RightBrace => {}
                    t => return Err(self.err(format!("期望 }}，但得到 {:?}", t), ti)),
                }

                Ok(self.mk_expr(ti, ExpressionKind::Handle(Box::new(inner_expr), handlers)))
            }
            t => Err(self.err(format!("期望表达式，但得到 {:?}", t), ti)),
        }
    }

    fn parse_if_expr(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        // if condition then expr else expr
        // or if condition { ... } else { ... }
        // 解析条件：使用 parse_or 来正确处理优先级
        let condition = self.parse_or(ti)?;

        let then_expr = if matches!(ti.peek(), Some(Ok((Token::LeftBrace, _)))) {
            ti.next();
            let then_block = self.parse_block(ti)?;
            self.mk_expr(ti, ExpressionKind::Block(then_block))
        } else {
            if !matches!(ti.peek(), Some(Ok((Token::Then, _)))) {
                return Err(self.err(format!("期望 then 关键字，但得到 {:?}", ti.peek()), ti));
            }
            ti.next(); // consume 'then'
            self.parse_expression(ti)?
        };

        // 期望 else 关键字
        if !matches!(ti.peek(), Some(Ok((Token::Else, _)))) {
            return Err(self.err(format!("期望 else，但得到 {:?}", ti.peek()), ti));
        }
        ti.next(); // consume 'else'

        // 检查是否是 else if
        if matches!(ti.peek(), Some(Ok((Token::If, _)))) {
            ti.next();
            let else_expr = self.parse_if_expr(ti)?;
            return Ok(self.mk_expr(
                ti,
                ExpressionKind::If(
                    Box::new(condition),
                    Box::new(then_expr),
                    Box::new(else_expr),
                ),
            ));
        }

        let else_expr = if matches!(ti.peek(), Some(Ok((Token::LeftBrace, _)))) {
            ti.next();
            let else_block = self.parse_block(ti)?;
            self.mk_expr(ti, ExpressionKind::Block(else_block))
        } else {
            self.parse_expression(ti)?
        };

        Ok(self.mk_expr(
            ti,
            ExpressionKind::If(
                Box::new(condition),
                Box::new(then_expr),
                Box::new(else_expr),
            ),
        ))
    }

    fn parse_when(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let condition = self.parse_or(ti)?;

        // Check if it's pattern matching form: when expr is { ... }
        // or ternary form: when expr then expr else expr
        match ti.peek() {
            Some(Ok((Token::Is, _))) => {
                // Pattern matching form: when expr is { pattern => result }
                // Convert to Match expression internally
                ti.next(); // consume 'is'
                match self.expect_token(ti, "{")? {
                    Token::LeftBrace => {}
                    t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
                }

                // Parse pattern matching cases
                let mut cases = Vec::new();
                while let Some(token_result) = ti.peek() {
                    match token_result {
                        Ok((Token::RightBrace, _)) => {
                            ti.next();
                            break;
                        }
                        Ok((Token::Comma, _)) => {
                            // 跳过分隔逗号
                            ti.next();
                        }
                        Ok(_) => {
                            // Parse pattern
                            let pattern = self.parse_pattern(ti)?;

                            // Check for optional guard: pattern if condition => result
                            let guard = if matches!(ti.peek(), Some(Ok((Token::If, _)))) {
                                ti.next(); // consume 'if'
                                Some(self.parse_expression(ti)?)
                            } else {
                                None
                            };

                            // Expect =>
                            match self.expect_token(ti, "=>")? {
                                Token::FatArrow => {}
                                t => return Err(self.err(format!("期望 =>，但得到 {:?}", t), ti)),
                            }

                            // Parse result expression and convert to Block
                            let result_expr = self.parse_expression(ti)?;
                            // 跳过可选的分隔符（逗号或分号）
                            if matches!(
                                ti.peek(),
                                Some(Ok((Token::Comma, _))) | Some(Ok((Token::Semicolon, _)))
                            ) {
                                ti.next();
                            }
                            let body = Block {
                                statements: vec![Statement {
                                    span: result_expr.span,
                                    node: StatementKind::Expression(result_expr),
                                }],
                            };

                            cases.push(MatchCase {
                                pattern,
                                body,
                                guard,
                            });
                        }
                        Err(e) => return Err(self.err(e.to_string(), ti)),
                    }
                }

                return Ok(self.mk_expr(ti, ExpressionKind::Match(Box::new(condition), cases)));
            }
            _ => {
                // Ternary form: when expr then expr else expr
                // Accept either "then" keyword or expression followed by "else"
            }
        }

        // Support block-bodied form: when condition { ... } else { ... }
        let then_expr = if matches!(ti.peek(), Some(Ok((Token::LeftBrace, _)))) {
            ti.next();
            let then_block = self.parse_block(ti)?;
            self.mk_expr(ti, ExpressionKind::Block(then_block))
        } else {
            // Try to parse as ternary: when expr then expr else expr
            self.parse_or(ti)?
        };

        // Look for "else" keyword
        match ti.peek() {
            Some(Ok((Token::Else, _))) => {
                ti.next();
            }
            Some(Ok((Token::Ident(ref s), _))) if s == "else" => {
                ti.next();
            }
            _ => {
                return Err(self.err(
                    format!(
                        "期望 else，但得到 {:?}",
                        ti.peek()
                            .map(|t| format!("{:?}", t.as_ref().unwrap().0))
                            .unwrap_or_default()
                    ),
                    ti,
                ));
            }
        }
        let else_expr = if matches!(ti.peek(), Some(Ok((Token::LeftBrace, _)))) {
            ti.next();
            let else_block = self.parse_block(ti)?;
            self.mk_expr(ti, ExpressionKind::Block(else_block))
        } else {
            self.parse_or(ti)?
        };

        Ok(self.mk_expr(
            ti,
            ExpressionKind::If(
                Box::new(condition),
                Box::new(then_expr),
                Box::new(else_expr),
            ),
        ))
    }

    fn parse_call_arguments(&self, ti: &mut TokenIterator) -> Result<Vec<Expression>, ParseError> {
        let mut args = Vec::new();
        if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
            ti.next();
            return Ok(args);
        }
        loop {
            // 直接解析表达式，这样可以正确处理二元运算符等
            args.push(self.parse_expression(ti)?);
            match ti.peek() {
                Some(Ok((Token::Comma, _))) => {
                    ti.next();
                }
                _ => break,
            }
        }
        match self.expect_token(ti, ")")? {
            Token::RightParen => {}
            t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
        }
        Ok(args)
    }

    /// Parse call arguments that may be either positional or named (field: value)
    /// Returns a tuple of (positional_args, named_fields)
    /// If named_fields is Some, it's a record construction
    #[allow(clippy::type_complexity)]
    fn parse_call_or_record_arguments(
        &self,
        ti: &mut TokenIterator,
    ) -> Result<(Vec<Expression>, Option<Vec<(String, Expression)>>), ParseError> {
        let mut positional_args = Vec::new();
        let mut named_fields: Option<Vec<(String, Expression)>> = None;

        if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
            ti.next();
            return Ok((positional_args, None));
        }

        loop {
            // Check if this looks like a named argument (identifier followed by colon)
            // Parse expression and check if it's a binary expression with colon-like pattern
            let expr = self.parse_expression(ti)?;

            // Check if this was actually a named argument by looking for pattern:
            // We parsed an identifier, and now the next token is colon
            // Actually, we need to detect this BEFORE parsing the expression
            // Let's use a different approach: check if the expression is just an identifier
            // and if the NEXT token after parsing is a colon (which would be an error case)

            // Actually, let's detect it differently:
            // The expression we just parsed could be part of a "name: value" pair if:
            // 1. It's a simple variable reference
            // 2. The next token is a colon (but we already consumed past it in expression parsing)

            // Let me try yet another approach: check before parsing
            let is_named = if let ExpressionKind::Variable(name) = &expr.node {
                // This expression is just a variable - it might be the name in "name: value"
                // Check if there's a colon following (but we can't easily do this now)
                // Store and handle later
                Some(name.clone())
            } else {
                None
            };

            // If we have an identifier and the next token is colon, this is a named arg
            if let Some(name) = is_named {
                // Check if there's a colon (this would mean the expression parser didn't consume it)
                // But wait - the expression parser should have parsed "name: value" as a binary op
                // Actually no, colon is not a binary operator

                // Let's check if the colon is next
                if matches!(ti.peek(), Some(Ok((Token::Colon, _)))) {
                    // This is a named argument!
                    ti.next(); // consume colon
                    let value = self.parse_expression(ti)?;
                    if named_fields.is_none() {
                        named_fields = Some(Vec::new());
                    }
                    named_fields.as_mut().unwrap().push((name, value));
                } else {
                    // Not a named argument, it's a positional argument
                    if named_fields.is_some() {
                        return Err(self.err("命名参数后不能有位置参数", ti));
                    }
                    positional_args.push(expr);
                }
            } else {
                // Not an identifier, must be positional
                if named_fields.is_some() {
                    return Err(self.err("命名参数后不能有位置参数", ti));
                }
                positional_args.push(expr);
            }

            match ti.peek() {
                Some(Ok((Token::Comma, _))) => {
                    ti.next();
                }
                _ => break,
            }
        }

        match self.expect_token(ti, ")")? {
            Token::RightParen => {}
            t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
        }

        Ok((positional_args, named_fields))
    }

    /// Parse record constructor arguments inside braces: { field1: value1, field2: value2, }
    fn parse_record_constructor_fields(
        &self,
        ti: &mut TokenIterator,
    ) -> Result<Vec<(String, Expression)>, ParseError> {
        let parse_field_name = |ti: &mut TokenIterator| -> Result<String, ParseError> {
            match ti.peek() {
                Some(Ok((Token::Ident(n), _))) => {
                    let name = n.clone();
                    ti.next();
                    Ok(name)
                }
                Some(Ok((Token::Operation, _))) => {
                    ti.next();
                    Ok("operation".to_string())
                }
                Some(Ok((t, _))) => Err(self.err(format!("期望字段名，但得到 {:?}", t), ti)),
                None => Err(self.err("意外的输入结束", ti)),
                Some(Err(e)) => Err(self.err(e.to_string(), ti)),
            }
        };

        let mut fields = Vec::new();

        if matches!(ti.peek(), Some(Ok((Token::RightBrace, _)))) {
            ti.next();
            return Ok(fields);
        }

        loop {
            // Allow skipped keywords: public/private at field level (not useful in constructor but allowed)
            match ti.peek() {
                Some(Ok((Token::Public, _))) | Some(Ok((Token::Private, _))) => {
                    ti.next();
                    continue;
                }
                _ => {}
            }

            let name = parse_field_name(ti)?;

            // Expect colon after field name
            match self.expect_token(ti, ":")? {
                Token::Colon => {}
                t => return Err(self.err(format!("期望 :，但得到 {:?}", t), ti)),
            }
            // expect_token already consumed the colon

            // Parse the field value
            let value = self.parse_expression(ti)?;
            fields.push((name, value));

            // Comma or closing brace
            match ti.peek() {
                Some(Ok((Token::Comma, _))) => {
                    ti.next();
                    // Allow trailing comma - check if next token is already closing brace
                    if matches!(ti.peek(), Some(Ok((Token::RightBrace, _)))) {
                        ti.next();
                        break;
                    }
                }
                Some(Ok((Token::RightBrace, _))) => {
                    ti.next();
                    break;
                }
                _ => break,
            }
        }

        Ok(fields)
    }

    fn parse_type(&self, ti: &mut TokenIterator) -> Result<Type, ParseError> {
        // 全称浮点位宽：`N-bit float`（SPEC §2.1.2）。位宽本身不进入 AST：
        // 所有后端当前都用 64 位 double 求值。
        if matches!(ti.peek(), Some(&Ok((Token::DecimalInt(_), _)))) {
            let n = self.expect_token(ti, "位宽")?;
            if let Token::DecimalInt(ref digits) = n {
                let width: u32 = strip_digit_separators(digits).parse().unwrap_or(0);
                if matches!(width, 16 | 32 | 64 | 128) {
                    self.expect_token(ti, "'-' 分隔符")?;
                    match self.expect_token(ti, "'bit'")? {
                        Token::Ident(ref b) if b == "bit" => {}
                        t => return Err(self.err(format!("期望 bit，但得到 {:?}", t), ti)),
                    }
                    match self.expect_token(ti, "float")? {
                        Token::Ident(ref name) if name == "float" => return Ok(Type::Float),
                        t => return Err(self.err(format!("期望 float，但得到 {:?}", t), ti)),
                    }
                }
            }
            return Err(self.err(format!("期望类型名，但得到 {:?}", n), ti));
        }
        if matches!(ti.peek(), Some(&Ok((Token::Function, _)))) {
            ti.next(); // consume function
            match self.expect_token(ti, "(")? {
                Token::LeftParen => {}
                t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
            }

            let mut params = Vec::new();
            if !matches!(ti.peek(), Some(&Ok((Token::RightParen, _)))) {
                loop {
                    params.push(Box::new(self.parse_type(ti)?));
                    match ti.peek() {
                        Some(Ok((Token::Comma, _))) => {
                            ti.next();
                        }
                        _ => break,
                    }
                }
            }

            match self.expect_token(ti, ")")? {
                Token::RightParen => {}
                t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
            }

            match self.expect_token(ti, "->")? {
                Token::Arrow => {}
                t => return Err(self.err(format!("期望 ->，但得到 {:?}", t), ti)),
            }

            let return_type = self.parse_type(ti)?;
            return Ok(Type::Function(params, Box::new(return_type)));
        }

        // Handle unit type: ()
        if matches!(ti.peek(), Some(&Ok((Token::LeftParen, _)))) {
            let mut probe = ti.clone();
            probe.next(); // consume (
            let mut paren_depth = 1;
            let is_function_type = loop {
                match probe.next() {
                    Some(Ok((Token::LeftParen, _))) => {
                        paren_depth += 1;
                    }
                    Some(Ok((Token::RightParen, _))) => {
                        paren_depth -= 1;
                        if paren_depth == 0 {
                            break matches!(probe.peek(), Some(Ok((Token::Arrow, _))));
                        }
                    }
                    Some(Ok((_t, _))) => {}
                    _ => break false,
                }
            };

            if is_function_type {
                ti.next(); // consume (
                let mut params = Vec::new();
                if !matches!(ti.peek(), Some(&Ok((Token::RightParen, _)))) {
                    loop {
                        params.push(Box::new(self.parse_type(ti)?));
                        match ti.peek() {
                            Some(Ok((Token::Comma, _))) => {
                                ti.next();
                            }
                            _ => break,
                        }
                    }
                }

                match self.expect_token(ti, ")")? {
                    Token::RightParen => {}
                    t => return Err(self.err(format!("期望 )，但得到 {:?}", t), ti)),
                }

                match self.expect_token(ti, "->")? {
                    Token::Arrow => {}
                    t => return Err(self.err(format!("期望 ->，但得到 {:?}", t), ti)),
                }

                let return_type = self.parse_type(ti)?;
                return Ok(Type::Function(params, Box::new(return_type)));
            }

            ti.next(); // consume (
            if matches!(ti.peek(), Some(&Ok((Token::RightParen, _)))) {
                ti.next(); // consume )
                return Ok(Type::Unit);
            }

            let mut types = Vec::new();
            loop {
                types.push(self.parse_type(ti)?);
                match ti.peek() {
                    Some(Ok((Token::Comma, _))) => {
                        ti.next();
                    }
                    Some(Ok((Token::RightParen, _))) => {
                        ti.next();
                        break;
                    }
                    _ => return Err(self.err("期望 , 或 ) 在元组类型中", ti)),
                }
            }

            if types.len() == 1 {
                return Ok(types.remove(0));
            }

            return Ok(Type::Tuple(types));
        }

        // Handle reference types: &T or &mut T
        if matches!(ti.peek(), Some(&Ok((Token::Ampersand, _)))) {
            ti.next(); // consume &
                       // Check for &mut (mut can be Token::Mut or Token::Mutable keyword)
            let is_mutable = matches!(ti.peek(), Some(&Ok((Token::Mut, _))))
                || matches!(ti.peek(), Some(&Ok((Token::Mutable, _))));
            if is_mutable {
                ti.next(); // consume mut/mutable
            }
            let inner_type = self.parse_type(ti)?;
            return if is_mutable {
                Ok(Type::MutableReference(Box::new(inner_type)))
            } else {
                Ok(Type::Reference(Box::new(inner_type)))
            };
        }

        // Handle pointer types: *T, *const T, or *mut T
        if matches!(ti.peek(), Some(&Ok((Token::Asterisk, _)))) {
            ti.next(); // consume *
            let inner_type;
            // Check for *const or *mut
            if matches!(ti.peek(), Some(&Ok((Token::Const, _))))
                || matches!(ti.peek(), Some(&Ok((Token::Ident(ref name), _))) if name == "const")
            {
                ti.next(); // consume const
                inner_type = self.parse_type(ti)?;
                return Ok(Type::ConstPointer(Box::new(inner_type)));
            } else if matches!(ti.peek(), Some(&Ok((Token::Mut, _))))
                || matches!(ti.peek(), Some(&Ok((Token::Mutable, _))))
                || matches!(ti.peek(), Some(&Ok((Token::Ident(ref name), _))) if name == "mut")
            {
                ti.next(); // consume mut
                inner_type = self.parse_type(ti)?;
                return Ok(Type::MutPointer(Box::new(inner_type)));
            } else {
                inner_type = self.parse_type(ti)?;
                return Ok(Type::Pointer(Box::new(inner_type)));
            }
        }

        // Handle array/slice types: [T] or fixed-size [T; N]
        if matches!(ti.peek(), Some(&Ok((Token::LeftBracket, _)))) {
            ti.next(); // consume [
            let inner_type = self.parse_type(ti)?;
            // `; N` makes it a fixed-size array (value semantics).
            if matches!(ti.peek(), Some(&Ok((Token::Semicolon, _)))) {
                ti.next(); // consume ;
                let n_tok = self.expect_token(ti, "数组长度")?;
                let n = match &n_tok {
                    Token::DecimalInt(s) => strip_digit_separators(s)
                        .parse::<usize>()
                        .map_err(|_| self.err(format!("无效的数组长度: {}", s), ti))?,
                    t => return Err(self.err(format!("期望数组长度，但得到 {:?}", t), ti)),
                };
                match self.expect_token(ti, "]")? {
                    Token::RightBracket => {}
                    t => return Err(self.err(format!("期望 ]，但得到 {:?}", t), ti)),
                }
                return Ok(Type::FixedArray(Box::new(inner_type), n));
            }
            match self.expect_token(ti, "]")? {
                Token::RightBracket => {}
                t => return Err(self.err(format!("期望 ]，但得到 {:?}", t), ti)),
            }
            return Ok(Type::Array(Box::new(inner_type)));
        }

        let tok = self.expect_token(ti, "类型名")?;
        let base_type_name = match tok {
            Token::Ident(name) => name,
            t => return Err(self.err(format!("期望类型名，但得到 {:?}", t), ti)),
        };

        // 处理 signed / unsigned 类型（支持完整形式：signed 32-bit integer, unsigned 16-bit integer）
        if base_type_name == "unsigned" || base_type_name == "signed" {
            let next_tok = self.expect_token(ti, "类型名或数字")?;
            match next_tok {
                // short form: signed integer / unsigned integer
                Token::Ident(ref name) if name == "integer" => {
                    if base_type_name == "unsigned" {
                        return Ok(Type::UnsignedInt(None));
                    } else {
                        return Ok(Type::Int);
                    }
                }
                // full form: signed N-bit integer / unsigned N-bit integer
                // N is a number, then -, then bit, then integer
                Token::DecimalInt(n) => {
                    // consume N (already consumed by expect_token), consume '-', consume 'bit'
                    self.expect_token(ti, "'-' 分隔符")?; // the '-' in 32-bit
                    self.expect_token(ti, "'bit'")?; // the 'bit' in 32-bit
                    self.expect_token(ti, "integer")?; // the final 'integer' keyword
                                                       // 解析位宽
                    let width = strip_digit_separators(&n)
                        .parse::<u32>()
                        .ok()
                        .and_then(|bits| match bits {
                            8 => Some(UnsignedWidth::W8),
                            16 => Some(UnsignedWidth::W16),
                            32 => Some(UnsignedWidth::W32),
                            64 => Some(UnsignedWidth::W64),
                            128 => Some(UnsignedWidth::W128),
                            _ => None,
                        });
                    if base_type_name == "unsigned" {
                        return Ok(Type::UnsignedInt(width));
                    } else {
                        return Ok(Type::Int);
                    }
                }
                Token::Ident(_) => {
                    // could be something like "long" - we just ignore it and expect integer next
                    self.expect_token(ti, "integer")?;
                    if base_type_name == "unsigned" {
                        return Ok(Type::UnsignedInt(None));
                    } else {
                        return Ok(Type::Int);
                    }
                }
                t => {
                    return Err(self.err(
                        format!(
                            "期望 integer 或 <N>-bit 在 {} 之后，但得到 {:?}",
                            base_type_name, t
                        ),
                        ti,
                    ))
                }
            }
        }

        // 全称浮点位宽：`float` 后紧跟 `N-bit float` 时，位宽由后端决定
        // （当前所有后端统一按 64 位求值；与 SPEC §2.1.2 的写法一致）。
        // `N-bit float` 的前置形式在 parse_type 入口已处理。
        if base_type_name == "float" && matches!(ti.peek(), Some(&Ok((Token::DecimalInt(_), _)))) {
            let _ = self.expect_token(ti, "位宽")?;
            return Err(self.err("浮点位宽写法应为 `N-bit float`".to_string(), ti));
        }

        // 处理内置类型
        // 小写：值类型 (integer, float, boolean, string, character)
        // 大写：引用类型 (Integer, Float, Boolean, String, Character)
        // 值类型（小写英文全称）与引用类型（大写英文全称）。
        // 不做缩写别名（int/i32/i64/f32/f64/u8/… 均不再接受）。
        let base_type = match base_type_name.as_str() {
            // 值类型（小写）
            "integer" => Type::Int,
            "float" => Type::Float,
            "boolean" => Type::Bool,
            "string" => Type::String,
            "character" => Type::Char,
            "unit" => Type::Unit,
            "never" => Type::Never,
            "dynamic" | "any" => Type::Dynamic,
            "unsigned" => Type::UnsignedInt(None),
            "signed" => Type::IntSized(None),
            // 引用类型（大写）：包装对应值类型的堆上对象（DESIGN_GOALS §7）。
            "Integer" => Type::Wrapper(Box::new(Type::Int)),
            "Float" => Type::Wrapper(Box::new(Type::Float)),
            "Boolean" => Type::Wrapper(Box::new(Type::Bool)),
            "String" => Type::Wrapper(Box::new(Type::String)),
            "Character" => Type::Wrapper(Box::new(Type::Char)),
            // FFI 类型（保留 C 名称，规范明确）
            "void" => Type::Void,
            "CInt" => Type::CInt,
            "CUInt" => Type::CUInt,
            "CLong" => Type::CLong,
            "CULong" => Type::CULong,
            "CLongLong" => Type::CLongLong,
            "CULongLong" => Type::CULongLong,
            "CFloat" => Type::CFloat,
            "CDouble" => Type::CDouble,
            "CChar" => Type::CChar,
            "CSize" => Type::CSize,
            "CString" => Type::CString,
            // 复合类型构造器
            "Pointer" | "Option" | "Result" | "Array" | "Dictionary" => {
                Type::Generic(base_type_name.clone())
            }
            _ => Type::Generic(base_type_name.clone()),
        };

        // Check for generic arguments
        // <T> - angle bracket syntax for Array<Int>, Option<Int>
        // (T) - tuple-style syntax only for specific types: Pointer(Void)
        let next_is_less = matches!(ti.peek(), Some(&Ok((Token::LessThan, _))));
        if !next_is_less {
            // Check for (T) syntax - only allowed for specific type names
            let next_is_lparen = matches!(ti.peek(), Some(&Ok((Token::LeftParen, _))));
            if next_is_lparen {
                let is_allowed_type = matches!(
                    base_type_name.as_str(),
                    "Pointer" | "ConstPointer" | "Option" | "Result" | "Array"
                );
                if is_allowed_type {
                    // Parse generic arguments in parentheses
                    ti.next();
                    let mut args = Vec::new();
                    loop {
                        args.push(self.parse_type(ti)?);
                        if matches!(ti.peek(), Some(&Ok((Token::RightParen, _)))) {
                            ti.next();
                            break;
                        }
                        if matches!(ti.peek(), Some(&Ok((Token::Comma, _)))) {
                            ti.next();
                        } else {
                            return Err(self.err("期望 , 或 )", ti));
                        }
                    }

                    // Continue with generic type construction
                } else {
                    // Not allowed - just return the base type
                    return Ok(base_type);
                }
            } else {
                // No generic arguments - return base type directly
                return Ok(base_type);
            }
        }

        // Has <T> - parse angle bracket generics
        ti.next();
        let mut type_args = Vec::new();
        loop {
            type_args.push(self.parse_type(ti)?);
            if matches!(ti.peek(), Some(&Ok((Token::GreaterThan, _)))) {
                ti.next();
                break;
            }
            // 处理 >> 在类型参数列表中应拆分为两个 > 的情况
            if matches!(ti.peek(), Some(&Ok((Token::RightShift, _)))) {
                let span = match ti.next() {
                    Some(Ok((Token::RightShift, s))) => s,
                    _ => unreachable!(),
                };
                // 当前级别消耗第一个 >，放回第二个 >
                ti.set_peek(
                    Token::GreaterThan,
                    Span {
                        start: span.start + 1,
                        end: span.end,
                    },
                );
                break;
            }
            if matches!(ti.peek(), Some(&Ok((Token::Comma, _)))) {
                ti.next();
            } else {
                return Err(self.err("期望 , 或 >", ti));
            }
        }

        // 根据类型名决定如何构造结果类型
        match base_type_name.as_str() {
            // 内置泛型类型
            "Array" => {
                if type_args.len() != 1 {
                    return Err(self.err("Array 类型需要一个类型参数", ti));
                }
                Ok(Type::Array(Box::new(type_args.remove(0))))
            }
            "Dictionary" => {
                if type_args.len() != 2 {
                    return Err(self.err("Dictionary 类型需要两个类型参数", ti));
                }
                let val_type = type_args.remove(1);
                let key_type = type_args.remove(0);
                Ok(Type::Dictionary(Box::new(key_type), Box::new(val_type)))
            }
            "Async" => {
                if type_args.len() != 1 {
                    return Err(self.err("Async 类型需要一个类型参数", ti));
                }
                Ok(Type::Async(Box::new(type_args.remove(0))))
            }
            // Pointer(T) 语法支持
            "Pointer" => {
                if type_args.len() != 1 {
                    return Err(self.err("Pointer 类型需要一个类型参数", ti));
                }
                Ok(Type::Pointer(Box::new(type_args.remove(0))))
            }
            // 用户定义的泛型类型
            _ => Ok(Type::TypeConstructor(base_type_name, type_args)),
        }
    }

    fn parse_string(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        let mut parts: Vec<Expression> = Vec::new();

        while let Some(token_result) = ti.next() {
            match token_result {
                Ok((Token::StringQuote, _)) => break,
                Ok((Token::MultilineStringQuote, _)) => break,
                Ok((Token::StringContent(s), _)) => {
                    // Add string literal part
                    let expr = self.mk_expr(ti, ExpressionKind::Literal(Literal::String(s)));
                    parts.push(expr);
                }
                Ok((Token::InterpolateStart, _)) => {
                    // Parse the interpolated expression
                    let expr = self.parse_expression(ti)?;
                    // Expect InterpolateEnd after the expression
                    match ti.next() {
                        Some(Ok((Token::InterpolateEnd, _))) => {}
                        Some(Ok((_t, _))) => {
                            return Err(self.err("期望 }} 结束字符串插值".to_string(), ti));
                        }
                        Some(Err(e)) => return Err(ParseError::LexError(e)),
                        None => return Err(self.err("字符串插值未闭合".to_string(), ti)),
                    }
                    parts.push(expr);
                }
                Ok((t, _)) => {
                    return Err(self.err(format!("期望字符串内容或插值，但得到 {:?}", t), ti))
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        // If no parts, return empty string
        if parts.is_empty() {
            return Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::String(String::new()))));
        }

        // If only one part, return it directly
        if parts.len() == 1 {
            return Ok(parts.remove(0));
        }

        // Desugar to a sequence of Binary(Add) operations: a + b + c + ...
        let mut result = parts.remove(0);
        for part in parts {
            let span = Span::new(result.span.start, part.span.end);
            result = spanned(
                ExpressionKind::Binary(BinaryOp::Add, Box::new(result), Box::new(part)),
                span,
            );
        }

        Ok(result)
    }

    /// 解析原始字符串（反引号包围）
    /// 原始字符串的内容在 lexer 中已经包含在 StringContent 中，且闭合反引号已被消费
    fn parse_raw_string(&self, ti: &mut TokenIterator) -> Result<Expression, ParseError> {
        // 下一个 token 应该是 StringContent，包含原始字符串内容
        let content = match ti.next() {
            Some(Ok((Token::StringContent(s), _))) => s,
            Some(Ok((t, _))) => {
                return Err(self.err(format!("期望原始字符串内容，但得到 {:?}", t), ti))
            }
            Some(Err(e)) => return Err(self.err(e.to_string(), ti)),
            None => return Err(self.err("原始字符串未闭合".to_string(), ti)),
        };
        Ok(self.mk_expr(ti, ExpressionKind::Literal(Literal::String(content))))
    }

    // ── Class and Trait parsing ──

    /// 解析类声明
    /// class Name [extends ParentClass] [implement Trait1, Trait2] { ... }
    fn parse_class(&self, ti: &mut TokenIterator) -> Result<ClassDecl, ParseError> {
        // 解析类修饰符（abstract/final）
        let mut class_modifiers = ClassModifiers::default();

        if matches!(ti.peek(), Some(Ok((Token::Abstract, _)))) {
            ti.next();
            class_modifiers.is_abstract = true;
        }

        if matches!(ti.peek(), Some(Ok((Token::Final, _)))) {
            ti.next();
            class_modifiers.is_final = true;
        }

        let name = match self.expect_token(ti, "类名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望类名，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        // 可选的 extends
        let extends = if matches!(ti.peek(), Some(Ok((Token::Extends, _)))) {
            ti.next();
            match self.expect_token(ti, "父类名")? {
                Token::Ident(n) => Some(n),
                t => return Err(self.err(format!("期望父类名，但得到 {:?}", t), ti)),
            }
        } else {
            None
        };

        // 可选的 implement/implements
        let implements = if matches!(
            ti.peek(),
            Some(Ok((Token::Implement, _))) | Some(Ok((Token::Implements, _)))
        ) {
            ti.next();
            let mut traits = Vec::new();
            loop {
                match self.expect_token(ti, "trait名")? {
                    Token::Ident(n) => traits.push(n),
                    t => return Err(self.err(format!("期望trait名，但得到 {:?}", t), ti)),
                }
                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                } else {
                    break;
                }
            }
            traits
        } else {
            Vec::new()
        };

        // 类体
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let members = self.parse_class_body(ti)?;

        Ok(ClassDecl {
            name,
            type_parameters,
            extends,
            implements,
            members,
            modifiers: class_modifiers,
            span: self.current_span(ti),
        })
    }

    /// 解析类体
    fn parse_class_body(&self, ti: &mut TokenIterator) -> Result<Vec<ClassMember>, ParseError> {
        let mut members = Vec::new();

        while let Some(token_result) = ti.peek() {
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    break;
                }
                Ok(_) => {
                    let member = self.parse_class_member(ti)?;
                    members.push(member);
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        Ok(members)
    }

    /// 解析类成员
    fn parse_class_member(&self, ti: &mut TokenIterator) -> Result<ClassMember, ParseError> {
        // 检查是否是构造函数: new(...)
        if matches!(ti.peek(), Some(Ok((Token::New, _)))) {
            ti.next();
            return self.parse_constructor(ti);
        }

        // 检查是否是方法: [modifiers] function name(...) 或直接 name(...)
        // 先收集修饰符
        let mut modifiers = MethodModifiers::default();

        // 先解析可见性修饰符（public/private/protected/internal 在最前面）
        if matches!(ti.peek(), Some(Ok((Token::Private, _)))) {
            ti.next();
            modifiers.visibility = Visibility::Private;
        } else if matches!(ti.peek(), Some(Ok((Token::Public, _)))) {
            ti.next();
            modifiers.visibility = Visibility::Public;
        } else if matches!(ti.peek(), Some(Ok((Token::Protected, _)))) {
            ti.next();
            modifiers.visibility = Visibility::Protected;
        } else if matches!(ti.peek(), Some(Ok((Token::Internal, _)))) {
            ti.next();
            modifiers.visibility = Visibility::Internal;
        }

        // 检查是否是 let 开头的字段定义（可见性修饰符之后）
        if matches!(ti.peek(), Some(Ok((Token::Let, _)))) {
            ti.next();
            let field = self.parse_field_with_visibility(ti, modifiers.visibility)?;
            return Ok(ClassMember::Field(field));
        }

        // 解析 virtual/override/final/abstract/static 修饰符
        if matches!(ti.peek(), Some(Ok((Token::Virtual, _)))) {
            ti.next();
            modifiers.is_virtual = true;
        }

        if matches!(ti.peek(), Some(Ok((Token::Override, _)))) {
            ti.next();
            modifiers.is_override = true;
        }

        if matches!(ti.peek(), Some(Ok((Token::Final, _)))) {
            ti.next();
            modifiers.is_final = true;
        }

        if matches!(ti.peek(), Some(Ok((Token::Abstract, _)))) {
            ti.next();
            modifiers.is_abstract = true;
        }

        if matches!(ti.peek(), Some(Ok((Token::Static, _)))) {
            ti.next();
            modifiers.is_static = true;
        }

        // 检查是否是 function 关键字开头的方法
        if matches!(ti.peek(), Some(Ok((Token::Function, _)))) {
            ti.next();
            let method = self.parse_function(ti, false, modifiers)?;
            return Ok(ClassMember::Method(method));
        }

        // 检查是否是 new 关键字开头的构造函数（带可见性修饰符）
        if matches!(ti.peek(), Some(Ok((Token::New, _)))) {
            ti.next();
            return self.parse_constructor_with_visibility(ti, modifiers.visibility);
        }

        // 检查是否是 constructor 关键字
        if matches!(ti.peek(), Some(Ok((Token::Constructor, _)))) {
            ti.next();
            return self.parse_constructor_with_visibility(ti, modifiers.visibility);
        }

        // 检查是否是直接的方法定义: name() { }
        // 先获取 identifier，然后检查下一个是否是 (
        if let Some(Ok((Token::Ident(method_name), span))) = ti.peek() {
            let method_name = method_name.clone();
            let start_span = *span;
            ti.next(); // 消费 identifier

            if matches!(ti.peek(), Some(Ok((Token::LeftParen, _)))) {
                // 这是方法定义: name() { }
                let method = self.parse_method_rest(ti, method_name, start_span, modifiers)?;
                return Ok(ClassMember::Method(method));
            }
            // 不是方法，是字段声明（需要冒号）
            // 把 identifier 放回去是不可能的，所以直接解析字段剩余部分
            // 期望 : Type
            match self.expect_token(ti, ":")? {
                Token::Colon => {}
                t => {
                    return Err(self.err(
                        format!("期望字段类型注解 ':' 或方法参数 '('，但得到 {:?}", t),
                        ti,
                    ))
                }
            }
            let type_annot = Some(self.parse_type(ti)?);
            let initializer = if matches!(ti.peek(), Some(Ok((Token::Equals, _)))) {
                ti.next();
                Some(self.parse_expression(ti)?)
            } else {
                None
            };
            return Ok(ClassMember::Field(VariableDecl {
                pattern: Pattern::Variable(method_name),
                type_annot,
                initializer,
                is_mutable: false,
                is_constant: false,
                extern_abi: None,
                visibility: modifiers.visibility,
                span: start_span,
            }));
        }

        // 否则可能是字段声明: [mut] name: Type 或 name: Type = value
        let field = self.parse_field_with_visibility(ti, modifiers.visibility)?;
        Ok(ClassMember::Field(field))
    }

    /// 解析构造函数（不带可见性修饰符）
    /// new(params) { body }
    fn parse_constructor(&self, ti: &mut TokenIterator) -> Result<ClassMember, ParseError> {
        // 解析可见性修饰符
        let visibility = if matches!(ti.peek(), Some(Ok((Token::Private, _)))) {
            ti.next();
            Visibility::Private
        } else if matches!(ti.peek(), Some(Ok((Token::Public, _)))) {
            ti.next();
            Visibility::Public
        } else if matches!(ti.peek(), Some(Ok((Token::Protected, _)))) {
            ti.next();
            Visibility::Protected
        } else {
            Visibility::default()
        };

        self.parse_constructor_with_visibility(ti, visibility)
    }

    /// 解析类方法（方法名已被消费）
    /// name(params) [-> type] { body } 或 name(params) [-> type] = expr
    fn parse_method_rest(
        &self,
        ti: &mut TokenIterator,
        name: String,
        start_span: Span,
        modifiers: MethodModifiers,
    ) -> Result<FunctionDecl, ParseError> {
        // 此时 identifier 已被消费，下一个应该是 (
        match self.expect_token(ti, "(")? {
            Token::LeftParen => {}
            t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
        }

        let parameters = self.parse_param_list(ti)?;

        // 解析返回类型
        let return_type = if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };

        // 解析方法体
        let body = if matches!(ti.peek(), Some(Ok((Token::Equals, _)))) {
            // 单表达式方法: name() = expr
            ti.next();
            let expr = self.parse_expression(ti)?;
            let stmt = self.mk_stmt(ti, StatementKind::Expression(expr));
            Block {
                statements: vec![stmt],
            }
        } else {
            // 块方法: name() { ... }
            match self.expect_token(ti, "{")? {
                Token::LeftBrace => {}
                t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
            }
            self.parse_block(ti)?
        };

        Ok(FunctionDecl {
            name,
            type_parameters: Vec::new(),
            parameters,
            return_type,
            effects: Vec::new(),
            body,
            is_async: false,
            modifiers,
            span: start_span,
        })
    }

    /// 解析构造函数（带已解析的可见性修饰符）
    fn parse_constructor_with_visibility(
        &self,
        ti: &mut TokenIterator,
        visibility: Visibility,
    ) -> Result<ClassMember, ParseError> {
        match self.expect_token(ti, "(")? {
            Token::LeftParen => {}
            t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
        }

        let parameters = self.parse_param_list(ti)?;

        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let body = self.parse_block(ti)?;

        Ok(ClassMember::Constructor(ConstructorDecl {
            parameters,
            body,
            visibility,
        }))
    }

    /// 解析字段声明
    /// name: Type [= value]
    fn parse_field_with_visibility(
        &self,
        ti: &mut TokenIterator,
        visibility: Visibility,
    ) -> Result<VariableDecl, ParseError> {
        let is_mutable = if matches!(ti.peek(), Some(Ok((Token::Mut, _))))
            || matches!(ti.peek(), Some(Ok((Token::Mutable, _))))
        {
            ti.next();
            true
        } else {
            false
        };

        let name = match self.expect_token(ti, "字段名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望字段名，但得到 {:?}", t), ti)),
        };

        let type_annot = if matches!(ti.peek(), Some(Ok((Token::Colon, _)))) {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };

        let initializer = if matches!(ti.peek(), Some(Ok((Token::Equals, _)))) {
            ti.next();
            Some(self.parse_expression(ti)?)
        } else {
            None
        };

        self.eat_semi(ti);

        Ok(VariableDecl {
            pattern: Pattern::Variable(name),
            is_mutable,
            is_constant: false,
            extern_abi: None,
            type_annot,
            initializer,
            visibility,
            span: self.current_span(ti),
        })
    }

    /// 解析 trait 声明
    /// trait Name { [method signatures] }
    fn parse_trait(&self, ti: &mut TokenIterator) -> Result<TraitDecl, ParseError> {
        let name = match self.expect_token(ti, "trait名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望trait名，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        // 可选的 extends (trait 继承)
        let extends: Vec<String> = if matches!(ti.peek(), Some(Ok((Token::Extends, _)))) {
            ti.next();
            let mut traits = Vec::new();
            loop {
                match self.expect_token(ti, "父trait名")? {
                    Token::Ident(n) => traits.push(n),
                    t => return Err(self.err(format!("期望父trait名，但得到 {:?}", t), ti)),
                }
                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                } else {
                    break;
                }
            }
            traits
        } else {
            Vec::new()
        };

        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let mut methods = Vec::new();

        while let Some(token_result) = ti.peek() {
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    break;
                }
                Ok((Token::Function, _)) => {
                    ti.next();
                    let method = self.parse_function(ti, false, MethodModifiers::default())?;
                    methods.push(method);
                }
                Ok((Token::Ident(_), _)) => {
                    // 可能是简写的方法签名: name(params) -> ReturnType;
                    let method = self.parse_trait_method(ti)?;
                    methods.push(method);
                }
                Ok(_) => {
                    return Err(self.err("期望方法声明或 }", ti));
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        Ok(TraitDecl {
            name,
            type_parameters,
            extends,
            methods,
            span: self.current_span(ti),
        })
    }

    /// 解析 trait 实现：implement Trait for Type { ... }
    fn parse_implement(&self, ti: &mut TokenIterator) -> Result<ImplementDecl, ParseError> {
        // 解析 trait 名称
        let trait_name = match self.expect_token(ti, "trait名称")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望trait名称，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        // 必须有 for 关键字
        match self.expect_token(ti, "for 关键字")? {
            Token::For => {}
            t => return Err(self.err(format!("期望关键字 'for'，但得到 {:?}", t), ti)),
        }

        // 解析目标类型
        let target_type = self.parse_type(ti)?;

        // 解析 where 子句（可选）
        let mut where_clause = Vec::new();
        if matches!(ti.peek(), Some(Ok((Token::Where, _)))) {
            ti.next();
            loop {
                // 期望类型参数名
                let _param_name = match ti.peek() {
                    Some(Ok((Token::Ident(name), _))) => {
                        let name = name.clone();
                        ti.next();
                        name
                    }
                    Some(Ok((Token::Colon, _))) => {
                        // 语法错误：缺少类型参数名
                        return Err(self.err("期望类型参数名在 ':' 之前", ti));
                    }
                    _ => break,
                };

                match self.expect_token(ti, ":")? {
                    Token::Colon => {}
                    t => return Err(self.err(format!("期望 ':'，但得到 {:?}", t), ti)),
                }

                // 读取 trait 约束
                match self.expect_token(ti, "trait约束名")? {
                    Token::Ident(trait_name) => {
                        where_clause.push(TypeConstraint {
                            trait_name,
                            span: self.current_span(ti),
                        });
                    }
                    t => return Err(self.err(format!("期望trait约束名，但得到 {:?}", t), ti)),
                }

                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                } else {
                    break;
                }
            }
        }

        // 期望 { 开始方法实现
        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let mut methods = Vec::new();

        while let Some(token_result) = ti.peek() {
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    break;
                }
                Ok((Token::Function, _)) => {
                    ti.next();
                    let method = self.parse_function(ti, false, MethodModifiers::default())?;
                    methods.push(method);
                }
                Ok((Token::Mut, _)) | Ok((Token::Mutable, _)) => {
                    // mutable method
                    ti.next();
                    match ti.peek() {
                        Some(Ok((Token::Function, _))) => {
                            ti.next();
                            let method =
                                self.parse_function(ti, false, MethodModifiers::default())?;
                            methods.push(method);
                        }
                        _ => return Err(self.err("期望 'function' 关键字", ti)),
                    }
                }
                Ok(_) => {
                    return Err(self.err("期望方法声明或 }", ti));
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        Ok(ImplementDecl {
            trait_name,
            target_type,
            type_parameters,
            where_clause,
            methods,
            span: self.current_span(ti),
        })
    }

    /// 解析 trait 方法签名
    /// name(params) -> ReturnType;
    fn parse_trait_method(&self, ti: &mut TokenIterator) -> Result<FunctionDecl, ParseError> {
        let name = match self.expect_token(ti, "方法名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望方法名，但得到 {:?}", t), ti)),
        };

        match self.expect_token(ti, "(")? {
            Token::LeftParen => {}
            t => return Err(self.err(format!("期望 (，但得到 {:?}", t), ti)),
        }

        let parameters = self.parse_param_list(ti)?;

        let return_type = if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
            ti.next();
            Some(self.parse_type(ti)?)
        } else {
            None
        };

        self.eat_semi(ti);

        // trait 方法签名没有方法体，默认为抽象方法
        Ok(FunctionDecl {
            name,
            type_parameters: Vec::new(),
            parameters,
            return_type,
            effects: Vec::new(),
            body: Block { statements: vec![] },
            is_async: false,
            modifiers: MethodModifiers {
                is_abstract: true,
                ..MethodModifiers::default()
            },
            span: self.current_span(ti),
        })
    }

    /// 解析枚举声明
    /// enum Name<T> { Variant1, Variant2(T), Variant3 { field: Type } }
    fn parse_enum(&self, ti: &mut TokenIterator) -> Result<EnumDecl, ParseError> {
        let name = match self.expect_token(ti, "enum名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望enum名，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let mut variants = Vec::new();

        loop {
            let peek_result = ti.peek().cloned();
            match peek_result {
                Some(Ok((Token::RightBrace, _))) => {
                    ti.next();
                    break;
                }
                Some(Ok((Token::Comma, _))) => {
                    ti.next();
                }
                Some(Ok((Token::Ident(name), span))) => {
                    ti.next();
                    let variant = self.parse_enum_variant(ti, name, None, span)?;
                    variants.push(variant);
                }
                Some(Ok(_)) => {
                    return Err(self.err("期望枚举变体或 }", ti));
                }
                Some(Err(e)) => return Err(self.err(e.to_string(), ti)),
                None => break,
            }
        }

        Ok(EnumDecl {
            name,
            type_parameters,
            variants,
            span: self.current_span(ti),
        })
    }

    /// 解析枚举变体
    fn parse_enum_variant(
        &self,
        ti: &mut TokenIterator,
        name: String,
        doc: Option<String>,
        span: Span,
    ) -> Result<EnumVariant, ParseError> {
        let data = match ti.peek() {
            Some(Ok((Token::LeftParen, _))) => {
                // 元组式变体: Some(T, U)
                ti.next();
                let mut types = Vec::new();
                loop {
                    if matches!(ti.peek(), Some(Ok((Token::RightParen, _)))) {
                        ti.next();
                        break;
                    }
                    let ty = self.parse_type(ti)?;
                    types.push(ty);
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                        ti.next();
                    }
                }
                EnumVariantData::Tuple(types)
            }
            Some(Ok((Token::LeftBrace, _))) => {
                // 记录式变体: Point { x: Int, y: Int }
                ti.next();
                let mut fields = Vec::new();
                loop {
                    if matches!(ti.peek(), Some(Ok((Token::RightBrace, _)))) {
                        ti.next();
                        break;
                    }
                    let field_name = match self.expect_token(ti, "字段名")? {
                        Token::Ident(n) => n,
                        t => return Err(self.err(format!("期望字段名，但得到 {:?}", t), ti)),
                    };
                    match self.expect_token(ti, ":")? {
                        Token::Colon => {}
                        t => return Err(self.err(format!("期望 :，但得到 {:?}", t), ti)),
                    }
                    let field_type = self.parse_type(ti)?;
                    fields.push((field_name, field_type));
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                        ti.next();
                    }
                }
                EnumVariantData::Record(fields)
            }
            _ => EnumVariantData::Unit,
        };

        Ok(EnumVariant {
            name,
            data,
            doc,
            span,
        })
    }

    /// 解析记录声明：`record Name { field: Type, ... }`
    fn parse_record(&self, ti: &mut TokenIterator) -> Result<RecordDecl, ParseError> {
        let parse_record_field_name =
            |parser: &Self, ti: &mut TokenIterator| -> Result<String, ParseError> {
                match parser.expect_token(ti, "字段名")? {
                    Token::Ident(name) => Ok(name),
                    Token::Operation => Ok("operation".to_string()),
                    t => Err(parser.err(format!("期望字段名，但得到 {:?}", t), ti)),
                }
            };

        let name = match self.expect_token(ti, "record名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望record名，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        // 解析 where 子句（可选）
        let mut where_clause = Vec::new();
        if matches!(ti.peek(), Some(Ok((Token::Where, _)))) {
            ti.next();
            loop {
                // 期望类型参数名
                let _param_name = match ti.peek() {
                    Some(Ok((Token::Ident(name), _))) => {
                        let name = name.clone();
                        ti.next();
                        name
                    }
                    Some(Ok((Token::Colon, _))) => {
                        return Err(self.err("期望类型参数名在 ':' 之前", ti));
                    }
                    _ => break,
                };

                match self.expect_token(ti, ":")? {
                    Token::Colon => {}
                    t => return Err(self.err(format!("期望 ':'，但得到 {:?}", t), ti)),
                }

                // 读取 trait 约束
                match self.expect_token(ti, "trait约束名")? {
                    Token::Ident(trait_name) => {
                        where_clause.push(TypeConstraint {
                            trait_name,
                            span: self.current_span(ti),
                        });
                    }
                    t => return Err(self.err(format!("期望trait约束名，但得到 {:?}", t), ti)),
                }

                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                } else {
                    break;
                }
            }
        }

        // 解析内存布局属性（可选）
        // TODO: 暂时禁用 layout 属性，因为它与 record 字段解析冲突
        let layout = LayoutAttr::Default;

        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let mut fields = Vec::new();

        while let Some(token_result) = ti.peek() {
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    break;
                }
                Ok((Token::Comma, _)) => {
                    ti.next();
                    continue;
                }
                Ok((Token::Public, _))
                | Ok((Token::Private, _))
                | Ok((Token::Protected, _))
                | Ok((Token::Internal, _)) => {
                    ti.next();
                    let field_name = parse_record_field_name(self, ti)?;
                    match self.expect_token(ti, ":")? {
                        Token::Colon => {}
                        t => return Err(self.err(format!("期望 :，但得到 {:?}", t), ti)),
                    }
                    let field_type = self.parse_type(ti)?;
                    fields.push((field_name, field_type));
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                        ti.next();
                    }
                }
                Ok((Token::Ident(field_name), _)) => {
                    let field_name = field_name.clone();
                    ti.next();
                    match self.expect_token(ti, ":")? {
                        Token::Colon => {}
                        t => return Err(self.err(format!("期望 :，但得到 {:?}", t), ti)),
                    }
                    let field_type = self.parse_type(ti)?;
                    fields.push((field_name, field_type));
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                        ti.next();
                    }
                }
                Ok((Token::Operation, _)) => {
                    let field_name = parse_record_field_name(self, ti)?;
                    match self.expect_token(ti, ":")? {
                        Token::Colon => {}
                        t => return Err(self.err(format!("期望 :，但得到 {:?}", t), ti)),
                    }
                    let field_type = self.parse_type(ti)?;
                    fields.push((field_name, field_type));
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                        ti.next();
                    }
                }
                Ok(_) => {
                    return Err(self.err("期望字段或 }", ti));
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        Ok(RecordDecl {
            name,
            type_parameters,
            fields,
            where_clause,
            layout,
            span: self.current_span(ti),
        })
    }

    /// 解析效果声明：`effect Name<T> { op: Input -> Output, ... }`
    fn parse_effect(&self, ti: &mut TokenIterator) -> Result<EffectDecl, ParseError> {
        let name = match self.expect_token(ti, "effect名")? {
            Token::Ident(n) => n,
            t => return Err(self.err(format!("期望effect名，但得到 {:?}", t), ti)),
        };

        // 解析类型参数 <T, U: Trait>
        let type_parameters = self.parse_type_parameters(ti)?;

        // 解析 where 子句（可选）
        let mut where_clause = Vec::new();
        if matches!(ti.peek(), Some(Ok((Token::Where, _)))) {
            ti.next();
            loop {
                // 期望类型参数名
                let _param_name = match ti.peek() {
                    Some(Ok((Token::Ident(name), _))) => {
                        let name = name.clone();
                        ti.next();
                        name
                    }
                    Some(Ok((Token::Colon, _))) => {
                        return Err(self.err("期望类型参数名在 ':' 之前", ti));
                    }
                    _ => break,
                };

                match self.expect_token(ti, ":")? {
                    Token::Colon => {}
                    t => return Err(self.err(format!("期望 ':'，但得到 {:?}", t), ti)),
                }

                // 读取 trait 约束
                match self.expect_token(ti, "trait约束名")? {
                    Token::Ident(trait_name) => {
                        where_clause.push(TypeConstraint {
                            trait_name,
                            span: self.current_span(ti),
                        });
                    }
                    t => return Err(self.err(format!("期望trait约束名，但得到 {:?}", t), ti)),
                }

                if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                    ti.next();
                } else {
                    break;
                }
            }
        }

        match self.expect_token(ti, "{")? {
            Token::LeftBrace => {}
            t => return Err(self.err(format!("期望 {{，但得到 {:?}", t), ti)),
        }

        let mut operations = Vec::new();

        while let Some(token_result) = ti.peek() {
            match token_result {
                Ok((Token::RightBrace, _)) => {
                    ti.next();
                    break;
                }
                Ok((Token::Comma, _)) => {
                    ti.next();
                    continue;
                }
                Ok((Token::Ident(op_name), _)) => {
                    let op_name = op_name.clone();
                    ti.next();
                    match self.expect_token(ti, ":")? {
                        Token::Colon => {}
                        t => return Err(self.err(format!("期望 :，但得到 {:?}", t), ti)),
                    }
                    // 操作签名: Input -> Output 或 Input 或 -> Output
                    let input = if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                        None
                    } else {
                        Some(self.parse_type(ti)?)
                    };
                    let output = if matches!(ti.peek(), Some(Ok((Token::Arrow, _)))) {
                        ti.next();
                        Some(self.parse_type(ti)?)
                    } else {
                        None
                    };
                    operations.push((op_name, input, output));
                    if matches!(ti.peek(), Some(Ok((Token::Comma, _)))) {
                        ti.next();
                    }
                }
                Ok(_) => {
                    return Err(self.err("期望操作声明或 }", ti));
                }
                Err(e) => return Err(self.err(e.to_string(), ti)),
            }
        }

        Ok(EffectDecl {
            name,
            type_parameters,
            operations,
            where_clause,
            span: self.current_span(ti),
        })
    }
}
