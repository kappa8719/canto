const std = @import("std");

pub fn main() !void {
    const expression = Expr{
        .binary = Expr.Binary{
            .left = &Expr{
                .unary = Expr.Unary{
                    .operator = Token{
                        .token_type = TokenType.Minus,
                        .lexeme = "-",
                        .line = 1,
                    },
                    .right = &Expr{
                        .literal = Expr.Literal{
                            .signed_integer = 123,
                        },
                    },
                },
            },
            .operator = Token{
                .token_type = TokenType.Star,
                .lexeme = "*",
                .line = 0,
            },
            .right = &Expr{
                .grouping = Expr.Grouping{
                    .expression = &Expr{
                        .literal = Expr.Literal{
                            .float = 45.67,
                        },
                    },
                },
            },
        },
    };

    printAst(&expression);

    return;
    // var args = std.process.args();
    // _ = args.next();
    // const path = if (args.next()) |path| path else {
    //     std.debug.print("usage: canto [path]\n", .{});
    //     return;
    // };
    //
    // try executeFile(path, std.heap.page_allocator);
}

fn executeFile(path: []const u8, allocator: std.mem.Allocator) !void {
    const content = std.fs.cwd().readFileAlloc(allocator, path, 1024 * 1024) catch |err| {
        std.debug.print("failed to read file: {}\n", .{err});
        return;
    };
    defer allocator.free(content);

    try execute(content, allocator);
}

const TokenType = enum {
    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
    Comma,
    Dot,
    Minus,
    Plus,
    Slash,
    Star,
    Colon,

    Bang, // !
    BangEqual, // !=
    Equal, // =
    EqualEqual, // =
    Greater, // >
    GreaterEqual, // >=
    Less, // <
    LessEqual, // <=
    Hook, // ?
    Arrow, // ->
    And, // &&
    Or, // ||

    Identifier,
    LiteralString,
    LiteralInt,
    LiteralFloat,
    LiteralTrue,
    LiteralFalse,

    Let,
    Mut,
    Struct,
    Pub,
    Fn,
    Return,
    If,
    Else,
    Loop,
    Continue,
    Break,

    // Do I?
    I8,
    I16,
    I32,
    I64,
    U8,
    U16,
    U32,
    U64,
    F32,
    F64,
    Bool,
    Char,

    EOF,
};

const Token = struct { token_type: TokenType, lexeme: []const u8, line: u32, literal: ?TokenLiteral = null };
const TokenLiteral = union(enum) {
    string: []const u8,
    integer: []const u8, // stores raw literal
    float: []const u8, // stores raw literal
};

