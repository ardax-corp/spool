//! What the formatter keeps of each construct, and where it adds
//! parentheses.

use chumsky::span::SimpleSpan;
use coil_fmt::format_source;
use coil_fmt::layout::format_program;
use parser::ast::{Expression, Output};

#[test]
fn format_round_trips_derive_and_quote() {
    let src = "derive D(TypeDecl t) -> Items attrs(h) {\n    return quote items { impl X for ${t.name} {} };\n}\n";
    let out = format_source(src).expect("format");
    assert_eq!(out, src);
}

#[test]
fn format_keeps_method_attributes_before_pub() {
    let src = "impl C {\n    #[twice]\n    pub fn get() -> int {\n        return 1;\n    }\n}\n";
    assert_eq!(format_source(src).expect("format"), src);
}

/// Synthetic trees (built-in derives) have no `Group`: the formatter must
/// add the parentheses precedence needs.
#[test]
fn format_parenthesizes_by_precedence() {
    let sp = SimpleSpan::from(0..1);
    let id = |n: &'static str| -> Output<'static> { (sp, Box::new(Expression::Identifier(n))) };
    let node = |e: Expression<'static>| -> Output<'static> { (sp, Box::new(e)) };
    let not_eq = node(Expression::LogicalNot(node(Expression::Eq(id("a"), id("b")))));
    let or_in_and = node(Expression::And(id("p"), node(Expression::Or(id("q"), id("r")))));
    let sub_right = node(Expression::Sub(id("a"), node(Expression::Sub(id("b"), id("c")))));
    let mul_of_add = node(Expression::Mul(node(Expression::Add(id("a"), id("b"))), id("c")));
    let out = |e: &Output<'_>| format_program(e.1.as_ref());
    assert_eq!(out(&not_eq).trim(), "!(a == b)");
    assert_eq!(out(&or_in_and).trim(), "p && (q || r)");
    assert_eq!(out(&sub_right).trim(), "a - (b - c)");
    assert_eq!(out(&mul_of_add).trim(), "(a + b) * c");
}

#[test]
fn format_round_trips_fn_macro_and_call() {
    let src = "macro twice(Expr e) -> Code {\n    return quote expr { ${e} * 2 };\n}\n\nfn main() {\n    let x = twice!(1 + 2, [a, b]);\n    log!();\n}\n";
    let out = format_source(src).expect("format");
    assert_eq!(out, src);
}

#[test]
fn format_puts_each_contract_on_its_own_line() {
    let src = "fn isqrt(int n) -> int requires n >= 0 ensures result * result <= n, \"too big\" { return 0; }\n";
    let want = "fn isqrt(int n) -> int\n    requires n >= 0\n    ensures result * result <= n, \"too big\"\n{\n    return 0;\n}\n";
    assert_eq!(format_source(src).expect("format"), want);
    assert_eq!(format_source(want).expect("format"), want);
    let methods = "impl Ring {\n    fn push(int x)\n        requires x > 0\n    {\n        return;\n    }\n}\n";
    assert_eq!(format_source(methods).expect("format"), methods);
}

#[test]
fn format_round_trips_declarations() {
    let src = "pure fn add(int a, int b) -> int {\n    return a + b;\n}\n\n\
               fn load(string p) -> int uses {read, write} {\n    return 1;\n}\n\n\
               trait Shape {\n    pure fn area() -> int {}\n    fn draw() uses {write} {}\n}\n";
    assert_eq!(format_source(src).expect("format"), src);
}

#[test]
fn fn_types_format_round_trip() {
    let src = "type F = fn(int, string) -> int;\n\nfn apply(fn(int x) -> int f, (int -> int) -> int g) -> int {\n    return f(1);\n}\n";
    let out = format_source(src).expect("format");
    assert_eq!(out, src);
    assert_eq!(format_source(&out).expect("reformat"), out);
}

#[test]
fn nullary_fn_types_format_round_trip() {
    let src = "type T = fn() -> int;\n\nfn at(fn() -> int f, fn(fn() -> int g) -> int run) -> fn() -> int {\n    return f;\n}\n";
    let out = format_source(src).expect("format");
    assert_eq!(out, src);
    assert_eq!(format_source(&out).expect("reformat"), out);
}

/// Contract and effect words as names, and the clauses of loops and classes.
#[test]
fn clauses_and_their_words_as_names_round_trip() {
    for src in [
        "fn requires(int ensures) -> int {\n    let result = ensures;\n    return result;\n}\n",
        "fn uses(int pure) -> int {\n    let uses = pure;\n    return uses;\n}\n",
        "fn f(int n) {\n    let i = 0;\n    while i < n\n        invariant i <= n, \"bounded\"\n        decreases n - i\n    {\n        i = i + 1;\n    }\n    for x in xs\n        invariant i >= 0\n    {\n        i = i + x;\n    }\n    while i > 0 {\n        i = i - 1;\n    }\n}\n",
        "class Account\n    invariant self.balance >= 0, \"no overdraft\"\n{\n    balance: int,\n}\n",
        "class P {\n    x: int,\n}\n",
    ] {
        assert_eq!(format_source(src).expect("format"), src);
    }
}

/// `coil fmt` drops only parentheses the parser does not need.
#[test]
fn formatting_keeps_arithmetic_grouping() {
    for case in [
        "a / (b * c)",
        "a - (b - c)",
        "a % (b * c)",
        "(a ** b) ** c",
        "a ** (b * c)",
        "(a * b) ** c",
        "-(a ** b)",
        "a << (b | c)",
        "a & (b | c)",
        "a ^ (b | c)",
        "(a ^ b) & c",
        "a << (b << c)",
        "a == (b == c)",
        "a && (b || c)",
    ] {
        let src = format!("fn main() {{\n    let x = {case};\n}}\n");
        assert_eq!(format_source(&src).expect("formats"), src);
    }
}
