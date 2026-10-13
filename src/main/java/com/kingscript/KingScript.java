package com.kingscript;

import java.util.function.Consumer;

public final class KingScript {
	public static final String VERSION = "1.0.0";

	private KingScript() {
	}

	public static Registry registry() {
		Registry r = new Registry();
		CoreLib.register(r);
		return r;
	}

	public static Registry registry(Library... libs) {
		Registry r = registry();
		for (Library l : libs) {
			l.register(r);
		}
		return r;
	}

	public static Script compile(String source, Registry registry) {
		Interpreter probe = new Interpreter(registry);
		Node.Block program = Parser.parse(source);
		probe.check(program);
		return new Script(program, registry);
	}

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

		public void run(Consumer<String> logger) throws KingException, ScriptStopped {
			Interpreter ip = new Interpreter(registry);
			ip.setLogger(logger);
			ip.run(program);
		}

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
