# معالجة بناء Windows — C1041

يضيف Run-Desktop.cmd الخيار /FS إلى متغير _CL_ ضمن جلسة السكربت، مع المحافظة على الخيارات السابقة. يرث مترجم MSVC الخيار عند بناء إضافات Flutter الأصلية؛ لا يعدّل السكربت ملفات الحزم أو إعدادات Windows العامة. يشمل ذلك Run-Optimized.cmd وBuild-Release.cmd لأنهما يستدعيان السكربت نفسه.

إذا استمر الخطأ، أغلق التطبيق وأوقف جلسات Flutter الأخرى من أطرافها (Ctrl+C)، ثم شغّل من جذر المشروع:

```powershell
cd D:\shamela-modern
Push-Location desktop
flutter clean
Pop-Location
.\Run-Desktop.cmd
```

إذا استمر بعد التنظيف، جرّب تقييد التوازي في CMake لهذه الجلسة فقط:

```powershell
$env:SHAMELA_SERIAL_BUILD = '1'
try { .\Run-Desktop.cmd } finally { Remove-Item Env:SHAMELA_SERIAL_BUILD -ErrorAction SilentlyContinue }
```

لا يضمن /FS معالجة كل أنواع أقفال الملفات. لا تحذف قاعدة المكتبة ولا بيانات الحساب ولا تعدل الإضافات في Pub cache. إذا فشل التنظيف بسبب قفل، أغلق عملية البناء المعنية أو أعد تشغيل Windows قبل المحاولة. لا يوقف السكربت عمليات أخرى تلقائيًا.

مرجع Microsoft: https://learn.microsoft.com/en-us/cpp/build/reference/fs-force-synchronous-pdb-writes
ومتغيرات المترجم: https://learn.microsoft.com/en-us/cpp/build/reference/cl-environment-variables
