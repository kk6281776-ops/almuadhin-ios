# حدود iOS لتطبيق أذان — تقرير موجز

تاريخ البحث: 2026-12-28. الأولوية لوثائق Apple الرسمية، وما عداها مذكور كدليل مساعد فقط.

## الخلاصة

نسخة iOS ممكنة، لكنها ليست نسخة مطابقة لأندرويد/هارموني في ثلاث نقاط: الأذان الكامل لا يخرج من إشعار مغلق، ولا يوجد صامت تلقائي يتحكم بالهاتف كله، ومنبّه الفجر المضمون رغم الصامت/التركيز يحتاج iOS 26 فأحدث (AlarmKit). أما داخل التطبيق فالأذان الكامل وإيقافه بزر الصوت ممكنان، والويدجتات ممكنة، والبناء والرفع بدون ماك ممكنان عبر CI سحابي.

| الميزة | الحكم في iOS |
|---|---|
| أذان إشعار والتطبيق مغلق | صوت مخصص **أقل من 30 ثانية** فقط |
| قفل صوت الإشعار بزر الصوت دون فتح التطبيق | **لا API عامة** تمنح التطبيق هذا التحكم |
| أذان كامل داخل التطبيق/بالخلفية بعد بدئه | ممكن بفئة `playback` ووضع الصوت بالخلفية |
| قفل الأذان داخل التطبيق بزر الصوت | ممكن عمليًا بمراقبة `outputVolume` بـ KVO، مع حالات حدّية |
| صامت تلقائي للهاتف كله | غير ممكن برمجيًا بـ API عامة |
| منبّه فجر يتجاوز الصامت والتركيز | iOS 26+ عبر AlarmKit؛ قبلها إشعار عادي/حساس للوقت فقط |
| إشعارات محلية مجدولة | **64** معلّقة كحد أقصى لكل تطبيق |
| ويدجت شاشة قفل | ممكن من iOS 16 (`accessoryCircular/Rectangular/Inline`) |
| بناء ورفع بدون ماك | ممكن: Codemagic أو GitHub Actions ‏(macOS)؛ Xcode Cloud يحتاج إعدادًا أوليًا من Xcode |

## 1) صوت الإشعار ≤ 30 ثانية

- الصوت المخصص للإشعار المحلي/البعيد يجب أن يكون **تحت 30 ثانية** عند التشغيل، في ملف `aiff` أو `wav` أو `caf` بترميز مدعوم، وموجودًا مسبقًا داخل حزمة التطبيق أو `Library/Sounds`. إن تجاوز الحد، يشغّل النظام **الصوت الافتراضي بدلًا منه** — لا يُقصّ الأذان الكامل تلقائيًا إلى 30 ثانية. [1]
- عمليًا: جهّز مقطع أذان قصيرًا (مثلًا 25–29 ثانية) للإشعار، والأذان الكامل يُشغَّل بعد فتح التطبيق/الضغط على الإشعار أو زر إجراء فيه.
- الإشعار العادي (`active`) لا يتجاوز الصامت ولا التركيز. `timeSensitive` يخترق التركيز/الملخص لكنه **لا يتجاوز مفتاح الصامت**، ويمكن للمستخدم إيقافه. `critical` وحده يتجاوز الصامت وعدم الإزعاج، لكنه يتطلب **استحقاقًا معتمدًا من Apple بطلب رسمي**؛ لا يُبنى التصميم على افتراض منحه لتطبيق أذان. [2][3][4]

## 2) قفل صوت إشعار الأذان بزر رفع/خفض الصوت دون فتح التطبيق — و«دُلوك DXB»

