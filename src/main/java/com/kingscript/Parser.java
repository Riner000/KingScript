package com.kingscript;

import com.kingscript.Lexer.T;
import com.kingscript.Lexer.Token;
import com.kingscript.Node.*;

import java.util.ArrayList;
import java.util.List;

/**
 * Cú pháp KingScript:
 * <pre>
 *   lệnh                    jump
 *   lệnh(đối số, ...)       chat("xin chào")
 *   lệnh đối số, ...        wait 2s        (không cần ngoặc nếu viết trên 1 dòng)
 *   let x = 5 / x += 1 / x++
 *   if ... { } else if ... { } else { }
 *   repeat 5 { } | repeat 5 as i { } | loop { } | while ... { } | for i in 1..10 { }
 *   func tên(a, b) { ... return x }
 *   wait-until điều_kiện [, timeout]
 * </pre>
 */
public final class Parser {
	private final List<Token> toks;
	private int p;

	private Parser(List<Token> toks) {
		this.toks = toks;
	}

	public static Block parse(String src) {
		Parser ps = new Parser(Lexer.lex(src));
		List<Stmt> body = new ArrayList<>();
		ps.skipSeps();
		while (ps.peek().type() != T.EOF) {
			body.add(ps.statement());
			ps.endOfStatement();
		}
		return new Block(body, 1);
	}

	private static Expr parseInterp(String src, int line) {
		Parser ps = new Parser(new Lexer(src, line).lexForParser());
		Expr e = ps.expr();
		ps.skipSeps();
		if (ps.peek().type() != T.EOF) {
			throw new KingException(line, "Biểu thức {" + src + "} trong chuỗi không hợp lệ.");
		}
		return e;
	}

	// ------------------------------------------------------------ tiện ích token

	private Token peek() {
		return toks.get(p);
	}

	private Token next() {
		return toks.get(p++);
	}

	private boolean isOp(String o) {
		return peek().is(o);
	}

	private boolean eatOp(String o) {
		if (isOp(o)) {
			p++;
			return true;
		}
		return false;
	}

	private void expectOp(String o) {
		if (!eatOp(o)) {
			throw err("Thiếu '" + o + "', đang gặp " + describe(peek()) + ".");
		}
	}

	private KingException err(String msg) {
		return new KingException(peek().line(), msg);
	}

	private static String describe(Token t) {
		return switch (t.type()) {
			case NL -> "cuối dòng";
			case EOF -> "hết file";
			case STR -> "chuỗi \"" + t.text() + "\"";
			default -> "'" + t.text() + "'";
		};
	}

	private void skipSeps() {
		while (peek().type() == T.NL || isOp(";")) {
			p++;
		}
	}

	private void skipNewlines() {
		while (peek().type() == T.NL) {
			p++;
		}
	}

	private void endOfStatement() {
		Token t = peek();
		if (t.type() == T.NL || t.is(";") || t.is("}") || t.type() == T.EOF) {
			skipSeps();
			return;
		}
		throw err("Mong đợi xuống dòng hoặc ';' sau câu lệnh, đang gặp " + describe(t) + ".");
	}

	/** Có còn đối số trên dòng này không (cho cú pháp không ngoặc). */
	private boolean atArgsEnd() {
		Token t = peek();
		return t.type() == T.NL || t.type() == T.EOF || t.is(";") || t.is("}");
	}

	// ------------------------------------------------------------ câu lệnh

	private Block block() {
		skipNewlines();
		int line = peek().line();
		expectOp("{");
		List<Stmt> body = new ArrayList<>();
		skipSeps();
		while (!isOp("}")) {
			if (peek().type() == T.EOF) {
				throw new KingException(line, "Khối '{' ở dòng " + line + " chưa được đóng bằng '}'.");
			}
			body.add(statement());
			endOfStatement();
		}
		expectOp("}");
		return new Block(body, line);
	}

	private String name(String what) {
		Token t = next();
		if (t.type() != T.IDENT) {
			p--;
			throw err("Cần " + what + ", đang gặp " + describe(t) + ".");
		}
		return t.text();
	}

