import SwiftUI

/// الإعدادات كما أندرويد 1.46 (منذ 1.16): فهرس خيارات، وكل خيار
/// يفتح شاشته الداخلية بزر رجوع، بدل القائمة الطويلة الواحدة.
/// في الفهرس بطاقات اللغة وحجم الخط وأصحاب الهمم ثم الخيارات
/// بعنوان ووصف وسهم، والتذييل المعتمد أسفلها. لا خيار صامت
/// في آيفون (حُذف بطلب عمر). الطقس شبه المفصّل خيار هنا
/// بطلب عمر 2026-12-30 (تجربة آيفون فقط).
struct SettingsView: View {
    @EnvironmentObject var state: AppState

    private struct Option: Identifiable {
        let id: Int
        let title: String
        let sub: String
        let dest: AnyView
    }

    private var options: [Option] {
        [
            Option(id: 0,
                   title: state.t("الموقع والدولة 📍", "Location & country 📍"),
                   sub: state.t("GPS أو اختيار دولة ومدينة وطريقة الحساب",
                                "GPS or choose country, city and calculation method"),
                   dest: AnyView(LocationSettingsView())),
            Option(id: 10,
                   title: state.t("الطقس 🌤️", "Weather 🌤️"),
                   sub: state.t("طقس مدينتك بشكل شبه مفصّل",
                                "Your city weather in semi detail"),
                   dest: AnyView(WeatherSettingsView())),
            Option(id: 12,
                   title: "صوت القارئ 🎧",
                   sub: state.t("قارئ المصحف الصوتي والآية: \(AudioReciter.selected.nameAr)",
                                "Audio mushaf and ayah reciter: \(AudioReciter.selected.nameAr)"),
                   dest: AnyView(ReciterSettingsView())),
            Option(id: 1,
                   title: state.t("صوت الأذان 🔊", "Adhan sound 🔊"),
                   sub: state.t("تشغيل الأذان وسماعه واختيار صوت المؤذن",
                                "Adhan on/off, test it and choose the muezzin"),
                   dest: AnyView(AdhanSettingsView())),
            Option(id: 2,
                   title: state.t("مدة الإقامة", "Iqama wait"),
                   sub: state.t("اختر الصلاة ثم مدة الانتظار قبل إقامتها",
                                "Choose the prayer, then the wait before its iqama"),
                   dest: AnyView(IqamaSettingsView())),
            Option(id: 3,
                   title: state.t("منبه الفجر ⏰", "Fajr alarm ⏰"),
                   sub: state.t("تنبيه بصوت قبل أذان الفجر",
                                "A sound alert before the Fajr adhan"),
                   dest: AnyView(FajrSettingsView())),
            Option(id: 11,
                   title: state.t("تذكير الصامت 🔕", "Silent reminder 🔕"),
                   sub: state.t("تذكير بعد الأذان لوضع الجوال صامتًا ثم إرجاعه عامًا",
                                "Remind you after the adhan to silence, then unsilence"),
                   dest: AnyView(SilentReminderSettingsView())),
            Option(id: 4,
                   title: state.t("تخصيص الواجهة 🎨", "Customize interface 🎨"),
                   sub: state.t("لون التمييز ولون الرأس",
                                "Accent color and header color"),
                   dest: AnyView(InterfaceSettingsView())),
            Option(id: 7,
                   title: state.t("الويدجت وألوانها 🧩", "Widgets & colors 🧩"),
                   sub: state.t("ويدجتات الشاشة الرئيسية وشاشة القفل",
                                "Home and lock screen widgets"),
                   dest: AnyView(WidgetsSettingsView())),
            Option(id: 8,
                   title: state.t("عدّاد التسبيح 📿", "Tasbih counter 📿"),
                   sub: state.t("سبحان الله 33، الحمد لله 33، الله أكبر 33…",
                                "Subhan Allah 33, Alhamdu lillah 33, Allahu Akbar 33…"),
                   dest: AnyView(TasbihView())),
            Option(id: 9,
                   title: state.t("الأذونات", "Permissions"),
                   sub: state.t("الإشعارات والموقع",
                                "Notifications and location"),
                   dest: AnyView(PermissionsView())),
            Option(id: 5,
                   title: state.t("الملاحظات 📝", "Feedback 📝"),
                   sub: state.t("اكتب ملاحظتك أو مشكلتك وأرسلها مباشرة",
                                "Write your note or problem and send it directly"),
                   dest: AnyView(FeedbackView())),
            Option(id: 6,
                   title: state.t("عن التطبيق", "About"),
                   sub: state.t("الإصدار والحقوق ومصادر البيانات",
                                "Version, credits and data sources"),
                   dest: AnyView(AboutView())),
        ]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    Text(state.t("الإعدادات", "Settings"))
                        .font(.system(size: fs(28), weight: .bold))
                        .foregroundColor(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)

                    if isPadDevice && geo.size.width >= 760 {
                        // الشاشات الكبيرة: البطاقات الثلاث بجانب
                        // بعض بنفس الارتفاع، والخيارات شبكة
                        // متساوية تملأ العرض بدل صفوف ممتدة.
                        HStack(alignment: .top, spacing: 0) {
                            languageCard
                            fontCard
                            accessibilityCard
                        }
                        LazyVGrid(columns: Array(
                            repeating: GridItem(.flexible(), spacing: 0),
                            count: padColumns(width: geo.size.width,
                                              minCard: 360, maxColumns: 3)),
                                  spacing: 0) {
                            ForEach(options) { option in optionRow(option) }
                        }
                    } else {
                        languageCard
                        fontCard
                        accessibilityCard
                        ForEach(options) { option in optionRow(option) }
                    }

                    CreditView()
                }
                .padding(.bottom, 110)
            }
            }
            .background(Theme.bg)
            .foregroundColor(Theme.text)
            .tint(Theme.gold)
            .navigationBarHidden(true)
            .onDisappear { state.refreshAll() }
        }
    }

    // بطاقة اللغة في الفهرس كما أندرويد: العربية / English
    private var languageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.t("اللغة / Language 🌐", "Language / اللغة 🌐"))
                .font(.system(size: fs(19), weight: .bold)).foregroundColor(Theme.gold)
            HStack(spacing: 10) {
                chip("العربية", selected: !state.english) { state.english = false }
                chip("English", selected: state.english) { state.english = true }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity,
               maxHeight: isPadDevice ? .infinity : nil,
               alignment: .topLeading)
        .androidCard()
    }

    // بطاقة حجم الخط في الفهرس كما أندرويد: أربعة خيارات،
    // خط كل زر بمقاسه النسبي معاينةً لاختياره
    private var fontCard: some View {
        let levels: [(value: Double, ar: String, en: String)] = [
            (0.9, "صغير", "Small"), (1.0, "متوسط", "Medium"),
            (1.15, "كبير", "Large"), (1.3, "كبير جدًا", "Very large"),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            Text(state.t("حجم الخط 🔤", "Font size 🔤"))
                .font(.system(size: fs(19), weight: .bold)).foregroundColor(Theme.gold)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(levels, id: \.value) { level in
                    chip(state.t(level.ar, level.en),
                         selected: state.fontScale == level.value,
                         fontSize: 15 * CGFloat(level.value / state.fontScale)) {
                        state.fontScale = level.value
                    }
                }
            }
            Text(state.t("يطبَّق على نصوص التطبيق كلها ويُحفظ. خط المصحف يُضبط من داخل المصحف بأزرار الخط +/−.",
                         "Applies to all app text and is saved. The mushaf font is set inside the mushaf with its +/− buttons."))
                .font(.system(size: fs(13))).foregroundColor(Theme.muted)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity,
               maxHeight: isPadDevice ? .infinity : nil,
               alignment: .topLeading)
        .androidCard()
    }

    // بطاقة أصحاب الهمم في الفهرس: خط أكبر وتباين أعلى
    // وأزرار أكبر. لا سماع مواقيت في آيفون (أندرويد فقط).
    private var accessibilityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(state.t("أصحاب الهمم ♿", "Accessibility ♿"),
                   isOn: $state.accessibility)
                .font(.system(size: fs(17), weight: .bold))
            Text(state.t("خط أكبر وتباين أعلى وأزرار ومناطق لمس أكبر.",
                         "Larger text, higher contrast and bigger buttons and touch areas."))
                .font(.system(size: fs(14))).foregroundColor(Theme.muted)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity,
               maxHeight: isPadDevice ? .infinity : nil,
               alignment: .topLeading)
        .androidCard()
    }

    private func chip(_ title: String, selected: Bool,
                      fontSize: CGFloat = 15,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fs(fontSize), weight: selected ? .bold : .regular))
                .foregroundColor(selected ? Theme.inkOnGold : Theme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10).padding(.vertical, 9)
                .background(selected
                    ? AnyShapeStyle(LinearGradient(
                        colors: [Theme.gold.opacity(0.96), Theme.goldDark],
                        startPoint: .top, endPoint: .bottom))
                    : AnyShapeStyle(Theme.soft))
                .overlay(RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? Theme.gold.opacity(0.65) : Theme.stroke,
                            lineWidth: 1))
                .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }

    // صف خيار كما أندرويد: بطاقة بعنوان ووصف وسهم ذهبي
    private func optionRow(_ option: Option) -> some View {
        NavigationLink { option.dest } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title)
                        .font(.system(size: fs(19), weight: .bold))
                        .foregroundColor(Theme.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(option.sub)
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Text(state.english ? "›" : "‹")
                    .font(.system(size: fs(26), weight: .bold))
                    .foregroundColor(Theme.gold)
            }
            .frame(maxWidth: .infinity,
                   minHeight: isPadDevice ? 104 * max(1, appFontScale) : nil,
                   maxHeight: isPadDevice ? .infinity : nil,
                   alignment: .leading)
            .androidCard()
        }
        .buttonStyle(.plain)
    }
}

