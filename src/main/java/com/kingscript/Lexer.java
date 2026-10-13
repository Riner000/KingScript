package com.kingscript;

import java.util.ArrayList;
import java.util.List;

/**
 * Tách script thành token. Điểm đặc biệt: tên lệnh được phép chứa dấu gạch nối (tap-item, open-door),
 * dấu '-' chỉ nằm trong tên khi liền sau nó là một chữ cái. Vì vậy phép trừ giữa hai biến cần có dấu cách: {@code a - b}.
 * Số có thể kèm đơn vị thời gian: 500ms, 2s, 1m, 3t (tick = 50ms).
 */
public final class Lexer {
	public enum T { NUM, STR, IDENT, OP, NL, EOF }

	public record Token(T type, String text, double num, int line, boolean durationUnit) {
		boolean is(String op) {
			return type == T.OP && text.equals(op);
		}

		boolean isWord(String w) {
			return type == T.IDENT && text.equals(w);
		}
	}

	/** Ký tự thay cho "\{" trong chuỗi để parser không hiểu nhầm là nội suy. */
	static final char ESC_BRACE = '\u0001';

	private final String s;
	private int i;
	private int line;
	private int depth;
	private final List<Token> out = new ArrayList<>();

	public Lexer(String src, int startLine) {
		this.s = src;
		this.line = startLine;
	}

	public static List<Token> lex(String src) {
		return new Lexer(src, 1).run();
	}

	public List<Token> lexForParser() {
		return run();
	}

	private void add(T t, String text, double n, boolean unit) {
		out.add(new Token(t, text, n, line, unit));
	}

	private List<Token> run() {
		while (i < s.length()) {
			char c = s.charAt(i);
			if (c == '\n') {
				if (depth == 0 && !out.isEmpty() && out.get(out.size() - 1).type() != T.NL) {
					add(T.NL, "\n", 0, false);
				}
				line++;
				i++;
			} else if (c == ' ' || c == '\t' || c == '\r' || c == '\uFEFF' || c == '\u00A0') {
				i++;
			} else if (c == '#' || (c == '/' && peek(1) == '/')) {
				while (i < s.length() && s.charAt(i) != '\n') {
					i++;
				}
			} else if (c == '/' && peek(1) == '*') {
				int startLine = line;
				i += 2;
				while (i < s.length() && !(s.charAt(i) == '*' && peek(1) == '/')) {
					if (s.charAt(i) == '\n') {
						line++;
					}
					i++;
				}
				if (i >= s.length()) {
					throw new KingException(startLine, "Chú thích /* ... */ chưa được đóng.");
				}
				i += 2;
			} else if (c == '"' || c == '\'') {
				string(c);
			} else if (Character.isDigit(c)) {
				number();
			} else if (Character.isLetter(c) || c == '_') {
				ident();
			} else {
				op();
			}
		}
		add(T.NL, "\n", 0, false);
		add(T.EOF, "", 0, false);
		return out;
	}

	private char peek(int k) {
		return i + k < s.length() ? s.charAt(i + k) : '\0';
	}

	private void string(char q) {
		int startLine = line;
		i++;
		StringBuilder sb = new StringBuilder();
		while (true) {
			if (i >= s.length() || s.charAt(i) == '\n') {
				throw new KingException(startLine, "Chuỗi chưa được đóng dấu " + q + ".");
			}
			char c = s.charAt(i);
			if (c == q) {
				i++;
				break;
			}
			if (c == '\\' && i + 1 < s.length()) {
				char n = s.charAt(i + 1);
				i += 2;
				switch (n) {
					case 'n' -> sb.append('\n');
					case 't' -> sb.append('\t');
					case '{' -> sb.append(ESC_BRACE);
					default -> sb.append(n);
				}
				continue;
			}
			sb.append(c);
			i++;
		}
		out.add(new Token(T.STR, sb.toString(), 0, startLine, false));
	}

	private void number() {
		int st = i;
		while (Character.isDigit(peek(0))) {
			i++;
		}
		if (peek(0) == '.' && Character.isDigit(peek(1))) {
			i++;
			while (Character.isDigit(peek(0))) {
				i++;
			}
		}
		double v = Double.parseDouble(s.substring(st, i));
		int us = i;
		while (Character.isLetter(peek(0))) {
			i++;
		}
		String unit = s.substring(us, i);
		switch (unit) {
			case "" -> add(T.NUM, s.substring(st, i), v, false);
			case "ms" -> add(T.NUM, s.substring(st, i), v, true);
			case "s" -> add(T.NUM, s.substring(st, i), v * 1000, true);
			case "m" -> add(T.NUM, s.substring(st, i), v * 60000, true);
			case "t" -> add(T.NUM, s.substring(st, i), v * 50, true);
			default -> throw new KingException(line, "Đơn vị \"" + unit + "\" không hợp lệ (dùng ms, s, m hoặc t).");
		}
	}

	private void ident() {
		int st = i;
		while (true) {
			char c = peek(0);
			if (Character.isLetterOrDigit(c) || c == '_') {
				i++;
			} else if (c == '-' && Character.isLetter(peek(1))) {
				i++;
			} else {
				break;
			}
		}
		add(T.IDENT, s.substring(st, i), 0, false);
	}

	private static final String[] OPS2 = {"..", "==", "!=", "<=", ">=", "&&", "||", "+=", "-=", "*=", "/=", "++", "--"};

	private void op() {
		for (String o : OPS2) {
			if (s.startsWith(o, i)) {
				add(T.OP, o, 0, false);
				i += 2;
				return;
			}
		}
		char c = s.charAt(i);
		if ("+-*/%<>=!(),;[]{}".indexOf(c) < 0) {
			throw new KingException(line, "Ký tự lạ: '" + c + "'");
		}
		if (c == '(' || c == '[') {
			depth++;
		} else if ((c == ')' || c == ']') && depth > 0) {
			depth--;
		}
		add(T.OP, String.valueOf(c), 0, false);
		i++;
	}
}
