# إثبات صوت: مكالمة جوال حقيقية ↔ وكيل ElevenLabs

المرحلة الحالية: **إثبات الصوت فقط**. لا يوجد ربط بالوكيل، ولن يُكتب قبل نجاح الاتجاهين داخل مكالمة حقيقية.

- [التحقيق والقرار والجداول](docs/feasibility-ar.md)
- `probe/01-inspect.ps1`: فحص للقراءة فقط. لا يثبّت ولا يغيّر ولا يسجّل ولا يرسل.
- `probe/02-call-test.ps1`: اختبار الاتجاهين. يُصدر صوتًا داخل المكالمة، فلا يُشغّل إلا بعد نجاح الأول وبموافقتك.

كل أداة تحفظ تقريرًا نصيًا بجانبها (`report-...txt`) بعد حذف اسم المستخدم واسم الجهاز وعناوين البلوتوث، فأرسله كما هو.

## الخطوة 0: الجاهزية وفتح Phone Link

افتح PowerShell داخل مجلد `probe`:

```powershell
powershell -ExecutionPolicy Bypass -File .\00-prepare.ps1
```

تفحص إصدار Windows والبلوتوث وخدمته وPhone Link وأجهزة الصوت الافتراضية، ثم تفتح Phone Link وتعرض خطوات الاقتران التي تخصك. أضف `-NoLaunch` إن أردت الفحص دون فتح شيء.

## الخطوة 1: الفحص التفصيلي (دون مكالمة)

```powershell
powershell -ExecutionPolicy Bypass -File .\01-inspect.ps1
```

## الخطوة 2: المراقبة أثناء مكالمة

شغّل الأمر، ثم اتصل من الجوال الأول وأجب من Phone Link وانقل الصوت إلى الكمبيوتر. يراقب 90 ثانية:

```powershell
powershell -ExecutionPolicy Bypass -File .\01-inspect.ps1 -Watch
```

تنتهي الخطوة بحكم واضح: إما أن المسار متاح، أو أنه يحتاج كابلًا افتراضيًا، أو أن الصوت لم يصل إلى الكمبيوتر أصلًا.

## الخطوة 3: اختبار الصوت (بعد مراجعة نتيجة الخطوة 2)

اكتم ميكروفون اللابتوب من **إعدادات Windows > النظام > الصوت**، وليس من نافذة المكالمة. ثم أثناء المكالمة، بالترتيب:

```powershell
powershell -ExecutionPolicy Bypass -File .\02-call-test.ps1 -Test Uplink
```

```powershell
powershell -ExecutionPolicy Bypass -File .\02-call-test.ps1 -Test Downlink
```

```powershell
powershell -ExecutionPolicy Bypass -File .\02-call-test.ps1 -Test Echo
```

## الإيقاف والإزالة

`Ctrl+C` يوقف الأداة، ولكل مسار صوت حد أقصى 30 ثانية. أغلق المكالمة بنفسك وألغِ كتم الميكروفون. لم يُثبَّت شيء، فالإزالة هي حذف المجلد.