/// شاشة داخلية كما أندرويد: زر رجوع للفهرس وعنوان الخيار،
/// ثم بطاقات الضوابط.
struct SettingsScreen<Content: View>: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let title: String
    var background: AnyView? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text(state.t("↩ رجوع", "↩ Back"))
                        .font(.system(size: fs(16))).foregroundColor(Theme.text)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Theme.soft)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(Theme.stroke, lineWidth: 1))
                        .cornerRadius(14)
                }
                .buttonStyle(.plain)
                Text(title)
                    .font(.system(size: fs(24), weight: .bold))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.leading)
                    .lineLimit(isPadDevice ? 2 : 1)
                    .minimumScaleFactor(isPadDevice ? 0.6 : 0.7)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            ScrollView {
                // الشاشات الكبيرة: محتوى الشاشة الداخلية بعرض
                // مقروء متمركز بدل بطاقات ممتدة لآخر الشاشة
                // وفراغات ميتة وسطها؛ الآيفون كما هو.
                VStack(spacing: 0) { content }
                    .frame(maxWidth: isPadDevice ? 1020 : .infinity)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 110)
            }
        }
        .background(background ?? AnyView(Theme.bg))
        .foregroundColor(Theme.text)
        .tint(Theme.gold)
        .navigationBarHidden(true)
        .onDisappear { state.refreshAll() }
    }
}

/// بطاقة ضوابط داخل شاشة داخلية: صفوف مفصولة بخطوط.
struct SettingsCard<Content: View>: View {
    var fill: Color = Theme.card
    var compact: Bool = false
    var stretch: Bool = false
    @ViewBuilder let content: Content
    var body: some View {
        // compact لشاشة الطقس: بطاقة أصغر وهوامش أوسع حتى تبان
        // خلفية الطقس المتكيفة فوق البطاقات وبينها وحولها.
        // stretch: بطاقات بجانب بعض بنفس الارتفاع على الشاشات الكبيرة.
        VStack(alignment: .leading, spacing: compact ? 8 : 12) { content }
            .frame(maxWidth: .infinity,
                   maxHeight: stretch ? .infinity : nil,
                   alignment: .topLeading)
            .androidCard(fill: fill,
                         innerH: compact ? 12 : 16,
                         innerV: compact ? 10 : 14,
                         outerH: compact ? 24 : 14,
                         outerV: compact ? 9 : 7)
    }
}

