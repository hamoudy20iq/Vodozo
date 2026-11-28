# Vodozo — الإعداد (مرة وحدة)

التطبيق يحتاج خدمتين مجانيتين بدون بطاقة دفع:

- **Firebase**: الحسابات وقاعدة البيانات والرسائل.
- **Cloudinary**: تخزين الفيديوهات والصور.

## 1) Firebase

1. console.firebase.google.com ← **Add project** (عطّل Google Analytics).
2. **Build ← Authentication ← Get started ← Email/Password ← Enable ← Save**.
3. **Build ← Firestore Database ← Create database** (Production mode، أقرب موقع).
4. تبويب **Rules**: امسح الموجود والصق محتوى `firestore.rules` ثم **Publish**.
5. **Project settings (⚙️) ← Add app ← Android**:
   - Package name: `com.vodozo.vodozo`
   - ثم نزّل **google-services.json**.
6. على GitHub ببيانات المستودع: **Add file ← Create new file**، الاسم `config/google-services.json`، والصق محتوى الملف ← **Commit**.

## 2) Cloudinary

1. cloudinary.com ← سجّل حساب مجاني. من الـ Dashboard انسخ **Cloud name**.
2. **Settings ← Upload ← Upload presets ← Add upload preset**:
   - Signing mode: **Unsigned**
   - Folder: `vodozo`
   - احفظ، وانسخ اسم الـ preset.
3. على GitHub افتح `config/cloudinary.json` ← قلم التعديل، وضع القيمتين ← **Commit**.

## 3) البناء

بعد كل Commit يبدأ البناء تلقائياً من تبويب **Actions**. نزّل `vodozo-apk` وثبّته فوق القديم.

## ملاحظات

- تسجيل الدخول باسم مستخدم وكلمة مرور فقط، فما كو استرجاع لكلمة المرور.
- حد الفيديو 100MB (حد Cloudinary المجاني) و90 ثانية.
- حذف الفيديو من التطبيق يحذفه من التطبيق، لكن الملف يبقى بحساب Cloudinary.
