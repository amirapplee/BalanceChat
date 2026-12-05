# BalanceChat

کلاینت چت برای سرورهای سازگار با OpenAI، با چند پروایدر، چند کلید API و بالانس خودکار مصرف توکن.

- `index.html` / `app.js` / `style.css` — نسخه‌ی وب (پیش‌نمایش با Run)
- `ios/` — نسخه‌ی iOS (SwiftUI)

مخزن عمومی است و مک‌های ابری GitHub Actions روی آن رایگان‌اند؛ هر push یک IPA تازه می‌سازد.

## گرفتن IPA بدون مک

فایل IPA **بدون امضا** روی GitHub Actions با مک ابری ساخته می‌شود:

1. Actions → workflow «Build unsigned IPA» → آخرین اجرا
2. پایین صفحه، بخش **Artifacts** → دانلود `BalanceChat-unsigned-ipa`
3. فایل zip را باز کنید تا `BalanceChat-unsigned.ipa` به دست آید

هر push روی `main` (یا اجرای دستی workflow با Run workflow) یک بیلد تازه می‌سازد؛ ساخت حدود ۵ تا ۱۰ دقیقه طول می‌کشد.

## نصب با Feather یا ESign (سرتیفیکیت شخصی)

1. IPA را در Feather/ESign باز کنید (Import / Open)
2. گزینه‌ی Sign را بزنید و سرتیفیکیت شخصی خودتان را انتخاب کنید
3. اگر با خطای «Bundle ID تکراری» روبه‌رو شدید، Bundle ID را در تنظیمات امضا تغییر دهید (مثلا `app.balancechat.ios2`)
4. نصب (Install) کنید

اپ هیچ سرور واسطی ندارد و مستقیما به Base URL پروایدرهایی که خودتان وارد می‌کنید وصل می‌شود.

## نکته‌ها

- برای Ollama یا سرور محلی با `http`، در `ios/project.yml` گزینه‌ی `NSAllowsArbitraryLoads` روشن است؛ برای سرور محلی روی گوشی از IP مک/کامپیوتر خودتان استفاده کنید.
- کلیدها در نسخه‌ی فعلی iOS در `UserDefaults` ذخیره می‌شوند؛ نسخه‌ی بعدی **Keychain** + قفل Face ID است.
- کلیدها را در مخزن قرار ندهید؛ هیچ کلیدی در کد نیست.