struct LocationSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("الموقع والدولة 📍", "Location & country 📍")) {
            SettingsCard {
                Toggle(isOn: $state.useGPS) {
                    Text(state.t("استخدام موقعي الحالي (GPS) للمواقيت والقبلة",
                                 "Use my current location (GPS) for times and qibla"))
                        .font(.system(size: fs(17)))
                }
                    .onChange(of: state.useGPS) { on in
                        if on { LocationService.shared.requestOnce() }
                    }
                Text(state.t("GPS مفعّل افتراضيًا: عند منح إذن الموقع يتعرف التطبيق على مدينتك ومنطقتك الزمنية تلقائيًا دون اختيار. واختيار مدينة يدويًا يوقف GPS ويبقى اختيارك.",
                             "GPS is on by default: when location permission is granted, the app detects your city and time zone automatically. Choosing a city manually turns GPS off and keeps your choice."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                Divider().background(Theme.stroke)
                NavigationLink {
                    CityPickerView()
                } label: {
                    HStack {
                        Text(state.t("اختيار المدينة", "Choose city"))
                            .font(.system(size: fs(17)))
                        Spacer()
                        Text(state.city).font(.system(size: fs(17)))
                            .foregroundColor(Theme.muted)
                        Text(state.english ? "›" : "‹")
                            .font(.system(size: fs(22), weight: .bold))
                            .foregroundColor(Theme.gold)
                    }
                }
                .buttonStyle(.plain)
                Divider().background(Theme.stroke)
                Picker(selection: $state.methodID) {
                    Text(state.t("تلقائي حسب الدولة (\(state.method.name))",
                                 "Automatic by country (\(state.method.name))")).tag("")
                    ForEach(PrayerCalc.methods) { Text($0.name).tag($0.id) }
                } label: {
                    Text(state.t("طريقة الحساب", "Calculation method"))
                        .font(.system(size: fs(17)))
                }
                .font(.system(size: fs(17)))
                Picker(selection: $state.asrOverride) {
                    Text(state.t("حسب الطريقة", "By method")).tag(0)
                    Text(state.t("ظل واحد (الجمهور)", "One shadow")).tag(1)
                    Text(state.t("ظلان (حنفي)", "Two shadows (Hanafi)")).tag(2)
                } label: {
                    Text(state.t("العصر", "Asr")).font(.system(size: fs(17)))
                }
                .font(.system(size: fs(17)))
                Stepper(value: $state.hijriAdjust, in: -1...1) {
                    Text(state.t("تعديل الهجري: \(state.hijriAdjust) يوم",
                                 "Hijri adjustment: \(state.hijriAdjust) day"))
                        .font(.system(size: fs(17)))
                }
            }
        }
    }
}

/// شاشة الطقس شبه المفصّلة (بطلب عمر 2026-12-30، آيفون فقط):
/// الحالة والمحسوسة والرطوبة والرياح وأعلى/أدنى اليوم
/// والشروق/الغروب وساعات وأيام قادمة مختصرة، بنفس بطاقات
/// التطبيق. اسم المدينة يظهر هنا عادي. بدون إنترنت: آخر
/// بيانات محفوظة مع وقتها، وإلا رسالة لطيفة.
struct WeatherSettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var weather: WeatherInfo? = nil
    @State private var loading = false
    @State private var tried = false

    var body: some View {
        SettingsScreen(title: state.t("الطقس 🌤️", "Weather 🌤️"),
                       background: AnyView(WeatherBackground(weather: weather))) {
            // مساحة علوية تُظهر خلفية الطقس قبل أول بطاقة
            Color.clear.frame(height: isPadDevice ? 18 : 44)
            if let w = weather {
                if isPadDevice {
                    // الشاشات الكبيرة: الحالة والأيام بجانب بعض
                    // بنفس الارتفاع، والساعات صف متساوٍ يملأ
                    // العرض، بدل بطاقات ممتدة وفراغات كبيرة.
                    HStack(alignment: .top, spacing: 0) {
                        currentCard(w)
                        if let days = w.days, !days.isEmpty { daysCard(days) }
                    }
                    if let hours = w.hours, !hours.isEmpty { hoursCard(hours) }
                } else {
                    currentCard(w)
                    if let hours = w.hours, !hours.isEmpty { hoursCard(hours) }
                    if let days = w.days, !days.isEmpty { daysCard(days) }
                }
                SettingsCard(fill: Theme.card.opacity(0.66), compact: true) {
                    Text(state.t("آخر تحديث: \(timeText(w.fetchedAt)) — الطقس يتعرف على موقع/مدينة الصلاة تلقائيًا.",
                                 "Last updated: \(timeText(w.fetchedAt)) — weather follows your prayer location automatically."))
                        .font(.system(size: fs(12))).foregroundColor(Theme.muted)
                    AndroidButton(title: loading
                                  ? state.t("جارٍ التحديث…", "Updating…")
                                  : state.t("تحديث الطقس", "Refresh weather")) {
                        Task { await load(force: true) }
                    }
                    .disabled(loading)
                    .opacity(loading ? 0.5 : 1)
                }
            } else {
                SettingsCard(fill: Theme.card.opacity(0.66), compact: true) {
                    Text(loading || !tried
                         ? state.t("جارٍ جلب الطقس…", "Loading weather…")
                         : state.t("ما قدرنا نجلب الطقس الحين، تأكد من الإنترنت وحاول مرة ثانية.",
                                   "Couldn't load weather now; check your connection and try again."))
                        .font(.system(size: fs(16))).foregroundColor(Theme.muted)
                    if tried && !loading {
                        AndroidButton(title: state.t("حاول مرة ثانية", "Try again"), gold: true) {
                            Task { await load(force: true) }
                        }
                    }
                }
            }
            Color.clear.frame(height: isPadDevice ? 14 : 36)
        }
        .task { await load(force: false) }
    }

    private func load(force: Bool) async {
        if loading { return }
        loading = true
        weather = WeatherStore.displayable(lat: state.lat, lng: state.lng)
            ?? state.weather
        await WeatherStore.refreshIfNeeded(lat: state.lat, lng: state.lng,
                                           force: force)
        weather = WeatherStore.displayable(lat: state.lat, lng: state.lng)
            ?? weather
        state.refreshWeather()
        loading = false
        tried = true
    }

    private func currentCard(_ w: WeatherInfo) -> some View {
        SettingsCard(fill: Theme.card.opacity(0.66), compact: true,
                     stretch: isPadDevice) {
            HStack(spacing: 12) {
                Text(WeatherText.emoji(code: w.code, isDay: w.isDay))
                    .font(.system(size: fs(40)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(w.temp.rounded()))°")
                        .font(.system(size: fs(36), weight: .bold))
                        .foregroundColor(Theme.gold)
                    Text(WeatherText.desc(code: w.code, english: state.english))
                        .font(.system(size: fs(16), weight: .bold))
                    Text("📍 \(state.city)")
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            Divider().background(Theme.stroke)
            if let f = w.feelsLike {
                row(state.t("المحسوسة", "Feels like"), "\(Int(f.rounded()))°")
            }
            if let today = w.days?.first {
                row(state.t("أعلى / أدنى اليوم", "Today high / low"),
                    "\(Int(today.maxTemp.rounded()))° / \(Int(today.minTemp.rounded()))°")
            }
            if let h = w.humidity {
                row(state.t("الرطوبة", "Humidity"), "\(h)%")
            }
            if w.windSpeed != nil {
                row(state.t("الرياح", "Wind"), windText(w))
            }
            if let today = w.days?.first,
               let rise = today.sunrise, let set = today.sunset {
                row(state.t("الشروق / الغروب", "Sunrise / sunset"),
                    "\(timeText(rise)) / \(timeText(set))")
            }
        }
    }

    private func windText(_ w: WeatherInfo) -> String {
        var wind = "\(Int((w.windSpeed ?? 0).rounded())) \(state.t("كم/س", "km/h"))"
        if let wd = w.windDirection {
            wind += " " + WeatherText.windDirection(
                degrees: wd, english: state.english)
        }
        return wind
    }

    private func hoursCard(_ allHours: [WeatherHour]) -> some View {
        // «الساعات القادمة» تبدأ من الساعة التالية، لا الحالية
        let hours = Array(allHours.filter { $0.date > Date() }.prefix(8))
        return SettingsCard(fill: Theme.card.opacity(0.66), compact: true) {
            Text(state.t("الساعات القادمة", "Next hours"))
                .font(.system(size: fs(16), weight: .bold))
                .foregroundColor(Theme.gold)
            if isPadDevice {
                HStack(spacing: 8) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { _, h in
                        hourCell(h)
                    }
                }
                .padding(.horizontal, 4).padding(.vertical, 2)
            } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { _, h in
                        VStack(spacing: 4) {
                            Text(hourText(h.date))
                                .font(.system(size: fs(13)))
                                .foregroundColor(Theme.muted)
                                .lineLimit(1)
                            Text(WeatherText.emoji(code: h.code, isDay: h.isDay))
                                .font(.system(size: fs(18)))
                            Text("\(Int(h.temp.rounded()))°")
                                .font(.system(size: fs(14), weight: .bold))
                        }
                        .frame(minWidth: 54)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(Theme.card2.opacity(0.72))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(Theme.stroke, lineWidth: 1))
                        .cornerRadius(14)
                    }
                }
                .padding(.horizontal, 4).padding(.vertical, 2)
            }
            }
        }
    }

    private func hourCell(_ h: WeatherHour) -> some View {
        VStack(spacing: 4) {
            Text(hourText(h.date))
                .font(.system(size: fs(13)))
                .foregroundColor(Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(WeatherText.emoji(code: h.code, isDay: h.isDay))
                .font(.system(size: fs(22)))
            Text("\(Int(h.temp.rounded()))°")
                .font(.system(size: fs(15), weight: .bold))
        }
        .frame(maxWidth: .infinity,
               minHeight: 96 * max(1, appFontScale),
               maxHeight: 96 * max(1, appFontScale))
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(Theme.card2.opacity(0.72))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(Theme.stroke, lineWidth: 1))
        .cornerRadius(14)
    }

    private func daysCard(_ allDays: [WeatherDay]) -> some View {
        // «الأيام القادمة» من الغد، واليوم الحالي في بطاقته أعلى
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = state.timeZone
        let todayStart = cal.startOfDay(for: Date())
        let days = Array(allDays.filter { $0.date > todayStart }.prefix(5))
        return SettingsCard(fill: Theme.card.opacity(0.66), compact: true,
                     stretch: isPadDevice) {
            Text(state.t("الأيام القادمة", "Next days"))
                .font(.system(size: fs(16), weight: .bold))
                .foregroundColor(Theme.gold)
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                HStack(spacing: 10) {
                    Text(dayText(d.date))
                        .font(.system(size: fs(14.5), weight: .bold))
                        .frame(minWidth: fs(90), alignment: .leading)
                    Text(WeatherText.emoji(code: d.code, isDay: true))
                        .font(.system(size: fs(20)))
                    Text(WeatherText.desc(code: d.code, english: state.english))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("\(Int(d.maxTemp.rounded()))° / \(Int(d.minTemp.rounded()))°")
                        .font(.system(size: fs(14.5), weight: .bold))
                        .foregroundColor(Theme.gold)
                }
                .frame(minHeight: isPadDevice ? 42 : nil)
                if i < days.count - 1 { Divider().background(Theme.stroke) }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: fs(14.5)))
            Spacer(minLength: 0)
            Text(value).font(.system(size: fs(14.5), weight: .bold))
                .foregroundColor(Theme.gold)
        }
        .frame(minHeight: isPadDevice ? 36 : nil)
    }

    private func timeText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.timeZone = state.timeZone
        f.dateFormat = "h:mm a"
        return f.string(from: d)
    }
    private func hourText(_ d: Date) -> String { timeText(d) }
    private func dayText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = state.timeZone
        f.dateFormat = "EEEE"
        return f.string(from: d)
    }
}