- عند وصول إشعار محلي والتطبيق مغلق/بالخلفية، النظام هو من يعرضه ويشغّل صوته؛ لا يُستدعى كود التطبيق لحظة التسليم ليعترض زر الصوت. لا توجد API عامة موثقة لاعتراض أزرار الصوت أو إيقاف صوت إشعار من داخل التطبيق في هذه الحالة. ما يملكه التطبيق هو: نص الإشعار وصوته القصير ومستوى المقاطعة وأزرار إجراء يضغطها المستخدم على الإشعار نفسه. [5][6]
- ضغط زر الصوت أثناء رنين الإشعار قد يغيّر مستوى صوت الرنين/التنبيهات بحسب إعدادات الجهاز وحالته، لكن هذا سلوك نظام لا يتحكم به التطبيق ولا يضمن «إيقافًا فوريًا بضغطة واحدة» كأندرويد، فلا يُوعَد به المستخدم.
- **دُلوك DXB** (`id1331933253`): صفحة App Store الرسمية تذكر ويدجتات بأشكال وأحجام مختلفة، وفي «الجديد» إضافة «أصوات قصيرة» للصلاة، ولا تذكر أي طريقة لقفل صوت الإشعار بزر الصوت. بحث الويب لم يُظهر دليلًا منشورًا على آلية خاصة بهم لذلك. وجود «أصوات قصيرة» متسق مع حدّ الـ30 ثانية، لكنه ليس إثباتًا لطريقتهم الداخلية. [7]
- البدائل المشروعة: مقطع قصير ينتهي وحده، زر «إيقاف/تشغيل الأذان الكامل» في إجراءات الإشعار، وفتح التطبيق بالضغط فيبدأ الأذان الكامل أو يُقفل من داخله بزر الصوت (البند التالي).

## 3) الأذان الكامل داخل التطبيق وقفله بزر الصوت (KVO ‏`outputVolume`)

- بفئة جلسة الصوت `AVAudioSession.Category.playback` يستمر الصوت رغم مفتاح الصامت وقفل الشاشة، وبإضافة وضع الخلفية `audio` (`UIBackgroundModes`) يستمر عند الانتقال للخلفية/القفل. هذا يعني أيضًا أن الأذان داخل التطبيق **لن يحترم الصامت تلقائيًا**؛ إن أردنا احترامه فبخيار داخل التطبيق يقرر التشغيل/الخفض، لا بافتراض سلوك النظام. [8][9]
- إيقافه بزر الصوت: أثناء نشاط جلسة الصوت، راقب `AVAudioSession.outputVolume` بـ KVO؛ أي تغيّر في مستوى صوت النظام (زر رفع/خفض، مركز التحكم، سماعة) يصل كحدث، فأوقف المشغّل فورًا. توثيق Apple للخاصية يقول إن قيمتها 0.0–1.0، وإن مستوى صوت النظام لا يضبطه مباشرة إلا المستخدم، ويمكن مراقبة تغيّره بـ KVO. [10][11]
- حدود يجب اختبارها على جهاز حقيقي وقولها بصراحة:
  - إن كان الصوت عند الحد الأقصى وضغط «رفع» (أو الأدنى وضغط «خفض») فقد لا تتغير القيمة فلا يصل حدث KVO؛ الضغطة بالاتجاه الآخر تعمل.
  - الضغطة ستغيّر مستوى صوت الهاتف فعلًا (هذا ثمن الطريقة)؛ لا توجد API عامة نظيفة لاعتراض الزر دون تغيير الصوت، ولا لإعادة المستوى برمجيًا بشكل مباشر (التحكم داخل التطبيق يكون عبر `MPVolumeView`).
  - المراقبة تعمل ما دام التطبيق حيًّا وجلسة الصوت نشطة؛ لا تعمل والتطبيق مقتول/الإشعار وحده يرن.
  - وفّر دائمًا زر إيقاف واضحًا داخل التطبيق وفي إشعار/نشاط التشغيل، ولا تعتمد على زر الصوت وحده.

## 4) الصامت التلقائي

- لا توجد API عامة تتيح لتطبيق تشغيل/إيقاف «الصامت» أو Focus/عدم الإزعاج أو كتم مكالمات وإشعارات التطبيقات الأخرى ثم إعادتها بعد مدة. المتاح رسميًا هو أن يتفاعل التطبيق مع Focus فعّال عبر Focus Filters، لا أن يفعّله. [12]
- البدائل الصادقة: (أ) إرشاد المستخدم لإنشاء Focus مجدول أو أتمتة Shortcuts بنفسه حول أوقات الصلاة (أوقات متغيرة يوميًا تجعل الجدولة اليدوية ناقصة)، (ب) كتم صوت التطبيق نفسه فقط، (ج) إشعارات `timeSensitive` للأذان حتى يصل رغم Focus المستخدم إن سمح. لا تُسوَّق الميزة كـ«صامت تلقائي» كامل كما في أندرويد.

## 5) منبّه الفجر

