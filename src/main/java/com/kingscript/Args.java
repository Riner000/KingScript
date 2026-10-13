package com.kingscript;

import java.util.List;

/** Đối số của một lệnh, kèm các hàm lấy giá trị có kiểm tra kiểu và báo lỗi theo dòng. */
public final class Args {
	private final List<Object> v;
	private final Interpreter ip;
	private final int line;
	private final String cmd;

	Args(List<Object> v, Interpreter ip, int line, String cmd) {
		this.v = v;
		this.ip = ip;
		this.line = line;
		this.cmd = cmd;
	}

	public Interpreter ip() {
		return ip;
	}

	public int size() {
		return v.size();
	}

	public boolean has(int i) {
		return i < v.size();
	}

	public Object get(int i) {
		return v.get(i);
	}

	public KingException error(String msg) {
		return new KingException(line, cmd + ": " + msg);
	}

	public double num(int i) {
		Object o = v.get(i);
		if (o instanceof Double d) {
			return d;
		}
		if (o instanceof String s) {
			try {
				return Double.parseDouble(s.trim());
			} catch (NumberFormatException ignored) {
				// rơi xuống báo lỗi bên dưới
			}
		}
		throw error("đối số " + (i + 1) + " phải là số, nhưng nhận được " + Interpreter.fmt(o) + ".");
	}

	public double num(int i, double def) {
		return has(i) ? num(i) : def;
	}

	public int integer(int i) {
		return (int) Math.round(num(i));
	}

	public int integer(int i, int def) {
		return has(i) ? integer(i) : def;
	}

	public String str(int i) {
		return Interpreter.fmt(v.get(i));
	}

	public String str(int i, String def) {
		return has(i) ? str(i) : def;
	}

	public boolean bool(int i, boolean def) {
		return has(i) ? Interpreter.truthy(v.get(i)) : def;
	}

	@SuppressWarnings("unchecked")
	public List<Object> list(int i) {
		if (v.get(i) instanceof List<?> l) {
			return (List<Object>) l;
		}
		throw error("đối số " + (i + 1) + " phải là danh sách.");
	}

	/** Nối các đối số từ vị trí {@code from} thành một chuỗi, cách nhau 1 dấu cách. */
	public String joined(int from) {
		StringBuilder sb = new StringBuilder();
		for (int i = from; i < v.size(); i++) {
			if (i > from) {
				sb.append(' ');
			}
			sb.append(Interpreter.fmt(v.get(i)));
		}
		return sb.toString();
	}
}
