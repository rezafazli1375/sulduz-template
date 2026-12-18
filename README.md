# قالب اشتراک سولدوز سرور

نسخهٔ بومی‌سازی‌شده و اصلاح‌شدهٔ [3X-UI Subscription Template](https://github.com/masihamini00/3x-ui-subscription-template) که برای ناوگان **سولدوز سرور** روی پنل [3X-UI](https://github.com/MHSanaei/3x-ui) استفاده می‌شود: صفحهٔ اشتراک مدرن و واکنش‌گرا، نمودار مصرف هفت‌روزه، اطلاعات زندهٔ اشتراک، بروزرسانی خودکار، حالت روشن و تیره و پشتیبانی از فارسی و انگلیسی.

- سازنده و نگه‌دارندهٔ این نسخه: **تیم سولدوز سرور (Sulduz Server Team)**
- مجوز: GPL-3.0 (همان مجوز نسخهٔ بالادستی؛ متن کامل در [LICENSE](LICENSE))
- قدردانی از نویسندهٔ نسخهٔ اصلی و از مهندس سنایی برای پنل 3X-UI

## نصب

با کاربر `root` روی همان سروری که 3X-UI نصب است:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rezafazli1375/sulduz-subscription-template/main/install.sh)
```

اگر صفحهٔ اشتراک از تونل، CDN یا reverse proxy عبور می‌کند و پورت مستقیم گزارش‌گیر برای کاربران در دسترس نیست، حالت Same-Origin را نصب کنید (مسیر `/sub/` به 3X-UI و `/v1/history/` به گزارش‌گیر می‌رود؛ پورت عمومی تازه لازم نیست):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rezafazli1375/sulduz-subscription-template/main/install.sh) --same-origin
```

### --no-panel-restart (ویژگی این نسخه)