- قبل iOS 26: لا يوجد منبّه نظام حقيقي لتطبيقات الطرف الثالث؛ المتاح إشعار محلي بصوت ≤30 ثانية، يخضع للصامت والتركيز (أو يخترق التركيز فقط إن كان `timeSensitive`). لا يصح وعد المستخدم بإيقاظ مضمون والهاتف صامت.
- من iOS 26: إطار **AlarmKit** يجدول منبّهات/عدّادات بارزة **تتجاوز Focus والصامت عند الحاجة**، مع إذن خاص ووصف استخدام `NSAlarmKitUsageDescription`، وواجهات نظام لشاشة القفل وDynamic Island وStandBy، وخيارات غفوة/عدّاد. هذا هو المسار الصحيح لمنبّه فجر (وربما لتنبيه صلاة اختياري) على الأجهزة الحديثة. [13][14]
- تنبيه: وثائق AlarmKit تتيح صوتًا مخصصًا بالاسم، لكن لم أجد في المصادر الرسمية المقروءة حدًّا معلنًا لطوله؛ لا يُفترض أنه يشغّل أذانًا كاملًا من عدة دقائق حتى يُختبر على جهاز iOS 26 حقيقي. صمّم على صوت منبّه قصير/متكرر، والأذان الكامل بعد فتح التطبيق.

## 6) الإشعارات المحلية المجدولة وحدّ العدد

- iOS يحتفظ بـ **64 إشعارًا محليًا معلّقًا كحد أقصى لكل تطبيق**، يبقي الأقرب زمنًا ويرمي الباقي بصمت دون خطأ؛ الإشعار المتكرر تلقائيًا يُحسب واحدًا. الحد مذكور صراحة في دليل Apple الأرشيفي للإشعارات، وما تزال تطبيقات الإنتاج تتعامل معه كقيد قائم في `UserNotifications`. [15][16]
- أوقات الصلاة تتغير يوميًا، فلا تنفع محفّزات متكررة ثابتة؛ الجدولة تكون نوافذ متدحرجة: مثلًا 5 صلوات + إقامات + فجر/تنبيهات ≈ 10 يوميًا، فتكفي 64 لنحو 6 أيام فقط. اجدول ≤60 احتياطًا، وأعد التعبئة عند كل فتح/عودة للمقدمة وتغيّر الموقع/الإعدادات، وتحقق من `pendingNotificationRequests`. إن لم يفتح المستخدم التطبيق أسبوعًا، ستتوقف التنبيهات بعد نفاد النافذة — قيد يجب إظهاره في الإعدادات بلا مبالغة.
- الجدولة المحلية لا تحتاج خادمًا ولا APNs؛ المحفّز الأنسب `UNCalendarNotificationTrigger` بتاريخ/وقت كل صلاة. [5]

## 7) ويدجتات شاشة القفل

- ممكنة من iOS 16 عبر WidgetKit بعائلات الإكسسوار: `accessoryCircular` و`accessoryRectangular` و`accessoryInline` لشاشة قفل iPhone (و`accessoryCorner` للساعة فقط)، إضافة لويدجتات الشاشة الرئيسية `systemSmall/Medium/Large`. المحتوى لمحي محدود الحجم، بأسلوب أحادي/مموّه على شاشة القفل. [17][18]
- للصلاة القادمة: المستطيل يعرض الاسم والوقت والعدّاد، والدائري نسبة/وقتًا مختصرًا، والسطري سطرًا واحدًا فوق الساعة. التحديث عبر Timeline بميزانية نظام، لا تحديث حر كل ثانية؛ العدّاد النصي المتحرك يُعرض بمكوّنات الوقت في SwiftUI دون إعادة تحميل الويدجت كل ثانية.
- الويدجت يشارك بياناته مع التطبيق عبر App Group، ويحتاج إذن موقع/مدينة محفوظة؛ لا يفترض موقعًا حيًّا دائمًا بالخلفية.

## 8) البناء عن بعد بدون ماك والرفع بمفتاح API

