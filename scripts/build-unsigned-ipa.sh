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
# توقيع هيكلي (ad-hoc) للامتداد ثم التطبيق، بلا أي صلاحيات
# (entitlements) مضمّنة: هذه بنية ما قبل 1.59 التي كانت تثبّت
# فوق النسخة القديمة عاديًا والويدجتات ظاهرة عند عمر.
# لا تضمّن صلاحية مجموعة التطبيق ولا time-sensitive في التوقيع:
# تضمين المجموعة منذ 1.59 جعل أداة إعادة التوقيع بشهادة عمر
# تحاول الحفاظ على مجموعة ليست في ملف شهادتها، فتغيّر مسار
# التوقيع عن النسخة المثبتة (لزم حذف القديم) ولم يُسجَّل
# الامتداد (اختفت الويدجتات). أداة التوقيع تضيف صلاحيات ملف
# الشهادة نفسها. عمر يوقّع بنفس شهادته التي كانت تثبّت عادي،
# ويفعّل توقيع الإضافات، ولا يغيّر معرّف التطبيق.
codesign --force --sign - Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex
codesign --force --sign - Payload/AlMuadhin.app
codesign --verify --strict Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex
codesign --verify --deep --strict Payload/AlMuadhin.app
# نسخة الامتداد لازم تطابق نسخة التطبيق، وإلا اختفت الويدجتات بعد التثبيت
EXT_VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/Info.plist)
EXT_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/Info.plist)
APP_VER0=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Payload/AlMuadhin.app/Info.plist)
APP_BUILD0=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Payload/AlMuadhin.app/Info.plist)
[ "$EXT_VER" = "$APP_VER0" ] && [ "$EXT_BUILD" = "$APP_BUILD0" ] || { echo "خطأ: نسخة الامتداد $EXT_VER ($EXT_BUILD) لا تطابق التطبيق $APP_VER0 ($APP_BUILD0)"; exit 1; }
test -f Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/Metadata.appintents/extract.actionsdata || { echo "خطأ: بيانات تحرير الويدجتات ناقصة"; exit 1; }
test -f Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex/_CodeSignature/CodeResources || { echo "خطأ: توقيع الامتداد ناقص"; exit 1; }
# تأكد أن لا صلاحيات مضمّنة في توقيع التطبيق ولا الامتداد
for B in Payload/AlMuadhin.app Payload/AlMuadhin.app/PlugIns/AlMuadhinWidgets.appex; do
  if codesign -d --entitlements :- "$B" 2>/dev/null | grep -q 'application-groups'; then echo "خطأ: مجموعة التطبيق مضمّنة في توقيع $B"; exit 1; fi
  if codesign -d --entitlements :- "$B" 2>/dev/null | grep -q 'time-sensitive'; then echo "خطأ: صلاحية time-sensitive موجودة في $B"; exit 1; fi
done
APP_VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Payload/AlMuadhin.app/Info.plist)
APP_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Payload/AlMuadhin.app/Info.plist)
echo "النسخة: $APP_VER ($APP_BUILD)"
zip -qry muadhin-ios.ipa Payload
unzip -tq muadhin-ios.ipa >/dev/null || { echo "خطأ: ملف IPA تالف بعد الضغط"; exit 1; }
rm -rf Payload
echo "تم: $(pwd)/muadhin-ios.ipa"
shasum -a 256 muadhin-ios.ipa