/// خلفية شاشة الطقس حسب الحالة والوقت (اقتراح عمر): تدرجات
/// ورسومات مرسومة داخل التطبيق، هادئة، والنص فوق بطاقات
/// شبه شفافة يبقى واضحًا. لشاشة الطقس فقط.
struct WeatherBackground: View {
    let weather: WeatherInfo?
    private var scene: String {
        guard let w = weather else { return "cloud" }
        switch w.code {
        case 45, 48: return "fog"
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99:
            return "rain"
        case 71, 73, 75, 77, 85, 86: return "snow"
        default: break
        }
        if !w.isDay { return "night" }
        if (w.windSpeed ?? 0) >= 30 { return "wind" }
        if w.code == 3 { return "cloud" }
        if w.code == 2 { return "partly" }
        return "sun"
    }
    private var colors: [Color] {
        switch scene {
        case "sun": return [Color(red: 0.10, green: 0.28, blue: 0.45),
                            Color(red: 0.35, green: 0.45, blue: 0.42),
                            Color(red: 0.45, green: 0.34, blue: 0.18)]
        case "partly": return [Color(red: 0.12, green: 0.25, blue: 0.40),
                               Color(red: 0.30, green: 0.36, blue: 0.38),
                               Color(red: 0.36, green: 0.28, blue: 0.17)]
        case "wind": return [Color(red: 0.10, green: 0.30, blue: 0.38),
                             Color(red: 0.24, green: 0.40, blue: 0.40),
                             Color(red: 0.30, green: 0.30, blue: 0.20)]
        case "rain": return [Color(red: 0.08, green: 0.14, blue: 0.26),
                             Color(red: 0.16, green: 0.24, blue: 0.34),
                             Color(red: 0.20, green: 0.20, blue: 0.22)]
        case "fog": return [Color(red: 0.22, green: 0.24, blue: 0.26),
                            Color(red: 0.32, green: 0.32, blue: 0.30),
                            Color(red: 0.30, green: 0.26, blue: 0.20)]
        case "snow": return [Color(red: 0.16, green: 0.24, blue: 0.38),
                             Color(red: 0.34, green: 0.42, blue: 0.52),
                             Color(red: 0.42, green: 0.40, blue: 0.36)]
        case "night": return [Color(red: 0.03, green: 0.05, blue: 0.16),
                              Color(red: 0.08, green: 0.12, blue: 0.28),
                              Color(red: 0.16, green: 0.13, blue: 0.16)]
        default: return [Color(red: 0.14, green: 0.20, blue: 0.30),
                         Color(red: 0.28, green: 0.32, blue: 0.36),
                         Color(red: 0.32, green: 0.26, blue: 0.18)]
        }
    }
    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top,
                           endPoint: .bottom)
            Canvas { ctx, size in
                let w = size.width, h = size.height
                func ellipse(_ x: CGFloat, _ y: CGFloat, _ ew: CGFloat,
                             _ eh: CGFloat, _ c: Color) {
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y,
                                                    width: ew, height: eh)),
                             with: .color(c))
                }
                func cloud(_ cx: CGFloat, _ cy: CGFloat, _ s: CGFloat,
                           _ c: Color) {
                    ellipse(cx - 55*s, cy - 16*s, 110*s, 36*s, c)
                    ellipse(cx - 34*s, cy - 34*s, 62*s, 44*s, c)
                    ellipse(cx + 2*s, cy - 28*s, 56*s, 38*s, c)
                }
                let cloudC = Color.white.opacity(scene == "rain" ? 0.16 : 0.22)
                switch scene {
                case "sun", "partly", "wind":
                    // شمس بأشعة هادئة أعلى الشاشة
                    let cx = w * 0.78, cy = h * 0.13, r: CGFloat = 34
                    for i in 0..<12 {
                        let a = Double(i) * Double.pi / 6
                        var p = Path()
                        p.move(to: CGPoint(x: cx + CGFloat(cos(a)) * (r + 8),
                                           y: cy + CGFloat(sin(a)) * (r + 8)))
                        p.addLine(to: CGPoint(x: cx + CGFloat(cos(a)) * (r + 22),
                                              y: cy + CGFloat(sin(a)) * (r + 22)))
                        ctx.stroke(p, with: .color(Color.yellow.opacity(0.55)),
                                   style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    }
                    ellipse(cx - r, cy - r, 2*r, 2*r, Color.yellow.opacity(0.85))
                    if scene != "sun" {
                        cloud(w * 0.30, h * 0.16, 1.0, cloudC)
                        cloud(w * 0.68, h * 0.30, 0.8, cloudC.opacity(0.8))
                    }
                    if scene == "wind" {
                        for i in 0..<5 {
                            let y = h * (0.34 + CGFloat(i) * 0.09)
                            var p = Path()
                            p.move(to: CGPoint(x: w * 0.08, y: y))
                            p.addCurve(to: CGPoint(x: w * 0.92, y: y - 14),
                                       control1: CGPoint(x: w * 0.38, y: y - 26),
                                       control2: CGPoint(x: w * 0.62, y: y + 10))
                            ctx.stroke(p, with: .color(Color.white.opacity(0.35)),
                                       style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        }
                    }
                case "night":
                    // هلال ونجوم
                    let cx = w * 0.78, cy = h * 0.13, r: CGFloat = 30
                    ctx.drawLayer { layer in
                        layer.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r,
                                                          width: 2*r, height: 2*r)),
                                   with: .color(Color(red: 0.96, green: 0.90, blue: 0.70)))
                        layer.blendMode = .destinationOut
                        layer.fill(Path(ellipseIn: CGRect(x: cx - r + 16, y: cy - r - 8,
                                                          width: 2*r, height: 2*r)),
                                   with: .color(.black))
                    }
                    for i in 0..<40 {
                        let x = CGFloat((i * 97) % 100) / 100 * w
                        let y = CGFloat((i * 57) % 55) / 100 * h
                        let sr: CGFloat = i % 5 == 0 ? 2.2 : 1.2
                        ellipse(x, y, sr, sr, Color.white.opacity(0.75))
                    }
                    cloud(w * 0.28, h * 0.24, 0.9, Color.white.opacity(0.10))
                case "rain":
                    cloud(w * 0.32, h * 0.13, 1.15, cloudC)
                    cloud(w * 0.74, h * 0.20, 0.95, cloudC.opacity(0.85))
                    for i in 0..<46 {
                        let x = CGFloat((i * 83) % 100) / 100 * w
                        let y = CGFloat((i * 61) % 80) / 100 * h + h * 0.16
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: y))
                        p.addLine(to: CGPoint(x: x - 5, y: y + 18))
                        ctx.stroke(p, with: .color(Color(red: 0.65, green: 0.80, blue: 1.0).opacity(0.55)),
                                   style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                case "snow":
                    cloud(w * 0.36, h * 0.13, 1.1, cloudC)
                    for i in 0..<50 {
                        let x = CGFloat((i * 89) % 100) / 100 * w
                        let y = CGFloat((i * 67) % 85) / 100 * h + h * 0.12
                        let sr: CGFloat = i % 4 == 0 ? 4 : 2.4
                        ellipse(x, y, sr, sr, Color.white.opacity(0.8))
                    }
                case "fog":
                    for i in 0..<7 {
                        let y = h * (0.14 + CGFloat(i) * 0.11)
                        ellipse(w * 0.04, y, w * 0.92, 20,
                                Color.white.opacity(0.13))
                    }
                default: // غائم
                    cloud(w * 0.30, h * 0.14, 1.15, cloudC)
                    cloud(w * 0.74, h * 0.24, 0.95, cloudC.opacity(0.85))
                    cloud(w * 0.42, h * 0.36, 0.8, cloudC.opacity(0.7))
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct AdhanSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("صوت الأذان 🔊", "Adhan sound 🔊")) {
            SettingsCard {
                Toggle(isOn: $state.adhanSound) {
                    Text(state.t("صوت الأذان", "Adhan sound"))
                        .font(.system(size: fs(17)))
                }
                Divider().background(Theme.stroke)
                Picker(selection: $state.voice) {
                    Text("سلمان العتيبي").tag("salman")
                    Text("فاروق خضراوي").tag("farouk")
                } label: {
                    Text(state.t("صوت المؤذن", "Muezzin voice"))
                        .font(.system(size: fs(17)))
                }
                .font(.system(size: fs(17)))
                Toggle(isOn: $state.fullAdhan) {
                    Text(state.t("الأذان الكامل (الافتراضي التكبير فقط)",
                                 "Full adhan (default takbir only)"))
                        .font(.system(size: fs(17)))
                }
                Text(state.t("الإشعار بصوت تكبير قصير. إذا فتحت الإشعار أو التطبيق مفتوح يكمل الأذان داخل التطبيق ويُقفل بزر رفع أو خفض الصوت.",
                             "Notification plays a short takbir. Opening it, or having the app open, continues the adhan in-app; volume buttons stop it."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                AndroidButton(title: state.t("تجربة الأذان", "Test adhan")) {
                    AdhanPlayer.shared.play(state: state, prayerIndex: 0)
                }
            }
        }
    }
}

