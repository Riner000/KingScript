package com.kingscript;

import java.util.function.Consumer;

/**
 * Cửa chính của thư viện.
 * <pre>{@code
 * Registry reg = KingScript.registry();                 // đã có sẵn lệnh nền tảng (wait, repeat, random...)
 * reg.action("hello", 1, 1, a -> { System.out.println("Hi " + a.str(0)); return null; });
 * KingScript.Script s = KingScript.compile("hello(\"world\")\nwait 1s", reg);   // báo lỗi cú pháp ở đây
 * s.run();                                              // chạy trên thread hiện tại; ngắt thread để dừng
 * }</pre>
 */
public final class KingScript {
	public static final String VERSION = "1.0.0";

	private KingScript() {
	}

	/** Registry mới, đã nạp {@link CoreLib}. */
	public static Registry registry() {
		Registry r = new Registry();
		CoreLib.register(r);
		return r;
	}

	/** Registry mới + các thư viện lệnh thêm vào. */
	public static Registry registry(Library... libs) {
		Registry r = registry();
		for (Library l : libs) {
			l.register(r);
		}
		return r;
	}

	/** Phân tích và kiểm tra script (tên lệnh, số đối số). Ném {@link KingException} kèm số dòng nếu sai. */
	public static Script compile(String source, Registry registry) {
		Interpreter probe = new Interpreter(registry);
		Node.Block program = Parser.parse(source);
		probe.check(program);
		return new Script(program, registry);
	}

	/** Script đã biên dịch; chạy lại nhiều lần được, mỗi lần có biến riêng. */
	public static final class Script {
		private final Node.Block program;
		private final Registry registry;

		private Script(Node.Block program, Registry registry) {
			this.program = program;
			this.registry = registry;
		}

		public void run() throws KingException, ScriptStopped {
			run(s -> {
			});
		}

		/** Chạy ngay trên thread gọi (nên gọi từ thread riêng). Dừng bằng cách interrupt thread đó. */
		public void run(Consumer<String> logger) throws KingException, ScriptStopped {
			Interpreter ip = new Interpreter(registry);
			ip.setLogger(logger);
			ip.run(program);
		}

		/** Chạy trên một thread nền mới và trả về thread đó; gọi {@code interrupt()} để dừng. */
		public Thread runAsync(Consumer<String> logger, Consumer<Throwable> onEnd) {
			Thread t = new Thread(() -> {
				Throwable result = null;
				try {
					run(logger);
				} catch (Throwable e) {
					result = e;
				}
				onEnd.accept(result);
			}, "KingScript");
			t.setDaemon(true);
			t.start();
			return t;
		}
	}
}
