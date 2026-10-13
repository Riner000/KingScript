package com.kingscript;

import com.kingscript.Node.*;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import java.util.function.Supplier;

/** Trình thông dịch KingScript (duyệt cây cú pháp). Chạy trên thread riêng, không phải thread game. */
public final class Interpreter {
	private static final int MAX_DEPTH = 200;

	private static final class Scope {
		private Map<String, Object> vars;
		final Scope parent;
		final boolean funcRoot;

		Scope(Scope parent, boolean funcRoot) {
			this.parent = parent;
			this.funcRoot = funcRoot;
		}

		void put(String n, Object v) {
			if (vars == null) {
				vars = new HashMap<>(4);
			}
			vars.put(n, v);
		}

		Object get(String n) {
			return vars == null ? null : vars.get(n);
		}

		Scope find(String n) {
			for (Scope s = this; s != null; s = s.parent) {
				if (s.vars != null && s.vars.containsKey(n)) {
					return s;
				}
			}
			return null;
		}

		Scope root() {
			Scope s = this;
			while (!s.funcRoot && s.parent != null) {
				s = s.parent;
			}
			return s;
		}
	}

	private static final class BreakEx extends RuntimeException {
		BreakEx() {
			super(null, null, false, false);
		}
	}

	private static final class ContinueEx extends RuntimeException {
		ContinueEx() {
			super(null, null, false, false);
		}
	}

	private static final class ReturnEx extends RuntimeException {
		final Object value;

		ReturnEx(Object v) {
			super(null, null, false, false);
			this.value = v;
		}
	}

	private static final BreakEx BREAK = new BreakEx();
	private static final ContinueEx CONTINUE = new ContinueEx();

	private final Registry reg;
	private final Map<String, FuncDef> funcs = new HashMap<>();
	private final Scope globals = new Scope(null, true);
	private Consumer<String> logger = s -> {
	};
	private long autoDelay;
	private int depth;
	private final List<Supplier<String>> guards = new ArrayList<>();
	private boolean guardsOn = true;
	private long lastGuard;
	private final long startTime = System.currentTimeMillis();

	public Interpreter(Registry reg) {
		this.reg = reg;
	}

	public void setLogger(Consumer<String> l) {
		this.logger = l;
	}

	public void log(String s) {
		logger.accept(s);
	}

	public void setAutoDelay(long ms) {
		autoDelay = Math.max(0, ms);
	}

	public long elapsed() {
		return System.currentTimeMillis() - startTime;
	}

	/** Thêm một "người canh": trả về lý do dừng (khác null) thì script dừng ngay. Kiểm tra mỗi ~100ms. */
	public void addGuard(Supplier<String> g) {
		guards.add(g);
	}

	public void sleep(long ms) {
		long end = System.currentTimeMillis() + ms;
		try {
			while (true) {
				checkStop();
				long left = end - System.currentTimeMillis();
				if (left <= 0) {
					return;
				}
				Thread.sleep(Math.min(left, 50));
			}
		} catch (InterruptedException e) {
			Thread.currentThread().interrupt();
			throw new ScriptStopped();
		}
	}

	private void checkStop() {
		if (Thread.currentThread().isInterrupted()) {
			throw new ScriptStopped();
		}
		if (guardsOn && !guards.isEmpty()) {
			long now = System.currentTimeMillis();
			if (now - lastGuard >= 100) {
				lastGuard = now;
				for (Supplier<String> g : guards) {
					String why = g.get();
					if (why != null) {
						throw new ScriptStopped(why);
					}
				}
			}
		}
	}

	// ------------------------------------------------------------ chạy

	/** Kiểm tra trước khi chạy: lệnh có tồn tại không, đúng số đối số không. Ném KingException nếu sai. */
	public void check(Block program) {
		collectFuncs(program);
		checkStmt(program);
	}

	/** Chạy chương trình: các khối start, rồi thân script, và luôn chạy các khối end + dọn dẹp (nhả phím). */
	public void run(Block program) {
		collectFuncs(program);
		List<Hook> starts = new ArrayList<>();
		List<Hook> ends = new ArrayList<>();
		for (Stmt s : program.body()) {
			if (s instanceof Hook h) {
				(h.kind().equals("start") ? starts : ends).add(h);
			}
		}
		RuntimeException pending = null;
		try {
			for (Hook h : starts) {
				execBlock(h.body(), globals);
			}
			execBlockIn(program, globals);
		} catch (ReturnEx | BreakEx | ContinueEx ignored) {
			// return/break rơi ra ngoài cùng: coi như kết thúc
		} catch (RuntimeException e) {
			pending = e;
		}
		guardsOn = false;
		boolean wasInterrupted = Thread.interrupted();
		try {
			for (Hook h : ends) {
				execBlock(h.body(), globals);
			}
		} catch (ReturnEx | BreakEx | ContinueEx ignored) {
			// bỏ qua
		} catch (RuntimeException e) {
			if (pending == null) {
				pending = e;
			}
		} finally {
			reg.runCleanups();
			if (wasInterrupted) {
				Thread.currentThread().interrupt();
			}
		}
		if (pending != null) {
			throw pending;
		}
	}

