# KingScript

Ngôn ngữ script dạng **lệnh-từ-khóa**, viết ngắn gọn, nhúng được vào bất kỳ ứng dụng Java 21 nào.
Thư viện không phụ thuộc gì (không cần thư viện ngoài nào); bạn tự đăng ký các lệnh của riêng mình.

```
start { log("bắt đầu") }
repeat 10 as i {
  say("lần {i}")        // lệnh do ứng dụng của bạn đăng ký
  wait(200ms)
}
end { log("xong") }
```

## Tính năng
- Cú pháp 1 dòng 1 lệnh: `lệnh`, `lệnh(a, b)` hoặc `lệnh a, b`; tên lệnh có dấu gạch nối.
- Thời gian có đơn vị: `500ms`, `2s`, `1m`, `3t`.
- `repeat`, `loop`, `while`, `for`, `if / else`, biến, danh sách, hàm `func`, nội suy chuỗi `"HP {health}"`.
- `start { }` / `end { }` (end luôn chạy), "người canh" `Interpreter.addGuard` (tự dừng khi một điều kiện xảy ra).
- Kiểm tra trước khi chạy: tên lệnh, số đối số; lỗi có số dòng và gợi ý ("Ý bạn là ...?").
- Dừng được bất cứ lúc nào bằng `Thread.interrupt()`, kể cả khi đang `wait`.
- Tài liệu ngôn ngữ: [docs/LANGUAGE.md](docs/LANGUAGE.md).

## Dùng như thư viện
Gradle (qua [JitPack](https://jitpack.io), thay `USER` bằng tên GitHub của bạn):
```gradle
repositories { maven { url 'https://jitpack.io' } }
dependencies { implementation 'com.github.USER:kingscript:v1.0.0' }
```
Hoặc build cục bộ: `./gradlew publishToMavenLocal` rồi dùng `com.kingscript:kingscript:1.0.0` với `mavenLocal()`.

```java
Registry reg = KingScript.registry();                       // đã có wait, random, log, len...
reg.action("hello", 1, 1, a -> { System.out.println("Hi " + a.str(0)); return null; });
reg.query("answer", 0, 0, a -> 42);                         // dùng được như biến: {answer}

KingScript.Script s = KingScript.compile(source, reg);      // ném KingException (kèm dòng) nếu sai
Thread t = s.runAsync(System.out::println, err -> {});      // chạy nền
t.interrupt();                                              // dừng
```
Ba loại lệnh khi đăng ký: `core` (logic thuần), `action` (hành động, được chèn `auto-delay` sau đó), `query` (đọc giá trị, dùng như biến).
Nhóm lệnh có thể đóng gói thành `Library` rồi `KingScript.registry(new MyLib())`.
Xem [examples/Example.java](examples/Example.java).

## Build & test
```
./gradlew build        # biên dịch + chạy bộ test ngôn ngữ (LangTest)
```

## Cấu trúc
`Lexer` → `Parser` (AST trong `Node`) → `Interpreter`; `Registry`/`Args` là bảng lệnh; `CoreLib` là lệnh nền tảng; `KingScript` là cửa chính.