الشرط الأساسي في كل المسارات: عضوية Apple Developer Program فعّالة، وسجلّ تطبيق في App Store Connect، وBundle ID، وشهادة توزيع وملف تجهيز (Provisioning Profile)، ومفتاح App Store Connect API. المفتاح يُنشأ من App Store Connect ← Users and Access ← Integrations ← App Store Connect API (مفاتيح الفريق Team Keys تحتاج Admin لإنشائها؛ اختر دورًا بأقل صلاحية كافية مثل App Manager للرفع)، وملفه الخاص `.p8` يُنزَّل **مرة واحدة فقط** ويُحفظ كسرّ في خدمة CI، لا في المستودع ولا في المحادثات. [19][20]

- **Codemagic (الأسهل بدون ماك):** يبني ويوقّع على macOS سحابي وينشر تلقائيًا إلى App Store Connect/TestFlight بمفتاح API، مع توقيع تلقائي يجلب/ينشئ الشهادة والملف عبر المفتاح. يتطلب سجلّ التطبيق مسبقًا، وكل بناء برقم إصدار/بناء مختلف. [21][22]
- **GitHub Actions ‏(macOS):** مشغّلات `macos-latest`/`macos-26` وغيرها متاحة كآلات افتراضية مستضافة، فيُبنى بـ `xcodebuild` على المشغّل ويُرفع بـ `altool`/Transporter أو أدوات مكافئة بمفتاح API، مع حفظ الشهادة/الملف/المفتاح في GitHub Secrets. دقائق macOS في المستودعات الخاصة مدفوعة بعد الحصة. [23][24]
- **Xcode Cloud:** خدمة Apple نفسها؛ تبني وتوزّع إلى TestFlight/App Store، وتشمل العضوية 25 ساعة حساب شهريًا بحسب صفحة Apple. لكن الإعداد الأول لسير العمل يتطلب فتح المشروع في **Xcode** (أي ماك)؛ بعد أول بناء يمكن تعديل سير العمل وإطلاق البناءات من App Store Connect على الويب. لذلك لا يحلّ وحده مشكلة «لا ماك إطلاقًا» من الصفر. [25][26][27]
- الرفع نفسه: Apple تتيح رفع البناءات عبر Xcode أو `altool` أو Transporter، وباستخدام JWT مولّد من مفتاح API مع أداة Transporter، كما توجد Build Upload API للأتمتة. بعد الرفع يعالج النظام البناء قبل ظهوره في TestFlight/App Store Connect. [20][28]

## 9) الخصوصية ومراجعة App Store

- **بيانات الخصوصية:** يجب تقديم تفاصيل ممارسات الخصوصية في App Store Connect لعرضها على صفحة التطبيق، وسياسة خصوصية برابط، وملف `PrivacyInfo.xcprivacy` يصرّح بأنواع البيانات المجمعة وبأسباب استخدام «APIs تتطلب سببًا» إن وُجدت (في التطبيق أو SDKs خارجية). [29][30][31]
- **الأذونات بنصوص غرض واضحة:** الموقع (`NSLocationWhenInUseUsageDescription`، وتجنّب «دائمًا» ما لم توجد حاجة حقيقية مبررة)، والإشعارات، وAlarmKit عند استخدامه. اطلب الإذن عند الحاجة الفعلية لا عند أول فتح بلا سياق، واجمع أقل بيانات لازمة. [13][32][33]
- **الموقع والبيانات:** الأفضل حساب المواقيت على الجهاز من مدينة مختارة/موقع لحظي دون إرساله لخادم؛ أي إرسال (طقس، فتاوى، ملاحظات، تحليلات) يجب إعلانه بدقة في بطاقة الخصوصية والسياسة. إن وُجد تتبّع عبر تطبيقات/مواقع أخرى فيلزم App Tracking Transparency — والأبسط تجنّب التتبّع أصلًا. [31]
- **صدق الوصف والمراجعة:** لا تعد الصفحة بأذان كامل من الإشعار، ولا صامت تلقائي، ولا منبّه يتجاوز الصامت قبل iOS 26. وضع الصوت بالخلفية يجب أن يكون لتشغيل حقيقي يطلبه المستخدم (أذان/تلاوة)، لا حيلة إبقاء التطبيق حيًّا بصوت صامت. استخدام `timeSensitive` يحتاج تبريرًا كتنبيه وقت صلاة لا تسويق، و`critical` لا يُطلب بلا استحقاق معتمد. حقوق تسجيلات الأذان والمصحف والفتاوى يجب أن تكون موثقة/مرخّصة أو تُعرض من مصادرها الرسمية كما في نسختي أندرويد وهارموني.
- **حسابات وملاحظات:** إن أُضيف حساب أو إرسال ملاحظات، يلزم مسار حذف حساب/بيانات وسياسة واضحة لما يُرسل وأين؛ إبقاء الملاحظات اختيارية وبلا بيانات شخصية يخفف عبء المراجعة.