struct IqamaSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("مدة الإقامة", "Iqama wait")) {
            SettingsCard {
                ForEach(Array(PrayerCalc.prayers.enumerated()), id: \.offset) { order, idx in
                    Stepper(value: Binding(get: { state.iqama[order] },
                                           set: { state.iqama[order] = $0 }),
                            in: 0...90) {
                        Text("\(state.prayerCardName(idx, on: Date())): \(state.iqama[order]) \(state.t("دقيقة", "min"))")
                            .font(.system(size: fs(17)))
                    }
                    if order < PrayerCalc.prayers.count - 1 {
                        Divider().background(Theme.stroke)
                    }
                }
            }
        }
    }
}

struct FajrSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("منبه الفجر ⏰", "Fajr alarm ⏰")) {
            SettingsCard {
                Toggle(isOn: $state.fajrAlarmEnabled) {
                    Text(state.t("منبه قبل الفجر", "Alarm before Fajr"))
                        .font(.system(size: fs(17)))
                }
                Divider().background(Theme.stroke)
                Stepper(value: $state.fajrAlarmMinutes, in: 1...120) {
                    Text(state.t("قبل الفجر بـ\(state.fajrAlarmMinutes) دقائق",
                                 "\(state.fajrAlarmMinutes) min before Fajr"))
                        .font(.system(size: fs(17)))
                }
            }
        }
    }
}

