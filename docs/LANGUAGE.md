# Ngôn ngữ KingScript

Mỗi dòng là một lệnh. Chạy từ trên xuống dưới. `//`, `#` hoặc `/* ... */` là ghi chú.
Thư viện chỉ cung cấp **lệnh nền tảng** (bên dưới); lệnh riêng của ứng dụng do bạn đăng ký (xem README).

## Gọi lệnh
```
tên-lệnh                 // không đối số
tên-lệnh(a, b)           // có ngoặc
tên-lệnh a, b            // không ngoặc, trên 1 dòng
```
Tên lệnh được phép có dấu gạch nối. Vì vậy phép trừ cần dấu cách: `a - b` (còn `a-b` là một cái tên).
Từ khóa trần là chuỗi: `move(forward, 1s)` giống `move("forward", 1s)`.

## Thời gian
`500` = 500ms. Có đơn vị: `500ms`, `2s`, `1m`, `3t` (1 tick = 50ms). Cộng trừ được: `wait(2s + 500ms)`.
```
wait 1s            // alias: delay, sleep
wait-tick 4        // chờ 4 tick
random-wait(1s, 3s)
auto-delay(100)    // tự chờ 100ms sau mỗi lệnh "action" (auto-delay(0) để tắt)
wait-until điều_kiện, 5s   // chờ tới khi đúng; hết 5s thì đi tiếp, biến timed_out = true
```
`time` (ms hiện tại), `elapsed` (ms từ lúc bắt đầu chạy).

## Biến, kiểu dữ liệu
```
let n = 0       n += 1       n++
let s = "xin chào {n}, {n * 2}"    // nội suy; in dấu { bằng \{
let l = [1, 2, 3]    l[0]    l[-1]
```
Kiểu: số, chuỗi, true/false, null, danh sách. Toán tử: `+ - * / %`, `== != < > <= >=`, `&& || !` (hoặc `and or not`).

## Điều khiển
```
if n < 10 { ... } else if n < 20 { ... } else { ... }
repeat 5 { ... }          repeat 5 as i { ... }      // i chạy từ 1
loop { ... }              // lặp mãi
while n < 10 { ... }
for i in 1..10 { ... }    for x in [1, 2] { ... }    // 3..1 đếm ngược
break    continue    return x    stop
func tên(a, b) { return a + b }
```

## Bắt đầu / kết thúc
```
start { log("bắt đầu") }      // chạy trước script
end   { log("kết thúc") }     // luôn chạy khi script kết thúc: xong, bị dừng, hay lỗi
```

## Lệnh nền tảng
| Nhóm | Lệnh |
|---|---|
| Thời gian | `wait`, `wait-tick`, `random-wait`, `auto-delay`, `time`, `elapsed` |
| In | `log(...)` (alias `print`) |
| Toán | `random()`, `random(max)`, `random(min, max)`, `choose(a, b, c)`, `round`, `floor`, `ceil`, `abs`, `sqrt`, `min`, `max` |
| Chuỗi | `str`, `num`, `upper`, `lower`, `trim`, `contains`, `starts-with`, `ends-with`, `replace`, `split`, `join`, `len` |
| Danh sách | `push`, `pop`, `index-of`, `len`, `join` |

## Lỗi
Script được kiểm tra trước khi chạy. Lỗi luôn kèm số dòng, gõ sai tên lệnh sẽ có gợi ý:
`Dòng 3: Lệnh "chaat" không tồn tại. Ý bạn là "chat"?`
