package com.kingscript;

/** Một bộ lệnh có thể cắm vào ngôn ngữ (ví dụ: lệnh cho game, bot chat, robot...). */
@FunctionalInterface
public interface Library {
	void register(Registry registry);
}
