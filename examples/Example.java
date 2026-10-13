import com.kingscript.*;

/** Nhúng KingScript vào ứng dụng của bạn: đăng ký lệnh riêng rồi chạy script. */
public class Example {
	public static void main(String[] args) throws Exception {
		Registry reg = KingScript.registry();
		reg.action("hello", 1, 1, a -> {
			System.out.println("Xin chào, " + a.str(0) + "!");
			return null;
		});
		reg.query("answer", 0, 0, a -> 42);

		KingScript.Script s = KingScript.compile("""
			start { log("bắt đầu") }
			repeat 3 as i {
			  hello("lần {i}, đáp án {answer}")
			  wait 100ms
			}
			end { log("kết thúc") }
			""", reg);
		s.run(System.out::println);
	}
}