	private Stmt statement() {
		Token t = peek();
		int line = t.line();
		if (t.type() != T.IDENT) {
			throw err("Câu lệnh không hợp lệ: " + describe(t) + ".");
		}
		switch (t.text()) {
			case "let", "var" -> {
				p++;
				String n = name("tên biến");
				Expr v = new Lit(null, line);
				if (eatOp("=")) {
					v = expr();
				}
				return new Let(n, v, line);
			}
			case "if" -> {
				return ifStmt();
			}
			case "repeat" -> {
				p++;
				Expr count = expr();
				if (peek().isWord("times") || peek().isWord("lần")) {
					p++;
				}
				String var = null;
				if (peek().isWord("as")) {
					p++;
					var = name("tên biến đếm");
				}
				return new Repeat(count, var, block(), line);
			}
			case "loop", "forever" -> {
				p++;
				return new Loop(block(), line);
			}
			case "while" -> {
				p++;
				Expr c = expr();
				return new While(c, block(), line);
			}
			case "for" -> {
				p++;
				String v = name("tên biến");
				if (!peek().isWord("in")) {
					throw err("Thiếu 'in' trong vòng for (for i in 1..10 { ... }).");
				}
				p++;
				Expr it = expr();
				return new For(v, it, block(), line);
			}
			case "break" -> {
				p++;
				return new Break(line);
			}
			case "continue" -> {
				p++;
				return new Continue(line);
			}
			case "stop" -> {
				p++;
				return new Stop(line);
			}
			case "return" -> {
				p++;
				return new Return(atArgsEnd() ? null : expr(), line);
			}
			case "func", "fn" -> {
				p++;
				String n = name("tên hàm");
				List<String> params = new ArrayList<>();
				expectOp("(");
				while (!isOp(")")) {
					params.add(name("tên tham số"));
					if (!eatOp(",")) {
						break;
					}
				}
				expectOp(")");
				return new FuncDef(n, params, block(), line);
			}
			case "start", "end" -> {
				if (toks.get(p + 1).is("{")) {
					p++;
					return new Hook(t.text(), block(), line);
				}
			}
			case "wait-until" -> {
				p++;
				Expr c = expr();
				Expr to = eatOp(",") ? expr() : null;
				return new WaitUntil(c, to, line);
			}
			default -> {
			}
		}
		// gán: x = ..., x += ..., x++
		Token after = toks.get(p + 1);
		if (after.type() == T.OP) {
			switch (after.text()) {
				case "=" -> {
					p += 2;
					return new Assign(t.text(), "=", expr(), line);
				}
				case "+=", "-=", "*=", "/=" -> {
					p += 2;
					return new Assign(t.text(), after.text().substring(0, 1), expr(), line);
				}
				case "++", "--" -> {
					p += 2;
					return new Assign(t.text(), after.text().substring(0, 1), new Lit(1.0, line), line);
				}
				default -> {
				}
			}
		}
		return new ExprStmt(commandCall(), line);
	}

	private Stmt ifStmt() {
		int line = next().line();
		Expr cond = expr();
		Block then = block();
		int save = p;
		skipNewlines();
		Stmt other = null;
		if (peek().isWord("else")) {
			p++;
			skipNewlines();
			other = peek().isWord("if") ? ifStmt() : block();
		} else {
			p = save;
		}
		return new If(cond, then, other, line);
	}

	/** lệnh | lệnh(args) | lệnh arg, arg */
	private Call commandCall() {
		Token t = next();
		List<Expr> args = new ArrayList<>();
		if (isOp("(")) {
			p++;
			skipNewlines();
			while (!isOp(")")) {
				args.add(expr());
				skipNewlines();
				if (!eatOp(",")) {
					break;
				}
				skipNewlines();
			}
			expectOp(")");
		} else if (!atArgsEnd()) {
			do {
				args.add(expr());
			} while (eatOp(","));
		}
		return new Call(t.text(), args, t.line());
	}

	// ------------------------------------------------------------ biểu thức

	public Expr expr() {
		return or();
	}

	private Expr or() {
		Expr l = and();
		while (isOp("||") || peek().isWord("or")) {
			int line = next().line();
			l = new Binary("||", l, and(), line);
		}
		return l;
	}

	private Expr and() {
		Expr l = equality();
		while (isOp("&&") || peek().isWord("and")) {
			int line = next().line();
			l = new Binary("&&", l, equality(), line);
		}
		return l;
	}

	private Expr equality() {
		Expr l = comparison();
		while (isOp("==") || isOp("!=")) {
			Token o = next();
			l = new Binary(o.text(), l, comparison(), o.line());
		}
		return l;
	}

