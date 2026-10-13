package com.kingscript;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public final class Registry {
	@FunctionalInterface
	public interface Fn {
		Object run(Args a) throws Exception;
	}

	public record Cmd(String name, int min, int max, boolean query, boolean action, Fn fn) {
	}

	private final Map<String, Cmd> map = new LinkedHashMap<>();
	private final List<Runnable> cleanups = new ArrayList<>();

	private void reg(String names, int min, int max, boolean query, boolean action, Fn fn) {
		for (String n : names.split("\\|")) {
			map.put(n, new Cmd(n, min, max, query, action, fn));
		}
	}

	public void core(String names, int min, int max, Fn fn) {
		reg(names, min, max, false, false, fn);
	}

	public void query(String names, int min, int max, Fn fn) {
		reg(names, min, max, true, false, fn);
	}

	public void action(String names, int min, int max, Fn fn) {
		reg(names, min, max, false, true, fn);
	}

	public void onFinish(Runnable r) {
		cleanups.add(r);
	}

	void runCleanups() {
		for (Runnable r : cleanups) {
			try {
				r.run();
			} catch (RuntimeException ignored) {

			}
		}
	}

	public Cmd get(String name) {
		return map.get(name);
	}

	public Iterable<String> names() {
		return map.keySet();
	}

	public String suggest(String name, Iterable<String> extra) {
		String best = null;
		int bestD = Math.max(2, name.length() / 3) + 1;
		List<String> all = new ArrayList<>(map.keySet());
		extra.forEach(all::add);
		for (String c : all) {
			int d = distance(name, c);
			if (d < bestD) {
				bestD = d;
				best = c;
			}
		}
		return best;
	}

	private static int distance(String a, String b) {
		int[] prev = new int[b.length() + 1];
		for (int j = 0; j <= b.length(); j++) {
			prev[j] = j;
		}
		for (int i = 1; i <= a.length(); i++) {
			int[] cur = new int[b.length() + 1];
			cur[0] = i;
			for (int j = 1; j <= b.length(); j++) {
				int c = a.charAt(i - 1) == b.charAt(j - 1) ? 0 : 1;
				cur[j] = Math.min(Math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + c);
			}
			prev = cur;
		}
		return prev[b.length()];
	}
}
