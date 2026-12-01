# Shamela Modern

واجهة عربية تجريبية غير رسمية للمكتبة الشاملة، باستخدام Flutter Desktop وSQLite وLucene. تعمل على البيانات المحلية للقراءة فقط.

## التشغيل على Windows

يتطلب Flutter وVisual Studio مع Desktop development with C++، والمكتبة الشاملة في `D:\shamela`.

شغّل `Run-Desktop.cmd` من جذر المستودع. ينشئ مجلد desktop المحلي ويجهز التطبيق. بعد كل `git pull` شغّل الملف نفسه لتحديث النسخة المحلية.

الإصدار 0.1.1: معالجة وسوم HTML وتعارض Row وخلفيات ListTile. لم يُختبر بناء هذا الإصدار على Windows بعد. البحث النصي المتقدم والفهارس والحواشي قيد التطوير.

لا يحتوي المستودع على كتب المكتبة الشاملة أو قواعد بياناتها. لا يمثل إصداراً رسمياً منها.

## 0.2.0 — Library and reader redesign

Home dashboard with live category counts, catalog filters, author ordering, session-only recent books and page resume, focus reading, page sequence jump, font and spacing controls, light/paper/dark appearance. Existing SQLite and Java reader remain read-only and unchanged in protocol. Windows build and integration test pending. Full-text search, TOC, rich footnotes and persistent bookmarks remain future work.