	private Expr comparison() {
		Expr l = range();
		while (isOp("<") || isOp(">") || isOp("<=") || isOp(">=")) {
			Token o = next();
			l = new Binary(o.text(), l, range(), o.line());
		}
		return l;
	}

	private Expr range() {
		Expr l = additive();
		if (isOp("..")) {
			int line = next().line();
			return new Range(l, additive(), line);
		}
		return l;
	}

	private Expr additive() {
		Expr l = term();
		while (isOp("+") || isOp("-")) {
			Token o = next();
			l = new Binary(o.text(), l, term(), o.line());
		}
		return l;
	}

	private Expr term() {
		Expr l = unary();
		while (isOp("*") || isOp("/") || isOp("%")) {
			Token o = next();
			l = new Binary(o.text(), l, unary(), o.line());
		}
		return l;
	}

	private Expr unary() {
		if (isOp("-") || isOp("!") || peek().isWord("not")) {
			Token o = next();
			return new Unary(o.text().equals("-") ? "-" : "!", unary(), o.line());
		}
		return postfix();
	}

	private Expr postfix() {
		Expr e = primary();
		while (isOp("[")) {
			int line = next().line();
			Expr idx = expr();
			expectOp("]");
			e = new Index(e, idx, line);
		}
		return e;
	}

	private Expr primary() {
		Token t = next();
		switch (t.type()) {
			case NUM -> {
				return new Lit(t.num(), t.line());
			}
			case STR -> {
				return stringExpr(t);
			}
			case IDENT -> {
				switch (t.text()) {
					case "true" -> {
						return new Lit(Boolean.TRUE, t.line());
					}
					case "false" -> {
						return new Lit(Boolean.FALSE, t.line());
					}
					case "null" -> {
						return new Lit(null, t.line());
					}
					default -> {
					}
				}
				if (isOp("(")) {
					p++;
					List<Expr> args = new ArrayList<>();
					skipNewlines();
					while (!isOp(")")) {
						args.add(expr());
						skipNewlines();
						if (!eatOp(",")) {
							break;
						}
						skipNewlines();
					}
					expectOp(")");
					return new Call(t.text(), args, t.line());
				}
				return new Var(t.text(), t.line());
			}
			case OP -> {
				if (t.is("(")) {
					skipNewlines();
					Expr e = expr();
					skipNewlines();
					expectOp(")");
					return e;
				}
				if (t.is("[")) {
					List<Expr> items = new ArrayList<>();
					skipNewlines();
					while (!isOp("]")) {
						items.add(expr());
						skipNewlines();
						if (!eatOp(",")) {
							break;
						}
						skipNewlines();
					}
					expectOp("]");
					return new ListLit(items, t.line());
				}
			}
			default -> {
			}
		}
		p--;
		throw err("Biểu thức không hợp lệ, đang gặp " + describe(t) + ".");
	}

	/** Tách "xin chào {tên}" thành các phần chữ và biểu thức. */
	private static Expr stringExpr(Token t) {
		String s = t.text();
		List<Object> parts = new ArrayList<>();
		StringBuilder cur = new StringBuilder();
		int i = 0;
		while (i < s.length()) {
			char c = s.charAt(i);
			if (c == '{') {
				int depth = 1;
				int j = i + 1;
				while (j < s.length() && depth > 0) {
					if (s.charAt(j) == '{') {
						depth++;
					} else if (s.charAt(j) == '}') {
						depth--;
					}
					j++;
				}
				if (depth != 0) {
					throw new KingException(t.line(), "Thiếu '}' trong chuỗi \"" + s.replace(Lexer.ESC_BRACE, '{') + "\" (muốn in dấu { thì viết \\{).");
				}
				if (cur.length() > 0) {
					parts.add(cur.toString());
					cur.setLength(0);
				}
				parts.add(parseInterp(s.substring(i + 1, j - 1), t.line()));
				i = j;
			} else {
				cur.append(c == Lexer.ESC_BRACE ? '{' : c);
				i++;
			}
		}
		if (parts.isEmpty()) {
			return new Lit(cur.toString(), t.line());
		}
		if (cur.length() > 0) {
			parts.add(cur.toString());
		}
		return new Str(parts, t.line());
	}
}