/// تذكير الصامت (آيفون فقط): آيفون لا يقبل الصامت التلقائي،
/// فتذكير خارجي بعد الأذان بنصف دقيقة لوضع الجوال صامتًا
/// (بدون صوت)، وبعد الأذان بنصف ساعة لإرجاعه عامًا (بصوت
/// الإشعار العادي). مفعّل افتراضيًا ويُوقف من هنا.
struct SilentReminderSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("تذكير الصامت 🔕", "Silent reminder 🔕")) {
            SettingsCard {
                Toggle(isOn: $state.silentReminderEnabled) {
                    Text(state.t("تذكير الصامت", "Silent reminder"))
                        .font(.system(size: fs(17), weight: .bold))
                }
                Divider().background(Theme.stroke)
                Text(state.t("بعد الأذان بنص دقيقة يجيك إشعار بدون صوت: «لا تنسى تحط الجوال صامت»، وبعد الأذان بنص ساعة إشعار بصوت عادي: «لا تنسى ترجع الجوال عام». لكل صلاة من الصلوات الخمس.",
                             "Half a minute after the adhan, a silent notification: \u{201C}Don't forget to silence your phone\u{201D}; half an hour after the adhan, a normal-sound notification: \u{201C}Don't forget to unsilence your phone\u{201D}. For each of the five prayers."))
                    .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                Text(state.t("آيفون ما يقبل الصامت التلقائي، فهذا تذكير بس وما يغيّر صوت جوالك بنفسه.",
                             "iPhone does not allow automatic silencing; this only reminds you and does not change your phone's sound itself."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                Divider().background(Theme.stroke)
                Text(state.t("هذه الميزة حصرية في تطبيق المؤذن، ويُمنع نسخها أو أخذها لتطبيق آخر إلا بإذن من المطوّر.",
                             "This feature is exclusive to the AlMuadhin app; copying it or taking it for another app is prohibited except with the developer’s permission."))
                    .font(.system(size: fs(14), weight: .bold))
                    .foregroundColor(Theme.gold)
            }
        }
    }
}

struct InterfaceSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("تخصيص الواجهة 🎨", "Customize interface 🎨")) {
            SettingsCard {
                ColorRow(title: state.t("لون التمييز", "Accent color"),
                         hex: $state.accentHex)
                Divider().background(Theme.stroke)
                BgColorRow(hex: $state.bgHex)
                Divider().background(Theme.stroke)
                Toggle(isOn: $state.showDuha) {
                    Text(state.t("إظهار بطاقة الضحى", "Show Duha card")).font(.system(size: fs(17)))
                }
                Toggle(isOn: $state.showHomeCards) {
                    Text(state.t("إظهار بطاقتي الأذكار والأيام البيض", "Show adhkar/white-days cards"))
                        .font(.system(size: fs(17)))
                }
                Toggle(isOn: $state.showGregorian) {
                    Text(state.t("إظهار التاريخ الميلادي", "Show Gregorian date")).font(.system(size: fs(17)))
                }
                Divider().background(Theme.stroke)
                Toggle(isOn: $state.customHeader) {
                    Text(state.t("لون رأس مخصص", "Custom header color"))
                        .font(.system(size: fs(17)))
                }
                if state.customHeader {
                    ColorRow(title: state.t("لون الرأس", "Header color"),
                             hex: $state.headerHex)
                } else {
                    Text(state.t("الرأس نهاري هادئ من الشروق وليلي من المغرب.",
                                 "Header is calm daylight from sunrise, night from Maghrib."))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                }
            }
        }
    }
}

struct ColorRow: View {
    let title: String
    @Binding var hex: String
    private let presets = ["#C9AD7A", "#D9A441", "#F5F0E6", "#7FB3E8", "#6FCF97", "#B79CED", "#F0A6C0", "#6FD3D0"]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: fs(17)))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8),
                      spacing: 6) {
                ForEach(presets, id: \.self) { p in
                    Circle().fill(Color(hex: p))
                        .frame(maxWidth: fs(34), maxHeight: fs(34))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay(Circle().stroke(Color.primary, lineWidth: hex == p ? 2 : 0))
                        .onTapGesture { hex = p }
                }
            }
        }
    }
}

struct BgColorRow: View {
    @EnvironmentObject var state: AppState
    @Binding var hex: String
    private let presets = ["#140E08", "#0B1220", "#101A12", "#1A1024", "#201408", "#0E1A1A"]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.t("لون الخلفية", "Background color")).font(.system(size: fs(17)))
            HStack(spacing: 6) {
                ForEach(presets, id: \.self) { p in
                    Circle().fill(Color(hex: p))
                        .frame(maxWidth: fs(34), maxHeight: fs(34))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay(Circle().stroke(Color.primary,
                                                 lineWidth: (hex.isEmpty ? "#140E08" : hex) == p ? 2 : 0))
                        .onTapGesture { hex = p == "#140E08" ? "" : p }
                }
            }
        }
    }
}