const Lexer = struct {
    const keywords = std.StaticStringMap(TokenType).initComptime(.{
        .{ "true", TokenType.LiteralTrue },
        .{ "false", TokenType.LiteralFalse },

        .{ "let", TokenType.Let },
        .{ "mut", TokenType.Mut },
        .{ "struct", TokenType.Struct },
        .{ "pub", TokenType.Pub },
        .{ "fn", TokenType.Fn },
        .{ "return", TokenType.Return },
        .{ "if", TokenType.If },
        .{ "else", TokenType.Else },
        .{ "loop", TokenType.Loop },
        .{ "continue", TokenType.Continue },
        .{ "break", TokenType.Break },

        .{ "i8", TokenType.I8 },
        .{ "i16", TokenType.I16 },
        .{ "i32", TokenType.I32 },
        .{ "i64", TokenType.I64 },
        .{ "u8", TokenType.U8 },
        .{ "u16", TokenType.U16 },
        .{ "u32", TokenType.U32 },
        .{ "u64", TokenType.U64 },
        .{ "f32", TokenType.F32 },
        .{ "f64", TokenType.F64 },
        .{ "bool", TokenType.Bool },
        .{ "char", TokenType.Char },
    });

    source: []const u8,
    tokens: std.ArrayList(Token),
    start: u32,
    current: u32,
    line: u32,

    fn end(self: *Lexer) bool {
        return self.current >= self.source.len;
    }

    fn advance(self: *Lexer) u8 {
        const c = self.source[self.current];
        self.current += 1;
        return c;
    }

    fn advanceIfMatch(self: *Lexer, expected: u8) bool {
        if (self.end()) return false;
        if (self.source[self.current] != expected) return false;

        self.current += 1;
        return true;
    }

    fn peek(self: *Lexer) u8 {
        if (self.end()) return 0;
        return self.source[self.current];
    }

    fn peekNext(self: *Lexer) u8 {
        if (self.current + 1 >= self.source.len) return 0;
        return self.source[self.current + 1];
    }

    fn parse(self: *Lexer, allocator: std.mem.Allocator) !void {
        while (!self.end()) {
            self.start = self.current;
            try self.parseToken(allocator);
        }

        self.appendToken(allocator, TokenType.EOF);
    }

    fn parseToken(self: *Lexer, allocator: std.mem.Allocator) !void {
        const c = self.advance();
        try switch (c) {
            '(' => self.appendToken(allocator, TokenType.LeftParen),
            ')' => self.appendToken(allocator, TokenType.RightParen),
            '{' => self.appendToken(allocator, TokenType.LeftBrace),
            '}' => self.appendToken(allocator, TokenType.RightBrace),
            ',' => self.appendToken(allocator, TokenType.Comma),
            '.' => self.appendToken(allocator, TokenType.Dot),
            '-' => self.appendToken(allocator, if (self.advanceIfMatch('>')) TokenType.Arrow else TokenType.Minus),
            '+' => self.appendToken(allocator, TokenType.Plus),
            '*' => self.appendToken(allocator, TokenType.Star),
            ':' => self.appendToken(allocator, TokenType.Colon),

            '!' => self.appendToken(allocator, if (self.advanceIfMatch('=')) TokenType.BangEqual else TokenType.Bang),
            '=' => self.appendToken(allocator, if (self.advanceIfMatch('=')) TokenType.EqualEqual else TokenType.Equal),
            '>' => self.appendToken(allocator, if (self.advanceIfMatch('=')) TokenType.GreaterEqual else TokenType.Greater),
            '<' => self.appendToken(allocator, if (self.advanceIfMatch('=')) TokenType.LessEqual else TokenType.Less),

            '/' => {
                if (self.advanceIfMatch('/')) {
                    while (self.peek() != '\n' and self.peek() != 0) self.current += 1;
                } else {
                    try self.appendToken(allocator, TokenType.Slash);
                }
            },

            ' ', '\r', '\t' => {},
            '\n' => {
                self.line += 1;
            },

            '"' => self.parseString(allocator),
            '0'...'9' => self.parseNumber(allocator),
            'a'...'z', 'A'...'Z', '_' => self.parseIdentifier(allocator),

            else => {
                std.log.err("unknown token at line {d}: {c}", .{ self.line, c });
            },
        };
    }

    fn parseString(self: *Lexer, allocator: std.mem.Allocator) !void {
        while (!self.end() and self.peek() != '"') {
            if (self.peek() == '\n') self.line += 1;
            self.current += 1;
        }

        if (self.end()) {
            std.log.err("unterminated string at line {d}", .{self.line});
            return;
        }

        self.current += 1;

        try self.appendTokenLiteral(allocator, TokenType.LiteralString, TokenLiteral{ .string = self.source[self.start + 1 .. self.current - 1] });
    }

    fn parseNumber(self: *Lexer, allocator: std.mem.Allocator) !void {
        while (isDigit(self.peek())) {
            self.current += 1;
        }

        if (self.peek() == '.' and isDigit(self.peekNext())) {
            self.current += 1;

            while (isDigit(self.peek())) self.current += 1;

            return self.appendTokenLiteral(allocator, TokenType.LiteralFloat, TokenLiteral{
                .float = self.source[self.start..self.current],
            });
        }

        return self.appendTokenLiteral(allocator, TokenType.LiteralInt, TokenLiteral{
            .integer = self.source[self.start..self.current],
        });
    }

    fn parseIdentifier(self: *Lexer, allocator: std.mem.Allocator) !void {
        while (isAlphaNumeric(self.peek())) self.current += 1;

        const text = self.source[self.start..self.current];
        const ty = keywords.get(text) orelse TokenType.Identifier;

        try self.appendToken(allocator, ty);
    }

    fn appendToken(self: *Lexer, allocator: std.mem.Allocator, ty: TokenType) !void {
        try self.appendTokenLiteral(allocator, ty, null);
    }

    fn appendTokenLiteral(self: *Lexer, allocator: std.mem.Allocator, ty: TokenType, literal: ?TokenLiteral) !void {
        const text = self.source[self.start..self.current];
        try self.tokens.append(allocator, Token{
            .token_type = ty,
            .lexeme = text,
            .line = self.line,
            .literal = literal,
        });
    }
};

const Expr = union(enum) {
    binary: Binary,
    grouping: Grouping,
    literal: Literal,
    unary: Unary,

    const Binary = struct {
        left: *const Expr,
        operator: Token,
        right: *const Expr,
    };

    const Grouping = struct { expression: *const Expr };

    const Literal = union(enum) {
        string: []const u8,
        unsigned_integer: u64,
        signed_integer: i64,
        float: f64,
        boolean: bool,
    };

    const Unary = struct { operator: Token, right: *const Expr };
};