	/** Gom mọi func (kể cả khai báo lồng trong khối khác) để gọi được từ bất kỳ đâu, trước hay sau chỗ khai báo. */
	private void collectFuncs(Stmt s) {
		switch (s) {
			case FuncDef f -> {
				funcs.put(f.name(), f);
				collectFuncs(f.body());
			}
			case Block b -> b.body().forEach(this::collectFuncs);
			case If i -> {
				collectFuncs(i.then());
				if (i.otherwise() != null) {
					collectFuncs(i.otherwise());
				}
			}
			case Repeat r -> collectFuncs(r.body());
			case Loop l -> collectFuncs(l.body());
			case While w -> collectFuncs(w.body());
			case For f -> collectFuncs(f.body());
			case Hook h -> collectFuncs(h.body());
			default -> {
			}
		}
	}

	// ------------------------------------------------------------ kiểm tra tĩnh

	private void checkStmt(Stmt s) {
		switch (s) {
			case Block b -> b.body().forEach(this::checkStmt);
			case Let l -> checkExpr(l.value());
			case Assign a -> checkExpr(a.value());
			case If i -> {
				checkExpr(i.cond());
				checkStmt(i.then());
				if (i.otherwise() != null) {
					checkStmt(i.otherwise());
				}
			}
			case Repeat r -> {
				checkExpr(r.count());
				checkStmt(r.body());
			}
			case Loop l -> checkStmt(l.body());
			case While w -> {
				checkExpr(w.cond());
				checkStmt(w.body());
			}
			case For f -> {
				checkExpr(f.iter());
				checkStmt(f.body());
			}
			case Return r -> {
				if (r.value() != null) {
					checkExpr(r.value());
				}
			}
			case FuncDef f -> checkStmt(f.body());
			case ExprStmt e -> checkExpr(e.call());
			case WaitUntil w -> {
				checkExpr(w.cond());
				if (w.timeout() != null) {
					checkExpr(w.timeout());
				}
			}
			case Break b -> {
			}
			case Continue c -> {
			}
			case Stop st -> {
			}
			case Hook h -> checkStmt(h.body());
		}
	}

	private void checkExpr(Expr e) {
		switch (e) {
			case Call c -> {
				c.args().forEach(this::checkExpr);
				FuncDef f = funcs.get(c.name());
				if (f != null) {
					if (f.params().size() != c.args().size()) {
						throw new KingException(c.line(), "Hàm " + c.name() + " cần " + f.params().size()
							+ " đối số, bạn truyền " + c.args().size() + ".");
					}
					return;
				}
				Registry.Cmd cmd = reg.get(c.name());
				if (cmd == null) {
					String hint = reg.suggest(c.name(), funcs.keySet());
					throw new KingException(c.line(), "Lệnh \"" + c.name() + "\" không tồn tại."
						+ (hint != null ? " Ý bạn là \"" + hint + "\"?" : ""));
				}
				checkArity(cmd, c.args().size(), c.line());
			}
			case Str s -> s.parts().forEach(p -> {
				if (p instanceof Expr x) {
					checkExpr(x);
				}
			});
			case ListLit l -> l.items().forEach(this::checkExpr);
			case Index i -> {
				checkExpr(i.target());
				checkExpr(i.index());
			}
			case Unary u -> checkExpr(u.e());
			case Binary b -> {
				checkExpr(b.l());
				checkExpr(b.r());
			}
			case Range r -> {
				checkExpr(r.from());
				checkExpr(r.to());
			}
			case Lit l -> {
			}
			case Var v -> {
			}
		}
	}

	private static void checkArity(Registry.Cmd cmd, int n, int line) {
		if (n < cmd.min() || (cmd.max() >= 0 && n > cmd.max())) {
			String need = cmd.max() < 0 ? "ít nhất " + cmd.min()
				: cmd.min() == cmd.max() ? String.valueOf(cmd.min()) : cmd.min() + " đến " + cmd.max();
			throw new KingException(line, "Lệnh " + cmd.name() + " cần " + need + " đối số, bạn truyền " + n + ".");
		}
	}

	// ------------------------------------------------------------ thực thi