/// اختيار المدينة يدويًا: دولة ← منطقة ← مدينة، مثل
/// أندرويد. البحث عن مدينة مباشرة يبقى، ودولة بلا مناطق
/// تنتقل لمدنها مباشرة، و«كل المدن» تبقي مدن الدولة كلها
/// في المتناول. الاختيار يوقف GPS ويبقى محفوظًا.
struct CityPickerView: View {
    @EnvironmentObject var state: AppState
    @State private var query = ""
    @State private var country: Country? = nil
    @State private var region: Region? = nil
    @State private var allCities = false
    var body: some View {
        List {
            if !query.isEmpty {
                ForEach(PlacesData.search(query)) { place in
                    Button { choose(place) } label: { placeRow(place) }
                }
            } else if let country {
                let countryRegions = PlacesData.regions(country: country.code)
                if region == nil && !allCities && !countryRegions.isEmpty {
                    backRow { self.country = nil }
                    Button { allCities = true } label: {
                        Text(state.t("كل المدن", "All cities"))
                            .font(.system(size: fs(17), weight: .bold))
                    }
                    ForEach(countryRegions) { r in
                        Button { region = r } label: {
                            HStack {
                                Text(r.name).font(.system(size: fs(17)))
                                Spacer()
                                Text(state.english ? "›" : "‹")
                                    .font(.system(size: fs(22), weight: .bold))
                                    .foregroundColor(Theme.gold)
                            }
                        }
                    }
                } else {
                    backRow {
                        if countryRegions.isEmpty { self.country = nil }
                        region = nil; allCities = false
                    }
                    // كل المدن بلا قصّ صامت: القائمة كسولة
                    // التمرير والبحث أعلى يوصل لأي مدينة
                    let cityList = PlacesData.places(country: country.code,
                                                     region: region?.code)
                    Text(state.t("\(arabicNum(cityList.count)) مدينة — مرّر أو ابحث للوصول لأي مدينة",
                                 "\(cityList.count) cities — scroll or search to reach any city"))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                    ForEach(cityList) { place in
                        Button { choose(place) } label: { placeRow(place) }
                    }
                }
            } else {
                ForEach(PlacesData.countries) { c in
                    Button {
                        country = c; region = nil; allCities = false
                    } label: {
                        HStack {
                            Text(state.english ? c.nameEn : c.nameAr)
                                .font(.system(size: fs(17)))
                            Spacer()
                            Text(state.english ? "›" : "‹")
                                .font(.system(size: fs(22), weight: .bold))
                                .foregroundColor(Theme.gold)
                        }
                    }
                }
            }
        }
        .font(.system(size: fs(17)))
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .foregroundColor(Theme.text)
        .tint(Theme.gold)
        .searchable(text: $query, prompt: state.t("ابحث عن مدينة", "Search city"))
        .navigationTitle(title)
        .onAppear { PlacesData.loadIfNeeded() }
    }
    private var title: String {
        if let region { return region.name }
        if let country {
            return state.english ? country.nameEn : country.nameAr
        }
        return state.t("الدولة", "Country")
    }
    private func backRow(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(state.t("↩ رجوع", "↩ Back"))
                .font(.system(size: fs(17), weight: .bold))
                .foregroundColor(Theme.gold)
        }
    }
    private func placeRow(_ p: Place) -> some View {
        HStack {
            Text(state.english ? p.nameEn : p.nameAr)
                .font(.system(size: fs(17)))
            Spacer()
            Text(p.tz).font(.system(size: fs(12))).foregroundColor(Theme.muted)
        }
    }
    private func choose(_ p: Place) {
        state.useGPS = false
        state.city = state.english ? p.nameEn : p.nameAr
        state.lat = p.lat; state.lng = p.lng
        state.timeZoneID = p.tz; state.countryCode = p.country
        state.refreshAll()
    }
}

struct WidgetsSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("الويدجت وألوانها 🧩", "Widgets & colors 🧩")) {
            SettingsCard {
                Text(state.t("أضف الويدجت من الشاشة الرئيسية أو شاشة القفل: اضغط مطولًا ثم + وابحث عن المؤذن. لونها يتبع لون التمييز.",
                             "Add widgets from Home or Lock Screen: long-press, tap +, search AlMuadhin. Their color follows the accent color."))
                    .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                ColorRow(title: state.t("لون التمييز والويدجت", "Accent & widget color"),
                         hex: $state.accentHex)
            }
        }
    }
}