نصب‌کنندهٔ بالادستی در پایان `x-ui.service` را restart می‌کند؛ این کار Xray را هم ری‌استارت می‌کند و چند ثانیه اتصال همهٔ کاربران را قطع می‌کند. روی پنلی که ترافیک زنده دارد می‌توانید آن را حذف کنید:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rezafazli1375/sulduz-subscription-template/main/install.sh) --no-panel-restart
```

در این حالت فایل‌های قالب به‌صورت اتمیک جابه‌جا می‌شوند و هر زمان که خواستید با `systemctl restart x-ui.service` ری‌استارت را انجام دهید. اگر فقط محتوای قالب عوض شده و `subThemeDir` از قبل روی همین مسیر بوده، معمولاً نیازی به ری‌استارت نیست.

در نصب عادی، پورت گزارش‌گیر از `2097/tcp` شروع می‌شود و اولین پورت آزاد انتخاب می‌گردد؛ اگر فایروال فعال است، همان پورت را TCP باز کنید.

### نصب کنار یک پنل دیگر (XUI_SOURCE_DB و THEME_PANEL_SERVICE)

اگر روی سرور بیش از یک نصب 3X-UI در حال اجرا باشد — مثلاً پنل [sulduz_xui](https://github.com/rezafazli1375/sulduz_xui_v3) با سرویس `sulduz_xui.service` و دیتابیس `/etc/sulduz_xui/sulduz_xui.db` در کنار `x-ui` بالادستی — پیش‌فرض‌ها قالب را به پنل بالادستی وصل می‌کند. برای وصل‌کردن آن به پنل دلخواه، همان لحظهٔ نصب نام سرویس و فایل دیتابیس را مشخص کنید:

```bash
sudo XUI_SOURCE_DB=/etc/sulduz_xui/sulduz_xui.db \
     THEME_PANEL_SERVICE=sulduz_xui.service \
     bash <(curl -fsSL https://raw.githubusercontent.com/rezafazli1375/sulduz-subscription-template/main/install.sh) --no-panel-restart
```

- نام سرویس در `/etc/3x-ui-subscription-dashboard/panel_service` و مسیر دیتابیس در `history.env` ثبت می‌شود؛ از آن به بعد `theme update`، `theme sync`، گزارش‌گیر و حتی `theme uninstall` همان پنل را می‌شناسند و فقط همان سرویس restart می‌شود.
- اولویت انتخاب دیتابیس: متغیر محیطی caller ← فایل `history.env` (همان پنلی که نصب شده) ← فایل محیط سرویس پنل ← پیش‌فرض بالادستی (`/etc/x-ui/x-ui.db`).
- به‌جای این روش «نرم‌افزاری» از ساختن فایل `x-ui.db` به‌صورت symlink یا hard link در پوشهٔ پنل استفاده **نمی‌شود**: SQLite نام فایل‌های `-wal` و `-shm` را از همان رشتهٔ مسیری می‌سازد که به آن داده شده است؛ پس دو نام برای یک فایل یعنی دو write-ahead log مستقل روی یک دیتابیس، خواندن دادهٔ کهنه و در نهایت امکان خرابی دیتابیس.

### پیش‌نیازها

- نسخهٔ بروز 3X-UI با سرویس `x-ui.service` (برای پنل‌های دیگر مثل sulduz_xui، بخش «نصب کنار یک پنل دیگر»)
- لینوکس با systemd
- ابزارهای `bash`، `curl`، `tar` و Python 3
- برای پنل‌های دارای PostgreSQL: `psql` و `pg_dump`

نصب‌کننده تنظیمات دامنه، گواهی SSL یا فایروال را تغییر نمی‌دهد.

## مدیریت قالب

```bash
theme
```

```text
Theme Manager
1) Update Template
2) Uninstall
0) Exit
```

گزینهٔ `Uninstall` قالب، گزارش‌گیر، دیتابیس تاریخچه، بکاپ‌ها، منوی مدیریت و سرویس‌های systemd این پروژه را حذف می‌کند و در صورت نیاز `subThemeDir` قبلی را برمی‌گرداند. پیش از حذف پیام `Continue? [y/N]` می‌آید. گواهی‌های کاربران و دیتابیس اصلی 3X-UI دست‌نخورده می‌مانند.

برای ری‌استارت‌نکردن پنل هنگام `Update Template`:

```bash
THEME_NO_PANEL_RESTART=1 theme update
```

## تغییرات نسخهٔ 1.0.2

- **پشتیبانی از سروری که چند نصب 3X-UI دارد.** دو متغیر محیطی تازه: `XUI_SOURCE_DB` (فایل دیتابیس پنل مقصد) و `THEME_PANEL_SERVICE` (نام سرویس systemd پنل مقصد). پیش‌فرض هر دو همان رفتار قبلی است (`/etc/x-ui/x-ui.db` و `x-ui.service`)، پس نصب روی تک‌پنلی تغییری نمی‌کند.
- انتخاب دیتابیس در `install.sh`، `src/bin/theme` و `src/bin/same-origin` به یک قانون واحد رسید: مقدار caller، سپس رکورد نصب (`history.env`)، سپس فایل محیط سرویس پنل، سپس پیش‌فرض بالادستی. قبلاً هر اجرا با `XUI_DB_FOLDER` دوباره مسیر را می‌ساخت، پس `theme update` یا `theme sync` روی سرور چندپنلی می‌توانست به پنل دیگری برود.
- `--no-panel-restart` حالا در مسیر rollback هم رعایت می‌شود؛ پیش از این، شکست خوردن یک update باعث restart شدن پنل و قطع شدن تونل‌ها می‌شد.
- سرویس پنل انتخابی در `/etc/3x-ui-subscription-dashboard/panel_service` ثبت می‌شود و در جعبهٔ نتیجهٔ نصب نمایش داده می‌شود؛ `theme uninstall` فقط همان سرویس را restart می‌کند.
- تست‌ها: `tests/test_panel_selection.py` اولویت انتخاب دیتابیس را در هر سه اسکریپت اجرا می‌کند و `tests/test_package.py` بازمی‌گرداند هر مرجوع‌سازی سخت‌کدشده به `x-ui.service`.

## تغییرات نسخهٔ 1.0.1

- متن فوتر صفحهٔ مشتری ساده شد: فقط «قالب اشتراک: تیم سولدوز سرور». عبارت «قدرت‌گرفته از 3X-UI MHSanaei» و جداکنندهٔ ♥ از صفحه حذف شد. اعتبار نسخهٔ بالادستی و مجوز GPL-3.0 همچنان در `LICENSE` و `THIRD_PARTY_NOTICES.md` حفظ شده است.

## تغییرات این نسخه نسبت به 1.0.7 بالادستی

۱. **رفع باگ نمایش دوبارهٔ یک اینباند (مهم).** قالب پیش از نمایش، لینک‌ها را با متن خام اشتراک ست می‌کند و «کلید» هر کانفیگ را فقط از `پروتوکول:پورت` می‌ساخت. در معماری CDN همهٔ اینباند‌های WS روی یک آدرس و پورت ۴۴۳ منتشر می‌شوند و فقط `sni` و `path` متفاوت‌اند، پس کلید همهٔ آن‌ها یکی بود: نتیجه این بود که یک کارت (معمولاً آخرین اینباند) روی همهٔ کارت‌های ۴۴۳ کپی می‌شد، نام آن‌ها هم name همان اینباند آخر می‌شد و QR و دکمهٔ کپی هم همان لینک تکراری را می‌دادند. حالا کلید هویت کامل کانفیگ است: `پروتوکول | آدرس | پورت | uuid | sni | host | path | type | security | flow`.

۲. **هر لینک زنده حداکثر یک کارت را بازنویسی می‌کند.** حتی اگر دو کارت هویت یکسان داشته باشند، دومی همان لینکی می‌ماند که پنل رندر کرده؛ پس تکراری در صفحه ساخته نمی‌شود.

۳. **حذف هک هاردکد `vless:5370`.** نسخهٔ بالادستی کارتی با این کلید را بی‌قیدوشرط از صفحه حذف می‌کرد (مربوط به چیدمان خود نویسنده). در این نسخه چنین حذف خودکاری وجود ندارد و فقط لینکی که واقعاً نامش خالی است حذف می‌شود.

۴. **فلگ `--no-panel-restart`** در `install.sh` و پشتیبانی از متغیر محیطی `THEME_NO_PANEL_RESTART=1` در `theme update`.

۵. **برندسازی**: فوتر صفحه فقط «قالب اشتراک: تیم سولدوز سرور» را نشان می‌دهد (از نسخهٔ 1.0.1). اعتبار نسخهٔ بالادستی و کتابخانه‌های شخص ثالث در `LICENSE` و `THIRD_PARTY_NOTICES.md` حفظ شده است.

۶. **تست تازه**: `tests/test_endpoint_key.js` ثابت می‌کند چند اینباند WS پشت یک آدرس و پورت، کلید متمایز می‌گیرند.

## نحوهٔ کار

- پیش از هر نصب یا بروزرسانی، از دیتابیس 3X-UI بکاپ گرفته می‌شود (`/var/backups/3x-ui-subscription-dashboard/`).
- نسخه‌ها داخل `/opt/3x-ui-subscription-dashboard/releases/` نصب می‌شوند و لینک `current` اتمیک جابه‌جا می‌شود.
- مسیر `subThemeDir` پنل روی `/opt/3x-ui-subscription-dashboard/current/theme/` تنظیم می‌شود.
- گزارش‌گیر هر ۱ دقیقه شمارنده‌های مصرف را می‌خواند و اختلاف امن روزانه را در SQLite خودش ذخیره می‌کند؛ محافظ Reset/Rebound از محاسبهٔ دوبارهٔ مصرف قدیمی جلوگیری می‌کند.
- یک تایمر systemd هر پنج دقیقه تنظیمات گواهی اشتراک را بررسی و سرویس گزارش‌گیر را با HTTP یا HTTPS هماهنگ می‌کند.

مسیرهای داخلی برای سازگاری با نصب‌های قبلی ثابت نگه داشته شده‌اند: نسخهٔ فعال `/opt/3x-ui-subscription-dashboard/current/`، تنظیمات `/etc/3x-ui-subscription-dashboard/`، دیتابیس تاریخچه `/var/lib/3x-ui-subscription-dashboard/history.db`، منوی مدیریت `/usr/local/bin/theme`.

تاریخچهٔ هفت‌روزه از زمان نصب گزارش‌گیر شروع می‌شود و مصرف روزهای پیش از نصب قابل بازسازی دقیق نیست.

## امنیت و حریم خصوصی

API عمومی فقط گزارش مصرف هفت‌روزه و اطلاعات همان اشتراک را برای یک شناسهٔ معتبر برمی‌گرداند. اطلاعات ورود پنل، توکن API، مسیر دیتابیس یا کلید SSH به مرورگر داده نمی‌شود. گزارش‌گیر دیتابیس پنل را فقط خواندنی باز می‌کند. QRها داخل مرورگر ساخته می‌شوند و لینک اشتراک به سرویس بیرونی فرستاده نمی‌شود. لینک اشتراک را خصوصی نگه دارید.

## توسعه و اجرای تست‌ها

```bash
python3 tests/test_history_service.py
python3 tests/test_panel_settings.py
python3 tests/test_panel_selection.py
python3 tests/test_package.py
node tests/test_template.js
node tests/test_endpoint_key.js
bash -n install.sh src/bin/theme src/bin/same-origin tests/test_installer.sh
shellcheck install.sh src/bin/theme src/bin/same-origin tests/test_installer.sh
```

تست مخرب چرخهٔ نصب و حذف (`tests/test_installer.sh`) چون `/opt`، `/etc` و دیتابیس را پاک می‌کند، فقط داخل GitHub Actions اجازهٔ اجرا دارد.

تعریف CI در `ops/github-actions-validate.yml` نگه داشته شده است؛ برای فعال‌کردن آن فایل را به `.github/workflows/validate.yml` کپی کنید و push کنید (توکن شخصی این مخزن scope `workflow` ندارد، بنابراین فایل workflow مستقیماً در `.github` قابل push نیست).

## مجوز و منشأ

این مخزن یک fork از `masihamini00/3x-ui-subscription-template` نسخهٔ 1.0.7 است و تحت همان مجوز GPL-3.0 منتشر می‌شود؛ اعتبار نسخهٔ اصلی و کتابخانه‌های شخص ثالث در [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) و [LICENSE](LICENSE) حفظ شده است. تغییرات این نسخه در بخش «تغییرات» بالا آمده است.
