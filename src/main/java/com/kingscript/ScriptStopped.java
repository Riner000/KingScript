package com.kingscript;

public final class ScriptStopped extends RuntimeException {

	public final String reason;

	public ScriptStopped() {
		this(null);
	}

	public ScriptStopped(String reason) {
		super(reason == null ? "stopped" : reason, null, false, false);
		this.reason = reason;
	}
}