## المصادر

1. Apple — Preparing Custom Alert Sounds (حدّ 30 ثانية والصيغ): https://developer.apple.com/library/archive/documentation/NetworkingInternet/Conceptual/RemoteNotificationsPG/SupportingNotificationsinYourApp.html
2. Apple — UNNotificationInterruptionLevel: https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel
3. Apple — ‏timeSensitive: https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive
4. Apple — Critical Alerts entitlement: https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.usernotifications.critical-alerts
5. Apple — Scheduling a notification locally from your app: https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app
6. Apple — Managing notifications (HIG): https://developer.apple.com/design/human-interface-guidelines/managing-notifications
7. App Store — Dulook DXB ‏(id1331933253): https://apps.apple.com/ae/app/dulook-dxb/id1331933253
8. Apple — AVAudioSession.Category.playback: https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/playback
9. Apple — Configuring your app for media playback: https://developer.apple.com/documentation/avfoundation/configuring-your-app-for-media-playback
10. Apple — AVAudioSession: https://developer.apple.com/documentation/avfaudio/avaudiosession
11. نقلًا عن توثيق Apple لخاصية `outputVolume` ومراقبتها بـ KVO (مصدر مساعد): https://www.exchangetuts.com/how-to-get-audio-volume-level-and-volume-changed-notifications-on-ios-1639568405740558
12. تحليل غياب API عامة لتفعيل Focus/عدم الإزعاج واقتصار المتاح على Focus Filter (مصدر مساعد): https://github.com/auto-mobile-oss/auto-mobile/issues/2493
13. Apple — Scheduling an alarm with AlarmKit: https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
14. Apple — AlarmKit: https://developer.apple.com/documentation/alarmkit.md
15. Apple (أرشيفي) — حدّ 64 إشعارًا مجدولًا، ضمن الدليل في المصدر 1.
16. شرح قيد 64 في UserNotifications الحالي (مصدر مساعد): https://www.codalas.com/en/2603/notification-budget-manager-ios-priority-eviction
17. Apple — Widgets (HIG): https://developer.apple.com/design/human-interface-guidelines/widgets
18. Apple — Developing a WidgetKit strategy: https://developer.apple.com/documentation/widgetkit/developing-a-widgetkit-strategy
19. Apple — Creating API Keys for App Store Connect API: https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api
20. Apple — Upload builds (App Store Connect Help): https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds
21. Codemagic — Publishing to App Store Connect: https://docs.codemagic.io/flutter-publishing/publishing-to-app-store/
22. Codemagic — iOS native apps (بناء وتوقيع ونشر): https://docs.codemagic.io/yaml-quick-start/building-a-native-ios-app/
23. GitHub — GitHub-hosted runners reference (مشغّلات macOS): https://docs.github.com/en/actions/reference/runners/github-hosted-runners
24. GitHub — Installing an Apple certificate on macOS runners: https://docs.github.com/en/enterprise-server@3.12/actions/use-cases-and-examples/deploying/installing-an-apple-certificate-on-macos-runners-for-xcode-development
25. Apple — Xcode Cloud: https://developer.apple.com/xcode-cloud/
26. Apple — Configuring your first Xcode Cloud workflow: https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow
27. Apple — Creating a workflow that builds your app for distribution: https://developer.apple.com/documentation/xcode/creating-a-workflow-that-builds-your-app-for-distribution
28. Apple — App Store Connect API: https://developer.apple.com/documentation/appstoreconnectapi
29. Apple — Privacy manifest files: https://developer.apple.com/documentation/bundleresources/privacy-manifest-files
30. Apple — Describing use of required reason API: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
31. Apple — User Privacy and Data Use: https://developer.apple.com/app-store/user-privacy-and-data-use/
32. Apple — Requesting access to protected resources: https://developer.apple.com/documentation/uikit/requesting-access-to-protected-resources
33. Apple — Privacy (HIG): https://developer.apple.com/design/human-interface-guidelines/privacy
