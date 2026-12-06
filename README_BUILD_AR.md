# حزمة رفع مصححة لبناء المحاسب الذكي من الهاتف

1. فك ضغط هذا الملف على الهاتف.
2. أنشئ مستودع GitHub جديداً.
3. ارفع **محتويات المجلد** إلى جذر المستودع، وليس ملف ZIP نفسه.
4. تأكد أن يظهر في المستودع مجلد `.github/workflows` وفيه `build.yml`، وأن يظهر `pubspec.yaml` في الجذر.
5. افتح Actions وشغّل Build Smart Accounting APK and Windows.

النتائج تظهر في Artifacts:
- SmartAccounting-Android-APK
- SmartAccounting-Windows-Release

مهم: ملف Windows الناتج ZIP يحتوي EXE والملفات المرافقة، وليس مُثبّت Setup.exe. يجب اختبار البرنامج وظيفياً؛ نجاح البناء لا يعني اكتمال النظام المحاسبي أو وجود مزامنة.
