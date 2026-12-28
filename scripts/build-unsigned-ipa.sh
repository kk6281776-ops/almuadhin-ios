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
rm -rf Payload muadhin-ios.ipa
mkdir Payload
cp -R "$APP" Payload/
find Payload -name _CodeSignature -type d -prune -exec rm -rf {} +
find Payload -name embedded.mobileprovision -delete
zip -qry muadhin-ios.ipa Payload
rm -rf Payload
echo "تم: $(pwd)/muadhin-ios.ipa"
shasum -a 256 muadhin-ios.ipa
