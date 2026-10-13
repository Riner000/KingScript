package com.kingscript;

/** Script bị dừng (người dùng bấm STOP, lệnh stop, lệnh stop-if-...). Không phải lỗi. */
public final class ScriptStopped extends RuntimeException {
	/** Lý do dừng (null nếu người dùng tự dừng). */
	public final String reason;

	public ScriptStopped() {
		this(null);
	}

	public ScriptStopped(String reason) {
		super(reason == null ? "stopped" : reason, null, false, false);
		this.reason = reason;
	}
}
