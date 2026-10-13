package com.kingscript;

public class KingException extends RuntimeException {
	public final int line;

	public KingException(int line, String message) {
		super(line > 0 ? "Dòng " + line + ": " + message : message);
		this.line = line;
	}
}