struct PermissionsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        SettingsScreen(title: state.t("الأذونات", "Permissions")) {
            SettingsCard {
                Text(state.t("الإشعارات لازمة للأذان والإقامة ومنبه الفجر، والموقع للمواقيت والقبلة تلقائيًا.",
                             "Notifications are needed for adhan, iqama and Fajr alarm; location for automatic times and qibla."))
                    .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                AndroidButton(title: state.t("طلب إذن الإشعارات", "Request notifications"), gold: true) {
                    NotificationScheduler.shared.requestAuthorization()
                }
                AndroidButton(title: state.t("طلب إذن الموقع", "Request location")) {
                    LocationService.shared.requestOnce()
                }
                AndroidButton(title: state.t("فتح إعدادات آيفون", "Open iPhone Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
    }
}

struct FeedbackView: View {
    @EnvironmentObject var state: AppState
    @State private var note = ""
    @State private var sending = false
    @State private var result: String? = nil
    @State private var failed = false
    @State private var generation = 0
    var body: some View {
        SettingsScreen(title: state.t("الملاحظات 📝", "Feedback 📝")) {
            SettingsCard {
                Text(state.t("اكتب ملاحظتك أو المشكلة اللي واجهتك، وتوصلنا بدون ما يظهر عنوان. يُرفق موديل الجهاز ونسخة التطبيق تلقائيًا.",
                             "Write your note or problem; it reaches us privately. Device model and app version are attached automatically."))
                    .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                TextEditor(text: $note)
                    .font(.system(size: fs(17)))
                    .frame(minHeight: 160)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Theme.card2)
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(Theme.stroke, lineWidth: 1))
                    .cornerRadius(10)
                AndroidButton(title: sending
                              ? state.t("جارٍ الإرسال…", "Sending…")
                              : state.t("إرسال", "Send"),
                              gold: true) {
                    send()
                }
                .disabled(sending || note.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(sending || note.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                if let result {
                    Text(result).font(.system(size: fs(15))).foregroundColor(Theme.gold)
                }
                if failed {
                    AndroidButton(title: state.t("إعادة المحاولة", "Retry")) { send() }
                }
            }
        }
    }
    private func send() {
        sending = true; result = nil; failed = false
        generation += 1
        let gen = generation
        FeedbackService.send(note: note) { ok in
            sending = false
            if ok {
                note = ""
                result = state.t("وصلتنا ملاحظتك، شكرًا لك", "Received, thank you")
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if generation == gen { result = nil }
                }
            } else {
                failed = true
                result = state.t("ما وصلت، تأكد من الإنترنت وحاول مرة ثانية",
                                 "Failed; check connection and retry")
            }
        }
    }
}

struct AboutView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openURL) private var openURL
    @State private var showKFGQPCNotice = false
    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }
    var body: some View {
        SettingsScreen(title: state.t("عن التطبيق", "About")) {
            SettingsCard {
                CreditView()
                Text(state.t("النسخة \(version)", "Version \(version)"))
                    .font(.system(size: fs(17)))
            }
            SettingsCard {
                Text(state.t("المصادر", "Sources"))
                    .font(.system(size: fs(17), weight: .bold)).foregroundColor(Theme.gold)
                // إسناد نص المصحف وخطّه لمجمع الملك فهد كما
                // أندرويد تمامًا: سطر قابل للضغط يعرض إشعار
                // المصدر والرخصة الكامل (KFGQPC-NOTICE.txt)
                // مع زر موقع المجمع.
                Button { showKFGQPCNotice = true } label: {
                    Text(state.t("نص المصحف وخطّه: مجمع الملك فهد لطباعة المصحف الشريف (qurancomplex.gov.sa)",
                                 "Quran text and font: King Fahd Glorious Quran Printing Complex (qurancomplex.gov.sa)"))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Text(state.t("بيانات المدن GeoNames بترخيص CC BY 4.0، وأسماء الدول العربية من Unicode CLDR.",
                             "City data GeoNames CC BY 4.0; Arabic country names from Unicode CLDR."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                Text(state.t("الفتاوى تُعرض مباشرة من المواقع الرسمية مع رابط الأصل، ولا تُنسخ داخل التطبيق.",
                             "Fatwas are displayed directly from official sites with original links."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                Text(state.t("التأكد من صحة الحديث: يُجلب مباشرة من hdith.com وأصل الأحكام من الدرر السنية dorar.net، ولا تُحفظ النتائج داخل التطبيق.",
                             "Hadith authenticity check: fetched live from hdith.com; verdicts originate from Dorar (dorar.net) and results are not stored in the app."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
            }
            SettingsCard {
                Text(state.t("حدود آيفون", "iPhone limits"))
                    .font(.system(size: fs(17), weight: .bold)).foregroundColor(Theme.gold)
                Text(state.t("صوت إشعار الأذان تكبير قصير (حد آبل 30 ثانية). الأذان الكامل يعمل داخل التطبيق إذا فتحته، ويُقفل بزر الصوت.",
                             "Notification adhan is a short takbir (Apple 30s limit). Full adhan plays in-app and volume buttons stop it."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
            }
        }
        .sheet(isPresented: $showKFGQPCNotice) {
            VStack(alignment: .leading, spacing: 12) {
                Text(state.t("مصدر نص المصحف وخطّه",
                             "Quran text and font source"))
                    .font(.system(size: fs(20), weight: .bold))
                    .foregroundColor(Theme.gold)
                ScrollView {
                    Text(Self.kfgqpcNotice)
                        .font(.system(size: fs(14)))
                        .foregroundColor(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                AndroidButton(title: state.t("موقع مجمع الملك فهد 🌐",
                                             "KFGQPC website 🌐")) {
                    if let u = URL(string: "https://qurancomplex.gov.sa") {
                        openURL(u)
                    }
                }
                AndroidButton(title: state.t("حسنًا", "OK")) {
                    showKFGQPCNotice = false
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: .topLeading)
            .background(Theme.bg)
            .environment(\.layoutDirection,
                         state.english ? .leftToRight : .rightToLeft)
        }
    }

    /// إشعار مصدر نص المصحف وخطّه ورخصتهما كما هو في
    /// KFGQPC-NOTICE.txt المضمّن (نفس ملف أندرويد/هواوي).
    private static var kfgqpcNotice: String {
        if let url = Bundle.main.url(forResource: "KFGQPC-NOTICE",
                                     withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return "تعذّرت قراءة إشعار الحقوق"
    }
}

/// صوت القارئ (آيفون فقط، تجربة المصحف الصوتي): اختيار قارئ
/// المصحف الصوتي والضغط على الآية من قراء MP3Quran الذين
/// عندهم توقيتات آيات رسمية، ويُحفظ الاختيار. الافتراضي
/// خالد الجليل. تغيير القارئ يوقف التشغيل الحالي.
struct ReciterSettingsView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var audio = AudioMushafPlayer.shared
    var body: some View {
        SettingsScreen(title: "صوت القارئ 🎧") {
            SettingsCard {
                Text(state.t("اختر قارئ المصحف الصوتي والضغط على الآية. كلهم مصحف كامل بالبث من MP3Quran ويحتاج إنترنت، والآية تشتغل لحالها وتقف عند نهايتها.",
                             "Choose the reciter for the audio mushaf and tapping an ayah. All are full mushafs streamed from MP3Quran and need internet; an ayah plays alone and stops at its end."))
                    .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                if isPadDevice {
                    // الشاشات الكبيرة: القراء شبكة بطاقات
                    // متساوية تملأ العرض بدل قائمة ممتدة.
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                        GridItem(.flexible(), spacing: 10)],
                              spacing: 10) {
                        ForEach(AudioReciter.all) { r in reciterRow(r, boxed: true) }
                    }
                } else {
                    ForEach(Array(AudioReciter.all.enumerated()), id: \.element.id) { i, r in
                        reciterRow(r, boxed: false)
                        if i < AudioReciter.all.count - 1 {
                            Divider().background(Theme.stroke)
                        }
                    }
                }
            }
        }
    }

    private func reciterRow(_ r: AudioReciter, boxed: Bool) -> some View {
        Button {
            audio.setReciter(r, english: state.english)
        } label: {
            HStack(spacing: 10) {
                Text("🎧").font(.system(size: fs(17)))
                Text(r.nameAr)
                    .font(.system(size: fs(17),
                                  weight: audio.reciterCode == r.code ? .bold : .regular))
                    .foregroundColor(audio.reciterCode == r.code ? Theme.gold : Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if audio.reciterCode == r.code {
                    Text("✓").font(.system(size: fs(20), weight: .bold))
                        .foregroundColor(Theme.gold)
                }
            }
            .contentShape(Rectangle())
            .padding(.horizontal, boxed ? 14 : 0)
            .frame(maxWidth: .infinity,
                   minHeight: boxed ? 68 * max(1, appFontScale) : nil,
                   maxHeight: boxed ? 68 * max(1, appFontScale) : nil,
                   alignment: .leading)
            .padding(.vertical, boxed ? 0 : 4)
            .background(boxed
                ? AnyShapeStyle(audio.reciterCode == r.code ? Theme.soft : Theme.card2)
                : AnyShapeStyle(Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(boxed
                        ? (audio.reciterCode == r.code ? Theme.gold : Theme.stroke)
                        : Color.clear, lineWidth: 1))
            .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }
}
