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
            ScrollView {
                VStack(spacing: 0) {
                    Text(state.t("الإعدادات", "Settings"))
                        .font(.system(size: fs(28), weight: .bold))
                        .foregroundColor(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)

                    languageCard
                    fontCard
                    accessibilityCard

                    ForEach(options) { option in optionRow(option) }

                    CreditView()
                }
                .padding(.bottom, 110)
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
        }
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
        }
        .androidCard()
    }

    // بطاقة أصحاب الهمم في الفهرس كما أندرويد، وسماع المواقيت
    // هنا فقط عند التفعيل
    private var accessibilityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(state.t("أصحاب الهمم ♿", "Accessibility ♿"),
                   isOn: $state.accessibility)
                .font(.system(size: fs(17), weight: .bold))
            Text(state.t("خط أكبر وتباين أعلى وأزرار ومناطق لمس أكبر، وزر سماع المواقيت هنا داخل بطاقة أصحاب الهمم فقط.",
                         "Larger text, higher contrast and bigger buttons and touch areas; hearing the prayer times lives only in this card."))
                .font(.system(size: fs(14))).foregroundColor(Theme.muted)
            if state.accessibility {
                AndroidButton(title: state.t("🔊 سماع المواقيت", "🔊 Hear prayer times")) {
                    SpeechService.speakTimes(state: state)
                }
                AndroidButton(title: state.t("إيقاف السماع", "Stop")) {
                    SpeechService.stop()
                }
                Text(state.t("يوقفه أيضًا زر رفع الصوت أو خفضه.",
                             "The volume buttons also stop it."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
            }
        }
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
                    Text(option.sub)
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Text(state.english ? "›" : "‹")
                    .font(.system(size: fs(26), weight: .bold))
                    .foregroundColor(Theme.gold)
            }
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
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            ScrollView {
                VStack(spacing: 0) { content }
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

/// بطاقة ضوابط داخل شاشة داخلية: صفوف مفصولة بخطوط.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .androidCard()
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
        SettingsScreen(title: state.t("الطقس 🌤️", "Weather 🌤️")) {
            if let w = weather {
                currentCard(w)
                if let hours = w.hours, !hours.isEmpty { hoursCard(hours) }
                if let days = w.days, !days.isEmpty { daysCard(days) }
                SettingsCard {
                    Text(state.t("آخر تحديث: \(timeText(w.fetchedAt)) — الطقس يتعرف على موقع/مدينة الصلاة تلقائيًا.",
                                 "Last updated: \(timeText(w.fetchedAt)) — weather follows your prayer location automatically."))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                    AndroidButton(title: loading
                                  ? state.t("جارٍ التحديث…", "Updating…")
                                  : state.t("تحديث الطقس", "Refresh weather")) {
                        Task { await load(force: true) }
                    }
                    .disabled(loading)
                    .opacity(loading ? 0.5 : 1)
                }
            } else {
                SettingsCard {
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
        SettingsCard {
            HStack(spacing: 12) {
                Text(WeatherText.emoji(code: w.code, isDay: w.isDay))
                    .font(.system(size: fs(52)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(w.temp.rounded()))°")
                        .font(.system(size: fs(44), weight: .bold))
                        .foregroundColor(Theme.gold)
                    Text(WeatherText.desc(code: w.code, english: state.english))
                        .font(.system(size: fs(18), weight: .bold))
                    Text("📍 \(state.city)")
                        .font(.system(size: fs(15))).foregroundColor(Theme.muted)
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

    private func hoursCard(_ hours: [WeatherHour]) -> some View {
        SettingsCard {
            Text(state.t("الساعات القادمة", "Next hours"))
                .font(.system(size: fs(18), weight: .bold))
                .foregroundColor(Theme.gold)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { _, h in
                        VStack(spacing: 4) {
                            Text(hourText(h.date))
                                .font(.system(size: fs(13)))
                                .foregroundColor(Theme.muted)
                                .lineLimit(1)
                            Text(WeatherText.emoji(code: h.code, isDay: h.isDay))
                                .font(.system(size: fs(24)))
                            Text("\(Int(h.temp.rounded()))°")
                                .font(.system(size: fs(16), weight: .bold))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(Theme.card2)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(Theme.stroke, lineWidth: 1))
                        .cornerRadius(14)
                    }
                }
            }
        }
    }

    private func daysCard(_ days: [WeatherDay]) -> some View {
        SettingsCard {
            Text(state.t("الأيام القادمة", "Next days"))
                .font(.system(size: fs(18), weight: .bold))
                .foregroundColor(Theme.gold)
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                HStack(spacing: 10) {
                    Text(i == 0 ? state.t("اليوم", "Today") : dayText(d.date))
                        .font(.system(size: fs(16), weight: .bold))
                        .frame(minWidth: fs(90), alignment: .leading)
                    Text(WeatherText.emoji(code: d.code, isDay: true))
                        .font(.system(size: fs(20)))
                    Text(WeatherText.desc(code: d.code, english: state.english))
                        .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("\(Int(d.maxTemp.rounded()))° / \(Int(d.minTemp.rounded()))°")
                        .font(.system(size: fs(16), weight: .bold))
                        .foregroundColor(Theme.gold)
                }
                if i < days.count - 1 { Divider().background(Theme.stroke) }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: fs(16)))
            Spacer(minLength: 0)
            Text(value).font(.system(size: fs(16), weight: .bold))
                .foregroundColor(Theme.gold)
        }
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
                        Text("\(state.prayerName(idx)): \(state.iqama[order]) \(state.t("دقيقة", "min"))")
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
                    Text(state.t("الرأس نهاري هادي من الشروق وليلي من المغرب.",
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

struct CityPickerView: View {
    @EnvironmentObject var state: AppState
    @State private var query = ""
    @State private var country: Country? = nil
    var body: some View {
        List {
            if !query.isEmpty {
                ForEach(PlacesData.search(query)) { place in
                    Button { choose(place) } label: { placeRow(place) }
                }
            } else if let country {
                ForEach(PlacesData.places(country: country.code, region: nil).prefix(200)) { place in
                    Button { choose(place) } label: { placeRow(place) }
                }
            } else {
                ForEach(PlacesData.countries) { c in
                    Button { country = c } label: {
                        Text(state.english ? c.nameEn : c.nameAr)
                            .font(.system(size: fs(17)))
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
        .navigationTitle(country.map { state.english ? $0.nameEn : $0.nameAr }
                         ?? state.t("الدولة", "Country"))
        .onAppear { PlacesData.loadIfNeeded() }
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
                Text("نص المصحف: مشروع تنزيل Tanzil (tanzil.net) — CC BY 3.0")
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                Text(state.t("بيانات المدن GeoNames بترخيص CC BY 4.0، وأسماء الدول العربية من Unicode CLDR.",
                             "City data GeoNames CC BY 4.0; Arabic country names from Unicode CLDR."))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                Text(state.t("الفتاوى تُعرض مباشرة من المواقع الرسمية مع رابط الأصل، ولا تُنسخ داخل التطبيق.",
                             "Fatwas are displayed directly from official sites with original links."))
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
    }
}

import AVFoundation
enum SpeechService {
    private static let synth = AVSpeechSynthesizer()
    private static var volumeObservation: NSKeyValueObservation?
    private static var lastVolume: Float = 0
    static func speakTimes(state: AppState) {
        stop()
        let times = DayTimes.compute(snapshot: state.snapshot(), on: Date())
        let intro = state.t("مواقيت الصلاة في \(state.city): ",
                            "Prayer times in \(state.city): ")
        let text = intro + PrayerCalc.prayers.map {
            "\(state.prayerName($0)) \(fmtTime(times.dates[$0], tz: state.timeZone, english: state.english))"
        }.joined(separator: "، ")
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: state.english ? "en-US" : "ar-SA")
        synth.speak(u)
        lastVolume = AVAudioSession.sharedInstance().outputVolume
        volumeObservation = AVAudioSession.sharedInstance()
            .observe(\.outputVolume, options: [.new]) { _, change in
                if let v = change.newValue, v != lastVolume { stop() }
            }
    }
    static func stop() {
        synth.stopSpeaking(at: .immediate)
        volumeObservation?.invalidate(); volumeObservation = nil
    }
}