const Parser = struct {
    tokens: []Token,
    current: u32 = 0,
    allocator: std.mem.Allocator,

    fn end(self: *Parser) bool {
        return self.peek() == TokenType.EOF;
    }

    fn advance(self: *Parser) ?Token {
        if (!self.end()) self.current += 1;
        self.tokens[self.current - 1];
    }

    fn peek(self: *Parser) ?Token {
        return self.tokens[self.current];
    }

    fn advanceIf(self: *Parser, ty: TokenType) bool {
        if (self.matchesCurrent(ty)) {
            _ = self.advance();
            return true;
        }

        return false;
    }

    fn advanceIfAnyOf(self: *Parser, types: []const TokenType) bool {
        for (types) |ty| {
            if (self.matchesCurrent(ty)) {
                _ = self.advance();
                return true;
            }
        }

        return false;
    }

    fn matchesCurrent(self: *Parser, ty: TokenType) bool {
        return !self.end() and self.peek() == ty;
    }

    fn parseExpression(self: *Parser) !Expr {
        return self.parseEquality();
    }

    fn parseEquality(self: *Parser) !Expr {
        var expr = try self.parseComparison();

        while (self.advanceIfAnyOf(&.{ TokenType.BangEqual, TokenType.EqualEqual })) {
            const operator = self.tokens[self.current - 1];
            const left = try self.allocator.create(Expr);
            const right = try self.allocator.create(Expr);

            left.* = expr;
            right.* = self.parseComparison();

            expr = Expr{
                .binary = Expr.Binary{
                    .left = left,
                    .operator = operator,
                    .right = right,
                },
            };
        }
    }

    fn parseComparison(self: *Parser) !Expr {
        var expr = try self.parseTerm();

        while (self.advanceIfAnyOf(&.{ TokenType.Greater, TokenType.GreaterEqual, TokenType.Less, TokenType.LessEqual })) {
            const operator = self.tokens[self.current - 1];
            const left = try self.allocator.create(Expr);
            const right = try self.allocator.create(Expr);

            left.* = expr;
            right.* = self.parseTerm();

            expr = Expr{
                .binary = Expr.Binary{
                    .left = left,
                    .operator = operator,
                    .right = right,
                },
            };
        }
    }

    fn parseTerm(self: *Parser) !Expr {
        var expr = try self.parseFactor();

        while (self.advanceIfAnyOf(&.{ TokenType.Minus, TokenType.Plus })) {
            const operator = self.tokens[self.current - 1];
            const left = try self.allocator.create(Expr);
            const right = try self.allocator.create(Expr);

            left.* = expr;
            right.* = self.parseFactor();

            expr = Expr{
                .binary = Expr.Binary{
                    .left = left,
                    .operator = operator,
                    .right = right,
                },
            };
        }
    }

    fn parseFactor(self: *Parser) !Expr {
        var expr = try self.parseUnary();

        while (self.advanceIfAnyOf(&.{ TokenType.Slash, TokenType.Star })) {
            const operator = self.tokens[self.current - 1];
            const left = try self.allocator.create(Expr);
            const right = try self.allocator.create(Expr);

            left.* = expr;
            right.* = self.parseUnary();

            expr = Expr{
                .binary = Expr.Binary{
                    .left = left,
                    .operator = operator,
                    .right = right,
                },
            };
        }
    }

    fn parseUnary(self: *Parser) !Expr {
        if (self.advanceIfAnyOf(&.{ TokenType.Bang, TokenType.Minus })) {
            const operator = self.tokens[self.current - 1];
            const right = try self.allocator.create(Expr);

            right.* = self.parseUnary();

            return Expr{
                .unary = Expr.Unary{
                    .operator = operator,
                    .right = right,
                },
            };
        }

        return self.parsePrimary();
    }

    fn parsePrimary(self: *Parser) !Expr {
        _ = self;

        return error.Unimplemented;
    }
};

fn printAst(root: *const Expr) void {
    switch (root.*) {
        .binary => |binary| {
            std.debug.print("({s}", .{binary.operator.lexeme});
            printAst(binary.left);
            printAst(binary.right);
            std.debug.print(")", .{});
        },
        .grouping => |grouping| {
            std.debug.print("(group ", .{});
            printAst(grouping.expression);
            std.debug.print(")", .{});
        },
        .literal => |literal| {
            switch (literal) {
                .string => |s| std.debug.print("{s}", .{s}),
                .boolean => |b| std.debug.print("{}", .{b}),
                .unsigned_integer => |i| std.debug.print("{}", .{i}),
                .signed_integer => |i| std.debug.print("{}", .{i}),
                .float => |f| std.debug.print("{}", .{f}),
            }
        },
        .unary => |unary| {
            std.debug.print("({s}", .{unary.operator.lexeme});
            printAst(unary.right);
            std.debug.print(")", .{});
        },
    }
}

fn execute(content: []const u8, allocator: std.mem.Allocator) !void {
    var scanner = Lexer{
        .source = content,
        .tokens = .empty,
        .start = 0,
        .current = 0,
        .line = 0,
    };
    try scanner.parse(allocator);

    for (scanner.tokens.items) |token| {
        std.debug.print("{}\n", .{token.token_type});
    }
}

fn isDigit(value: u8) bool {
    return '0' <= value and value <= '9';
}

fn inAlphabetic(value: u8) bool {
    return switch (value) {
        'a'...'z', 'A'...'Z', '_' => true,
        else => false,
    };
}

fn isAlphaNumeric(value: u8) bool {
    return isDigit(value) or inAlphabetic(value);
}
