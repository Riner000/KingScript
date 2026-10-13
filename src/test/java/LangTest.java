import com.kingscript.*;
import java.util.*;

public class LangTest {
	static List<String> out = new ArrayList<>();
	static int fails;

	static List<String> run(String src) {
		out.clear();
		Registry r = new Registry();
		CoreLib.register(r);
		r.action("chat", 1, -1, a -> { out.add("chat:" + a.joined(0)); return null; });
		r.action("hop", 0, 0, a -> { out.add("hop"); return null; });
		r.action("tap-item", 1, 2, a -> { out.add("tap:" + a.integer(0)); return null; });
		r.action("move", 1, 2, a -> { out.add("move:" + a.str(0) + ":" + a.integer(1, 0)); return null; });
		r.query("energy", 0, 0, a -> 20);
		r.core("guard-test", 0, 0, a -> { long t0 = System.currentTimeMillis(); a.ip().addGuard(() -> System.currentTimeMillis() - t0 > 150 ? "guard hit" : null); return null; });
		Interpreter ip = new Interpreter(r);
		ip.setLogger(s -> out.add("log:" + s));
		Node.Block p = Parser.parse(src);
		ip.check(p);
		try { ip.run(p); } catch (ScriptStopped e) { out.add(e.reason == null ? "STOPPED" : "STOPPED:" + e.reason); }
		return new ArrayList<>(out);
	}

	static void eq(String name, String src, String... expect) {
		try {
			List<String> got = run(src);
			if (!got.equals(List.of(expect))) { fails++; System.out.println("FAIL " + name + "\n  want " + List.of(expect) + "\n  got  " + got); }
			else System.out.println("ok   " + name);
		} catch (Exception e) { fails++; System.out.println("FAIL " + name + " threw " + e); }
	}

	static void err(String name, String src, String contains) {
		try { run(src); fails++; System.out.println("FAIL " + name + " no error"); }
		catch (KingException e) {
			if (e.getMessage().contains(contains)) System.out.println("ok   " + name + "  -> " + e.getMessage());
			else { fails++; System.out.println("FAIL " + name + " msg=" + e.getMessage()); }
		}
	}

