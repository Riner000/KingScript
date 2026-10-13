package com.kingscript;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ThreadLocalRandom;

/** Lệnh nền tảng của ngôn ngữ: thời gian, toán, chuỗi, danh sách. Không phụ thuộc môi trường nào bên ngoài. */
public final class CoreLib {
	private CoreLib() {
	}

	public static void register(Registry r) {
		// ---- thời gian / điều khiển
		r.core("wait|delay|sleep", 1, 1, a -> {
			a.ip().sleep((long) a.num(0));
			return null;
		});
		r.core("wait-tick|wait-ticks", 0, 1, a -> {
			a.ip().sleep((long) (a.num(0, 1) * 50));
			return null;
		});
		r.core("random-wait", 2, 2, a -> {
			a.ip().sleep(randInt((long) a.num(0), (long) a.num(1)));
			return null;
		});
		r.core("auto-delay", 0, 1, a -> {
			a.ip().setAutoDelay((long) a.num(0, 0));
			return null;
		});
		r.core("log|print", 0, -1, a -> {
			a.ip().log(a.joined(0));
			return null;
		});
		r.query("time|now", 0, 0, a -> (double) System.currentTimeMillis());
		r.query("elapsed", 0, 0, a -> (double) a.ip().elapsed());

		// ---- toán
		r.core("random", 0, 2, a -> {
			if (a.size() == 0) {
				return ThreadLocalRandom.current().nextDouble();
			}
			if (a.size() == 1) {
				return (double) randInt(0, (long) a.num(0));
			}
			return (double) randInt((long) a.num(0), (long) a.num(1));
		});
		r.core("choose", 1, -1, a -> {
			if (a.size() == 1 && a.get(0) instanceof List<?> l) {
				if (l.isEmpty()) {
					throw a.error("danh sách rỗng.");
				}
				return l.get(ThreadLocalRandom.current().nextInt(l.size()));
			}
			return a.get(ThreadLocalRandom.current().nextInt(a.size()));
		});
		r.core("round", 1, 1, a -> (double) Math.round(a.num(0)));
		r.core("floor", 1, 1, a -> Math.floor(a.num(0)));
		r.core("ceil", 1, 1, a -> Math.ceil(a.num(0)));
		r.core("abs", 1, 1, a -> Math.abs(a.num(0)));
		r.core("sqrt", 1, 1, a -> Math.sqrt(a.num(0)));
		r.core("min", 2, -1, a -> {
			double m = a.num(0);
			for (int i = 1; i < a.size(); i++) {
				m = Math.min(m, a.num(i));
			}
			return m;
		});
		r.core("max", 2, -1, a -> {
			double m = a.num(0);
			for (int i = 1; i < a.size(); i++) {
				m = Math.max(m, a.num(i));
			}
			return m;
		});

		// ---- chuỗi
		r.core("str", 1, 1, a -> a.str(0));
		r.core("num", 1, 1, a -> a.num(0));
		r.core("upper", 1, 1, a -> a.str(0).toUpperCase());
		r.core("lower", 1, 1, a -> a.str(0).toLowerCase());
		r.core("trim", 1, 1, a -> a.str(0).trim());
		r.core("contains", 2, 2, a -> a.get(0) instanceof List<?> l
			? l.stream().anyMatch(x -> Interpreter.fmt(x).equals(a.str(1)))
			: a.str(0).toLowerCase().contains(a.str(1).toLowerCase()));
		r.core("starts-with", 2, 2, a -> a.str(0).toLowerCase().startsWith(a.str(1).toLowerCase()));
		r.core("ends-with", 2, 2, a -> a.str(0).toLowerCase().endsWith(a.str(1).toLowerCase()));
		r.core("replace", 3, 3, a -> a.str(0).replace(a.str(1), a.str(2)));
		r.core("split", 2, 2, a -> new ArrayList<Object>(List.of((Object[]) a.str(0).split(java.util.regex.Pattern.quote(a.str(1)), -1))));
		r.core("join", 1, 2, a -> {
			StringBuilder sb = new StringBuilder();
			String sep = a.str(1, ", ");
			List<Object> l = a.list(0);
			for (int i = 0; i < l.size(); i++) {
				if (i > 0) {
					sb.append(sep);
				}
				sb.append(Interpreter.fmt(l.get(i)));
			}
			return sb.toString();
		});

		// ---- danh sách
		r.core("len", 1, 1, a -> {
			if (a.get(0) instanceof List<?> l) {
				return (double) l.size();
			}
			return (double) a.str(0).length();
		});
		r.core("push", 2, 2, a -> {
			a.list(0).add(a.get(1));
			return null;
		});
		r.core("pop", 1, 1, a -> {
			List<Object> l = a.list(0);
			if (l.isEmpty()) {
				throw a.error("danh sách rỗng.");
			}
			return l.remove(l.size() - 1);
		});
		r.core("index-of", 2, 2, a -> {
			List<Object> l = a.list(0);
			for (int i = 0; i < l.size(); i++) {
				if (Interpreter.fmt(l.get(i)).equals(a.str(1))) {
					return (double) i;
				}
			}
			return -1.0;
		});
	}

	private static long randInt(long lo, long hi) {
		if (lo > hi) {
			long t = lo;
			lo = hi;
			hi = t;
		}
		return ThreadLocalRandom.current().nextLong(lo, hi + 1);
	}
}