	private void execBlockIn(Block b, Scope scope) {
		for (Stmt s : b.body()) {
			exec(s, scope);
		}
	}

	private void execBlock(Block b, Scope parent) {
		execBlockIn(b, new Scope(parent, false));
	}

	private void exec(Stmt s, Scope sc) {
		checkStop();
		switch (s) {
			case Block b -> execBlock(b, sc);
			case Let l -> sc.put(l.name(), eval(l.value(), sc));
			case Assign a -> assign(a, sc);
			case If i -> {
				if (truthy(eval(i.cond(), sc))) {
					execBlock(i.then(), sc);
				} else if (i.otherwise() != null) {
					exec(i.otherwise(), sc);
				}
			}
			case Repeat r -> {
				Object c = eval(r.count(), sc);
				if (!(c instanceof Double d)) {
					throw new KingException(r.line(), "repeat cần một con số, nhận được " + fmt(c) + ".");
				}
				long n = Math.round(d);
				for (long k = 0; k < n; k++) {
					Scope loop = new Scope(sc, false);
					if (r.var() != null) {
						loop.put(r.var(), (double) (k + 1));
					}
					if (iterate(r.body(), loop)) {
						break;
					}
				}
			}
			case Loop l -> {
				while (true) {
					long t0 = System.nanoTime();
					if (iterate(l.body(), new Scope(sc, false))) {
						break;
					}
					yieldIfFast(t0);
				}
			}
			case While w -> {
				while (truthy(eval(w.cond(), sc))) {
					long t0 = System.nanoTime();
					if (iterate(w.body(), new Scope(sc, false))) {
						break;
					}
					yieldIfFast(t0);
				}
			}
			case For f -> execFor(f, sc);
			case Break b -> throw BREAK;
			case Continue c -> throw CONTINUE;
			case Return r -> throw new ReturnEx(r.value() == null ? null : eval(r.value(), sc));
			case Stop st -> throw new ScriptStopped();
			case FuncDef f -> funcs.put(f.name(), f);
			case ExprStmt e -> eval(e.call(), sc);
			case WaitUntil w -> waitUntil(w, sc);
			case Hook h -> {
				// chạy riêng ở run()
			}
		}
	}

	/** Chạy 1 vòng lặp; trả true nếu gặp break. */
	private boolean iterate(Block body, Scope scope) {
		try {
			execBlockIn(body, scope);
		} catch (BreakEx e) {
			return true;
		} catch (ContinueEx ignored) {
			// sang vòng sau
		}
		return false;
	}

	/** Vòng lặp vô hạn mà không có lệnh chờ sẽ ăn hết CPU: nhường 1ms nếu vòng chạy quá nhanh. */
	private void yieldIfFast(long t0) {
		if (System.nanoTime() - t0 < 1_000_000L) {
			sleep(1);
		}
	}

	private void execFor(For f, Scope sc) {
		if (f.iter() instanceof Range r) {
			double a = num(eval(r.from(), sc), r.line());
			double b = num(eval(r.to(), sc), r.line());
			long from = Math.round(a);
			long to = Math.round(b);
			long step = from <= to ? 1 : -1;
			for (long k = from; step > 0 ? k <= to : k >= to; k += step) {
				Scope loop = new Scope(sc, false);
				loop.put(f.var(), (double) k);
				if (iterate(f.body(), loop)) {
					break;
				}
			}
			return;
		}
		Object it = eval(f.iter(), sc);
		List<Object> items;
		if (it instanceof List<?> l) {
			items = new ArrayList<>(l);
		} else if (it instanceof String str) {
			items = new ArrayList<>();
			str.codePoints().forEach(cp -> items.add(new String(Character.toChars(cp))));
		} else {
			throw new KingException(f.line(), "for cần danh sách, khoảng (1..10) hoặc chuỗi, nhận được " + fmt(it) + ".");
		}
		for (Object o : items) {
			Scope loop = new Scope(sc, false);
			loop.put(f.var(), o);
			if (iterate(f.body(), loop)) {
				break;
			}
		}
	}

	private void waitUntil(WaitUntil w, Scope sc) {
		long limit = w.timeout() == null ? Long.MAX_VALUE
			: System.currentTimeMillis() + (long) num(eval(w.timeout(), sc), w.line());
		boolean ok = false;
		while (true) {
			if (truthy(eval(w.cond(), sc))) {
				ok = true;
				break;
			}
			if (System.currentTimeMillis() >= limit) {
				break;
			}
			sleep(50);
		}
		globals.put("timed_out", !ok);
	}

