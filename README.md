# Vodozo

تطبيق Flutter لتنزيل الفيديو والصوت وتصفح المواقع، مع مشغل داخلي.

## 1) بناء الـ APK من الموبايل (GitHub Actions + Termux)

1. سوّي حساب GitHub وأنشئ مستودع فارغ باسم `vodozo`.
2. أنشئ Personal Access Token من GitHub → Settings → Developer settings (صلاحية `repo`).
3. فك ضغط `vodozo.zip` على الموبايل، وبـ Termux:
   ```
   termux-setup-storage
   pkg install -y git unzip
   cd ~ && unzip ~/storage/downloads/vodozo.zip
   cd vodozo
   git init -b main
   git add -A
   git commit -m "Vodozo"
   git remote add origin https://github.com/USERNAME/vodozo.git
   git push -u origin main
   ```
   (USERNAME اسم حسابك، وكلمة السر = التوكن.)
4. ادخل مستودعك → تبويب **Actions** → **Build APK** → انتظر 5-10 دقائق.
5. افتح التشغيلة الناجحة ونزّل **vodozo-apk** (zip فيه `app-release.apk`)، فك الضغط وثبّته.

## 2) خادم التنزيل (Termux) لتيك توك وباقي المواقع

ثبّت Termux من **F-Droid** (نسخة Google Play قديمة)، ثم:
```
cp -r ~/vodozo/termux ~/vodozo-server
cd ~/vodozo-server
bash setup_termux.sh     # مرة وحدة
bash start.sh            # كل مرة تريد تنزل
```
اترك Termux شغال بالخلفية وارجع لـ Vodozo. الخادم يستمع على الجهاز نفسه فقط (127.0.0.1) ولا أحد غيرك يوصله.

## الاستخدام
- يوتيوب: يشتغل داخل التطبيق مباشرة، بدون الخادم.
- روابط مباشرة (mp4/mp3...): تنزل مباشرة.
- أي موقع ثاني: يمر عبر خادم Termux (يحتاج يكون شغال).
- الملفات المنزلة بمجلد التطبيق وتتشغل من قسم التنزيلات.

## للتطوير على كمبيوتر
```
flutter create . --platforms=android --project-name vodozo --org com.vodozo
flutter pub get
flutter run
```
وضيف `<uses-permission android:name="android.permission.INTERNET"/>` و`android:usesCleartextTraffic="true"` داخل وسم `<application>` بملف `AndroidManifest.xml`.
