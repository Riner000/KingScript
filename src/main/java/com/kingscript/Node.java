package com.kingscript;

import java.util.List;

/** Cây cú pháp (AST). */
public final class Node {
	private Node() {
	}

	public sealed interface Expr permits Lit, Str, Var, ListLit, Index, Call, Unary, Binary, Range {
		int line();
	}

	public record Lit(Object value, int line) implements Expr {
	}

	/** Chuỗi có nội suy: mỗi phần là String hoặc Expr. */
	public record Str(List<Object> parts, int line) implements Expr {
	}

	public record Var(String name, int line) implements Expr {
	}

	public record ListLit(List<Expr> items, int line) implements Expr {
	}

	public record Index(Expr target, Expr index, int line) implements Expr {
	}

	public record Call(String name, List<Expr> args, int line) implements Expr {
	}

	public record Unary(String op, Expr e, int line) implements Expr {
	}

	public record Binary(String op, Expr l, Expr r, int line) implements Expr {
	}

	public record Range(Expr from, Expr to, int line) implements Expr {
	}

	public sealed interface Stmt permits Block, Let, Assign, If, Repeat, Loop, While, For, Break, Continue, Return,
		Stop, FuncDef, ExprStmt, WaitUntil, Hook {
		int line();
	}

	public record Block(List<Stmt> body, int line) implements Stmt {
	}

	/** let x = e (khai báo ở scope hiện tại). */
	public record Let(String name, Expr value, int line) implements Stmt {
	}

	/** x = e, x += e ... ; op là "=", "+", "-", "*", "/". */
	public record Assign(String name, String op, Expr value, int line) implements Stmt {
	}

	public record If(Expr cond, Block then, Stmt otherwise, int line) implements Stmt {
	}

	public record Repeat(Expr count, String var, Block body, int line) implements Stmt {
	}

	public record Loop(Block body, int line) implements Stmt {
	}

	public record While(Expr cond, Block body, int line) implements Stmt {
	}

	public record For(String var, Expr iter, Block body, int line) implements Stmt {
	}

	public record Break(int line) implements Stmt {
	}

	public record Continue(int line) implements Stmt {
	}

	public record Return(Expr value, int line) implements Stmt {
	}

	public record Stop(int line) implements Stmt {
	}

	public record FuncDef(String name, List<String> params, Block body, int line) implements Stmt {
	}

	public record ExprStmt(Call call, int line) implements Stmt {
	}

	public record WaitUntil(Expr cond, Expr timeout, int line) implements Stmt {
	}

	/** start { ... } chạy trước script, end { ... } luôn chạy khi script kết thúc (xong, dừng hoặc lỗi). */
	public record Hook(String kind, Block body, int line) implements Stmt {
	}
}