	private void assign(Assign a, Scope sc) {
		Object val = eval(a.value(), sc);
		Scope where = sc.find(a.name());
		if (!a.op().equals("=")) {
			if (where == null) {
				throw new KingException(a.line(), "Biến \"" + a.name() + "\" chưa được khai báo, không thể dùng " + a.op() + "=.");
			}
			val = binary(a.op(), where.get(a.name()), val, a.line());
		}
		(where != null ? where : sc.root()).put(a.name(), val);
	}

	// ------------------------------------------------------------ biểu thức

	private Object eval(Expr e, Scope sc) {
		return switch (e) {
			case Lit l -> l.value();
			case Str s -> {
				StringBuilder sb = new StringBuilder();
				for (Object p : s.parts()) {
					sb.append(p instanceof Expr x ? fmt(eval(x, sc)) : (String) p);
				}
				yield sb.toString();
			}
			case Var v -> {
				Scope where = sc.find(v.name());
				if (where != null) {
					yield where.get(v.name());
				}
				Registry.Cmd c = reg.get(v.name());
				if (c != null && c.query() && c.min() == 0) {
					yield call(v.name(), List.of(), v.line());
				}
				yield v.name(); // từ khóa trần: move(forward, 1s)
			}
			case ListLit l -> {
				List<Object> out = new ArrayList<>();
				for (Expr x : l.items()) {
					out.add(eval(x, sc));
				}
				yield out;
			}
			case Index i -> index(eval(i.target(), sc), eval(i.index(), sc), i.line());
			case Call c -> {
				List<Object> args = new ArrayList<>(c.args().size());
				for (Expr x : c.args()) {
					args.add(eval(x, sc));
				}
				yield call(c.name(), args, c.line());
			}
			case Unary u -> {
				Object v = eval(u.e(), sc);
				yield u.op().equals("-") ? (Object) (-num(v, u.line())) : (Object) !truthy(v);
			}
			case Binary b -> {
				if (b.op().equals("&&")) {
					Object l = eval(b.l(), sc);
					yield truthy(l) ? eval(b.r(), sc) : l;
				}
				if (b.op().equals("||")) {
					Object l = eval(b.l(), sc);
					yield truthy(l) ? l : eval(b.r(), sc);
				}
				yield binary(b.op(), eval(b.l(), sc), eval(b.r(), sc), b.line());
			}
			case Range r -> {
				long from = Math.round(num(eval(r.from(), sc), r.line()));
				long to = Math.round(num(eval(r.to(), sc), r.line()));
				if (Math.abs(to - from) > 100_000) {
					throw new KingException(r.line(), "Khoảng quá lớn (tối đa 100000 phần tử).");
				}
				List<Object> out = new ArrayList<>();
				long step = from <= to ? 1 : -1;
				for (long k = from; step > 0 ? k <= to : k >= to; k += step) {
					out.add((double) k);
				}
				yield out;
			}
		};
	}

	private Object index(Object t, Object i, int line) {
		int k = (int) Math.round(num(i, line));
		if (t instanceof List<?> l) {
			if (k < 0) {
				k += l.size();
			}
			if (k < 0 || k >= l.size()) {
				throw new KingException(line, "Chỉ số " + k + " nằm ngoài danh sách (có " + l.size() + " phần tử, đếm từ 0).");
			}
			return l.get(k);
		}
		if (t instanceof String s) {
			if (k < 0) {
				k += s.length();
			}
			if (k < 0 || k >= s.length()) {
				throw new KingException(line, "Chỉ số " + k + " nằm ngoài chuỗi.");
			}
			return String.valueOf(s.charAt(k));
		}
		throw new KingException(line, "Chỉ dùng [] được với danh sách hoặc chuỗi.");
	}

	private Object binary(String op, Object l, Object r, int line) {
		switch (op) {
			case "==":
				return eq(l, r);
			case "!=":
				return !eq(l, r);
			case "+":
				if (l instanceof List<?> a && r instanceof List<?> b) {
					List<Object> out = new ArrayList<>(a);
					out.addAll(b);
					return out;
				}
				if (l instanceof String || r instanceof String || l instanceof List || r instanceof List) {
					return fmt(l) + fmt(r);
				}
				return num(l, line) + num(r, line);
			case "-":
				return num(l, line) - num(r, line);
			case "*":
				return num(l, line) * num(r, line);
			case "/": {
				double d = num(r, line);
				if (d == 0) {
					throw new KingException(line, "Chia cho 0.");
				}
				return num(l, line) / d;
			}
			case "%": {
				double d = num(r, line);
				if (d == 0) {
					throw new KingException(line, "Chia lấy dư cho 0.");
				}
				return num(l, line) % d;
			}
			case "<", ">", "<=", ">=": {
				int c;
				if (l instanceof String a && r instanceof String b) {
					c = a.compareTo(b);
				} else {
					c = Double.compare(num(l, line), num(r, line));
				}
				return switch (op) {
					case "<" -> c < 0;
					case ">" -> c > 0;
					case "<=" -> c <= 0;
					default -> c >= 0;
				};
			}
			default:
				throw new KingException(line, "Toán tử không hỗ trợ: " + op);
		}
	}