	public static void main(String[] x) {
		eq("basic", "chat(\"hi\")\nhop\ntap-item(5)", "chat:hi", "hop", "tap:5");
		eq("bare args", "chat \"a\", 1 + 2\ntap-item 7", "chat:a 3", "tap:7");
		eq("one-line block", "repeat 3 { hop }", "hop", "hop", "hop");
		eq("repeat as", "repeat 3 as i { chat(i) }", "chat:1", "chat:2", "chat:3");
		eq("interp", "let n = \"Bob\"\nchat(\"xin chào {n}, {1+2} \\{ok}\")", "chat:xin chào Bob, 3 {ok}");
		eq("if else", "let h = energy\nif h < 10 { chat(\"low\") }\nelse if h == 20 { chat(\"full\") }\nelse { chat(\"mid\") }", "chat:full");
		eq("while/assign", "let i = 0\nwhile i < 3 { i++ }\nchat(i)\ni += 10\nchat(i)", "chat:3", "chat:13");
		eq("for range", "for i in 1..3 { chat(i * 2) }\nfor i in 3..1 { chat(i) }", "chat:2", "chat:4", "chat:6", "chat:3", "chat:2", "chat:1");
		eq("for list", "for s in [\"a\",\"b\"] { chat(s) }", "chat:a", "chat:b");
		eq("break/continue", "for i in 1..10 { if i == 2 { continue }\nif i == 4 { break }\nchat(i) }", "chat:1", "chat:3");
		eq("func", "func add(a, b) { return a + b }\nchat(add(2, 3))\nfunc hi() { chat(\"hi\") }\nhi()\nhi", "chat:5", "chat:hi", "chat:hi");
		eq("recursion", "func f(n) { if n <= 1 { return 1 }\nreturn n * f(n - 1) }\nchat(f(5))", "chat:120");
		eq("global from func", "let g = 1\nfunc inc() { g += 1 }\ninc()\ninc()\nchat(g)", "chat:3");
		eq("bare word", "move(forward, 500ms)\nmove back, 2s", "move:forward:500", "move:back:2000");
		eq("durations", "chat(1s + 500ms)\nchat(3t)\nchat(1m)", "chat:1500", "chat:150", "chat:60000");
		eq("hyphen minus", "let a = 5\nlet b = 2\nchat(a - b)\nchat(a-1)", "chat:3", "chat:4");
		eq("lists", "let l = [1, 2]\npush(l, 3)\nchat(len(l), l[2], l[-1])\nchat(l)", "chat:3 3 3", "chat:[1, 2, 3]");
		eq("logic", "chat(true && false, true || false, !true, 1 < 2 and 2 < 3, not false)", "chat:false true false true true");
		eq("strings", "chat(upper(\"ab\") + \"c\", contains(\"Hello\", \"ell\"), len(\"abc\"))", "chat:ABc true 3");
		eq("stop", "chat(\"a\")\nstop\nchat(\"b\")", "chat:a", "STOPPED");
		eq("loop break", "let n = 0\nloop { n++\nif n >= 3 { break } }\nchat(n)", "chat:3");
		eq("wait-until timeout", "wait-until false, 120ms\nchat(timed_out)\nwait-until true\nchat(timed_out)", "chat:true", "chat:false");
		eq("comments", "// c\n# c2\n/* multi\nline */ chat(\"x\") // end", "chat:x");
		eq("multiline args", "chat(\n  \"a\",\n  \"b\"\n)", "chat:a b");
		eq("auto-delay", "auto-delay(10)\nrepeat 3 { hop }\nlog(\"done\", 1.5)", "hop", "hop", "hop", "log:done 1.5");
		eq("repeat times", "repeat 2 times { hop }", "hop", "hop");
		eq("start/end", "end { chat(\"bye\") }\nstart { chat(\"hello\") }\nchat(\"main\")", "chat:hello", "chat:main", "chat:bye");
		eq("end runs on stop", "end { chat(\"bye\") }\nchat(\"a\")\nstop\nchat(\"b\")", "chat:a", "chat:bye", "STOPPED");
		eq("start end names still usable", "let start = 1\nchat(start)", "chat:1");
		err("end runs on error", "end { chat(\"x\") }\nchat(1 / 0)", "Chia cho 0");
		eq("guard", "guard-test\nloop { wait 20ms }", "STOPPED:guard hit");
		eq("nested func hoisted", "if true { func g() { chat(\"g\") } }\ng()", "chat:g");
		eq("func before decl", "f()\nfunc f() { chat(\"late\") }", "chat:late");
		eq("BOM and nbsp", "\uFEFFchat(\"a\")\u00A0\nchat(\"b\")", "chat:a", "chat:b");
		err("unknown cmd", "chaat(\"x\")", "Ý bạn là \"chat\"");
		err("arity", "hop(1)", "cần 0 đối số");
		err("line num", "hop\nhop\ntap-item()", "Dòng 3");
		err("unclosed", "repeat 2 { hop", "chưa được đóng");
		err("div0", "chat(1 / 0)", "Chia cho 0");
		err("bad num", "chat(\"a\" * 2)", "Cần một con số");
		err("unit", "wait(5x)", "Đơn vị");
		err("idx", "let l = [1]\nchat(l[5])", "ngoài danh sách");
		err("recursion depth", "func f() { f() }\nf()", "Đệ quy");
		// ngắt thread khi đang wait
		Thread t = new Thread(() -> { try { run("loop { wait(10s) }"); } catch (Throwable e) { System.out.println("thread err " + e); } });
		t.start();
		try { Thread.sleep(150); } catch (InterruptedException e) { }
		t.interrupt();
		try { t.join(2000); } catch (InterruptedException e) { }
		System.out.println(t.isAlive() ? "FAIL interrupt" : "ok   interrupt stops wait");
		if (t.isAlive()) fails++;
		System.out.println(fails == 0 ? "ALL PASS" : fails + " FAILED");
	}
}
