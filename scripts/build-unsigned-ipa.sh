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
# عمر يوقّع بشهادته فوقه، ولازم يفعّل توقيع الإضافات وما يغيّر معرّف التطبيق.
codesign --force --sign - Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex
codesign --force --sign - Payload/AlMuadhin.app
codesign --verify --deep --strict Payload/AlMuadhin.app
zip -qry muadhin-ios.ipa Payload
rm -rf Payload
echo "تم: $(pwd)/muadhin-ios.ipa"
shasum -a 256 muadhin-ios.ipa
