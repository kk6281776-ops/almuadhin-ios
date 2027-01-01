#!/bin/sh
# يبني muadhin-ios.ipa غير موقّع على أي ماك (محلي أو خدمة بناء عن بعد).
# لا يحتاج حساب مطوّر ولا شهادة ولا أسرار. التوقيع بعدين بشهادة عمر.
set -eu
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null 2>&1 || brew install xcodegen
xcodegen generate
xcodebuild build \
  -project AlMuadhin.xcodeproj \
  -scheme AlMuadhin \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_IDENTITY=""
APP="build/Build/Products/Release-iphoneos/AlMuadhin.app"
test -d "$APP"
# الويدجتات: لازم الامتداد يكون مضمّنًا داخل التطبيق، وإلا ما يطلع في الأدوات
APPEX="$APP/PlugIns/AlMuadhinWidgets.appex"
test -d "$APPEX" || { echo "خطأ: امتداد الويدجتات مو مضمّن في التطبيق"; exit 1; }
test -x "$APPEX/AlMuadhinWidgets" || { echo "خطأ: ملف امتداد الويدجتات مو قابل للتنفيذ"; exit 1; }
APP_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
EXT_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APPEX/Info.plist")
EXT_POINT=$(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$APPEX/Info.plist")
[ "$APP_ID" = "com.omar.almuadhin" ] || { echo "خطأ: معرّف التطبيق $APP_ID"; exit 1; }
[ "$EXT_ID" = "com.omar.almuadhin.widgets" ] || { echo "خطأ: معرّف الامتداد $EXT_ID"; exit 1; }
[ "$EXT_POINT" = "com.apple.widgetkit-extension" ] || { echo "خطأ: نوع الامتداد $EXT_POINT"; exit 1; }
rm -rf Payload muadhin-ios.ipa
mkdir Payload
cp -R "$APP" Payload/
find Payload -name embedded.mobileprovision -delete
# توقيع هيكلي (ad-hoc) للامتداد ثم التطبيق: بعض أدوات التوقيع تتجاهل
# الامتداد غير الموقّع أصلًا فما يطلع في الأدوات/شاشة القفل.
# لازم الصلاحيات (entitlements) تكون مضمّنة في التوقيع نفسه: البناء بدون
# توقيع يحذفها، وبعض أدوات إعادة التوقيع تقرؤها من التوقيع الأصلي وترفض
# الملف أو تسقط مجموعة التطبيق والويدجتات إذا ما لقتها (فشل توقيع 1.58).
# عمر يوقّع بشهادته فوقه، ولازم يفعّل توقيع الإضافات وما يغيّر معرّف التطبيق.
# لا تضف صلاحية الإشعارات الحساسة للوقت (time-sensitive): صلاحية مقيدة
# لا تمنحها كل الشهادات/الملفات، وبقاؤها في التوقيع أسقط توقيع 1.61
# عند عمر عند 70٪ بإحدى شهاداته. الإشعارات بمستوى .active بلا صلاحية.
ENT="build/almuadhin.entitlements"
cat > "$ENT" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.application-groups</key>
	<array>
		<string>group.com.omar.almuadhin</string>
	</array>
</dict>
</plist>
PLIST
codesign --force --sign - --entitlements "$ENT" Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex
codesign --force --sign - --entitlements "$ENT" Payload/AlMuadhin.app
codesign --verify --strict Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex
codesign --verify --deep --strict Payload/AlMuadhin.app
# نسخة الامتداد لازم تطابق نسخة التطبيق، وإلا اختفت الويدجتات بعد التثبيت
EXT_VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/Info.plist)
EXT_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/Info.plist)
APP_VER0=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Payload/AlMuadhin.app/Info.plist)
APP_BUILD0=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Payload/AlMuadhin.app/Info.plist)
[ "$EXT_VER" = "$APP_VER0" ] && [ "$EXT_BUILD" = "$APP_BUILD0" ] || { echo "خطأ: نسخة الامتداد $EXT_VER ($EXT_BUILD) لا تطابق التطبيق $APP_VER0 ($APP_BUILD0)"; exit 1; }
test -f Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/_CodeSignature/CodeResources || { echo "خطأ: توقيع الامتداد ناقص"; exit 1; }
# تأكد أن الصلاحيات مضمّنة فعلًا في توقيع التطبيق والامتداد قبل الضغط
codesign -d --entitlements :- Payload/AlMuadhin.app 2>/dev/null | grep -q 'group.com.omar.almuadhin' || { echo "خطأ: صلاحيات التطبيق مو مضمّنة في التوقيع"; exit 1; }
codesign -d --entitlements :- Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex 2>/dev/null | grep -q 'group.com.omar.almuadhin' || { echo "خطأ: صلاحيات الامتداد مو مضمّنة في التوقيع"; exit 1; }
# تأكد أن الصلاحية المقيدة غير موجودة في توقيع التطبيق ولا الامتداد
if codesign -d --entitlements :- Payload/AlMuadhin.app 2>/dev/null | grep -q 'time-sensitive'; then echo "خطأ: صلاحية time-sensitive موجودة في التطبيق"; exit 1; fi
if codesign -d --entitlements :- Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex 2>/dev/null | grep -q 'time-sensitive'; then echo "خطأ: صلاحية time-sensitive موجودة في الامتداد"; exit 1; fi
APP_VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Payload/AlMuadhin.app/Info.plist)
APP_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Payload/AlMuadhin.app/Info.plist)
echo "النسخة: $APP_VER ($APP_BUILD)"
zip -qry muadhin-ios.ipa Payload
unzip -tq muadhin-ios.ipa >/dev/null || { echo "خطأ: ملف IPA تالف بعد الضغط"; exit 1; }
rm -rf Payload
echo "تم: $(pwd)/muadhin-ios.ipa"
shasum -a 256 muadhin-ios.ipa