	private static boolean eq(Object a, Object b) {
		if (a instanceof Double x && b instanceof Double y) {
			return x.doubleValue() == y.doubleValue();
		}
		if (a instanceof Double x && b instanceof String s) {
			return numEq(x, s);
		}
		if (a instanceof String s && b instanceof Double y) {
			return numEq(y, s);
		}
		return a == null ? b == null : a.equals(b);
	}

	private static boolean numEq(double d, String s) {
		try {
			return Double.parseDouble(s.trim()) == d;
		} catch (NumberFormatException e) {
			return false;
		}
	}

	private static double num(Object o, int line) {
		if (o instanceof Double d) {
			return d;
		}
		if (o instanceof String s) {
			try {
				return Double.parseDouble(s.trim());
			} catch (NumberFormatException ignored) {
				// báo lỗi bên dưới
			}
		}
		throw new KingException(line, "Cần một con số, nhưng nhận được " + (o == null ? "null" : "\"" + fmt(o) + "\"") + ".");
	}

	public static boolean truthy(Object o) {
		if (o == null) {
			return false;
		}
		if (o instanceof Boolean b) {
			return b;
		}
		if (o instanceof Double d) {
			return d != 0;
		}
		if (o instanceof String s) {
			return !s.isEmpty();
		}
		if (o instanceof List<?> l) {
			return !l.isEmpty();
		}
		return true;
	}

	public static String fmt(Object o) {
		if (o == null) {
			return "null";
		}
		if (o instanceof Double d) {
			if (d == Math.rint(d) && Math.abs(d) < 1e15) {
				return String.valueOf((long) d.doubleValue());
			}
			String s = String.format(java.util.Locale.ROOT, "%.4f", d);
			s = s.replaceAll("0+$", "");
			return s.endsWith(".") ? s.substring(0, s.length() - 1) : s;
		}
		if (o instanceof List<?> l) {
			StringBuilder sb = new StringBuilder("[");
			for (int i = 0; i < l.size(); i++) {
				if (i > 0) {
					sb.append(", ");
				}
				Object x = l.get(i);
				sb.append(x instanceof String s ? "\"" + s + "\"" : fmt(x));
			}
			return sb.append(']').toString();
		}
		return String.valueOf(o);
	}

	// ------------------------------------------------------------ gọi lệnh / hàm

	private Object call(String name, List<Object> args, int line) {
		checkStop();
		FuncDef f = funcs.get(name);
		if (f != null) {
			return callUser(f, args, line);
		}
		Registry.Cmd cmd = reg.get(name);
		if (cmd == null) {
			throw new KingException(line, "Lệnh \"" + name + "\" không tồn tại.");
		}
		checkArity(cmd, args.size(), line);
		Object result;
		try {
			result = cmd.fn().run(new Args(args, this, line, name));
		} catch (KingException | ScriptStopped e) {
			throw e;
		} catch (InterruptedException e) {
			Thread.currentThread().interrupt();
			throw new ScriptStopped();
		} catch (Exception e) {
			throw new KingException(line, name + ": " + (e.getMessage() != null ? e.getMessage() : e.toString()));
		}
		if (cmd.action() && autoDelay > 0) {
			sleep(autoDelay);
		}
		if (result instanceof Number n && !(result instanceof Double)) {
			return n.doubleValue();
		}
		return result;
	}

	private Object callUser(FuncDef f, List<Object> args, int line) {
		if (f.params().size() != args.size()) {
			throw new KingException(line, "Hàm " + f.name() + " cần " + f.params().size() + " đối số, bạn truyền " + args.size() + ".");
		}
		if (depth >= MAX_DEPTH) {
			throw new KingException(line, "Đệ quy quá sâu (hơn " + MAX_DEPTH + " lớp) trong hàm " + f.name() + ".");
		}
		Scope sc = new Scope(globals, true);
		for (int i = 0; i < args.size(); i++) {
			sc.put(f.params().get(i), args.get(i));
		}
		depth++;
		try {
			execBlockIn(f.body(), sc);
			return null;
		} catch (ReturnEx r) {
			return r.value;
		} finally {
			depth--;
		}
	}
}
