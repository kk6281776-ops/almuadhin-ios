import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        NavigationStack {
            List {
                Section(state.t("الموقع", "Location")) {
                    Toggle(state.t("الموقع التلقائي GPS", "Automatic GPS location"),
                           isOn: $state.useGPS)
                        .onChange(of: state.useGPS) { on in
                            if on { LocationService.shared.requestOnce() }
                        }
                    NavigationLink {
                        CityPickerView()
                    } label: {
                        HStack {
                            Text(state.t("اختيار المدينة", "Choose city"))
                            Spacer()
                            Text(state.city).foregroundColor(Theme.muted)
                        }
                    }
                    Picker(state.t("طريقة الحساب", "Calculation method"), selection: $state.methodID) {
                        Text(state.t("تلقائي حسب الدولة", "Automatic by country")).tag("")
                        ForEach(PrayerCalc.methods) { Text($0.name).tag($0.id) }
                    }
                    Picker(state.t("العصر", "Asr"), selection: $state.asrOverride) {
                        Text(state.t("حسب الطريقة", "By method")).tag(0)
                        Text(state.t("ظل واحد (الجمهور)", "One shadow")).tag(1)
                        Text(state.t("ظلان (حنفي)", "Two shadows (Hanafi)")).tag(2)
                    }
                    Stepper(state.t("تعديل الهجري: \(state.hijriAdjust) يوم",
                                    "Hijri adjustment: \(state.hijriAdjust) day"),
                            value: $state.hijriAdjust, in: -2...2)
                }
                Section(state.t("الأذان", "Adhan")) {
                    Toggle(state.t("صوت الأذان", "Adhan sound"), isOn: $state.adhanSound)
                    Picker(state.t("صوت المؤذن", "Muezzin voice"), selection: $state.voice) {
                        Text("سلمان العتيبي").tag("salman")
                        Text("فاروق خضراوي").tag("farouk")
                    }
                    Toggle(state.t("الأذان الكامل (الافتراضي التكبير فقط)",
                                   "Full adhan (default takbir only)"),
                           isOn: $state.fullAdhan)
                    Text(state.t("الإشعار بصوت تكبير قصير. إذا فتحت الإشعار أو التطبيق مفتوح يكمل الأذان داخل التطبيق ويُقفل بزر رفع أو خفض الصوت.",
                                 "Notification plays a short takbir. Opening it, or having the app open, continues the adhan in-app; volume buttons stop it."))
                        .font(.caption).foregroundColor(Theme.muted)
                    Button(state.t("تجربة الأذان", "Test adhan")) {
                        AdhanPlayer.shared.play(state: state, prayerIndex: 0)
                    }
                }
                Section(state.t("مدة الإقامة", "Iqama wait")) {
                    ForEach(Array(PrayerCalc.prayers.enumerated()), id: \.offset) { order, idx in
                        Stepper("\(state.prayerName(idx)): \(state.iqama[order]) \(state.t("دقيقة", "min"))",
                                value: Binding(get: { state.iqama[order] },
                                               set: { state.iqama[order] = $0 }),
                                in: 0...60)
                    }
                }
                Section(state.t("منبه الفجر والصامت", "Fajr alarm & silent")) {
                    Toggle(state.t("منبه قبل الفجر", "Alarm before Fajr"),
                           isOn: $state.fajrAlarmEnabled)
                    Stepper(state.t("قبل الفجر بـ\(state.fajrAlarmMinutes) دقائق",
                                    "\(state.fajrAlarmMinutes) min before Fajr"),
                            value: $state.fajrAlarmMinutes, in: 1...120)
                    Toggle(state.t("الصامت التلقائي وقت الصلاة", "Auto-silent at prayer"),
                           isOn: $state.silentEnabled)
                    Stepper(state.t("مدة الصامت: \(state.silentMinutes) دقيقة",
                                    "Silent duration: \(state.silentMinutes) min"),
                            value: $state.silentMinutes, in: 5...120, step: 5)
                    Text(state.t("آيفون ما يسمح للتطبيق يغيّر رنين الجوال. البديل: فعّل «التركيز» المجدول أو اختصارًا في تطبيق الاختصارات وقت الصلاة، والتطبيق يرسل إشعاراته بصوت قصير فقط.",
                                 "iPhone does not let apps change the ringer. Use a scheduled Focus or a Shortcut at prayer time instead."))
                        .font(.caption).foregroundColor(Theme.muted)
                }
                Section(state.t("الواجهة", "Interface")) {
                    Picker(state.t("اللغة", "Language"), selection: $state.english) {
                        Text("العربية").tag(false)
                        Text("English").tag(true)
                    }
                    Picker(state.t("حجم الخط", "Font size"), selection: $state.fontScale) {
                        Text(state.t("صغير", "Small")).tag(0.9)
                        Text(state.t("متوسط", "Medium")).tag(1.0)
                        Text(state.t("كبير", "Large")).tag(1.15)
                        Text(state.t("كبير جدًا", "Extra large")).tag(1.3)
                    }
                    Toggle(state.t("أصحاب الهمم", "Accessibility"), isOn: $state.accessibility)
                    if state.accessibility {
                        Button(state.t("سماع المواقيت", "Hear prayer times")) {
                            SpeechService.speakTimes(state: state)
                        }
                        Button(state.t("إيقاف السماع", "Stop")) { SpeechService.stop() }
                    }
                    ColorRow(title: state.t("لون التمييز", "Accent color"), hex: $state.accentHex)
                    Toggle(state.t("لون رأس مخصص", "Custom header color"),
                           isOn: $state.customHeader)
                    if state.customHeader {
                        ColorRow(title: state.t("لون الرأس", "Header color"), hex: $state.headerHex)
                    } else {
                        Text(state.t("الرأس نهاري هادي من الشروق وليلي من المغرب.",
                                     "Header is calm daylight from sunrise, night from Maghrib."))
                            .font(.caption).foregroundColor(Theme.muted)
                    }
                }
                Section {
                    NavigationLink(state.t("الملاحظات", "Feedback")) { FeedbackView() }
                    NavigationLink(state.t("عن التطبيق", "About")) { AboutView() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .foregroundColor(Theme.text)
            .tint(Theme.gold)
            .navigationBarHidden(true)
            .safeAreaInset(edge: .top, spacing: 0) {
                Text(state.t("الإعدادات", "Settings"))
                    .font(.system(size: 28, weight: .bold)).foregroundColor(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Theme.bg)
            }
            .onDisappear { state.refreshAll() }
        }
    }
}

struct ColorRow: View {
    let title: String
    @Binding var hex: String
    private let presets = ["#C9AD7A", "#D9A441", "#F5F0E6", "#7FB3E8", "#6FCF97", "#B79CED", "#F0A6C0", "#6FD3D0"]
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            ForEach(presets, id: \.self) { p in
                Circle().fill(Color(hex: p)).frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Color.primary, lineWidth: hex == p ? 2 : 0))
                    .onTapGesture { hex = p }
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
                    Button(state.english ? c.nameEn : c.nameAr) { country = c }
                }
            }
        }
        .searchable(text: $query, prompt: state.t("ابحث عن مدينة", "Search city"))
        .navigationTitle(country.map { state.english ? $0.nameEn : $0.nameAr }
                         ?? state.t("الدولة", "Country"))
        .onAppear { PlacesData.loadIfNeeded() }
    }
    private func placeRow(_ p: Place) -> some View {
        HStack {
            Text(state.english ? p.nameEn : p.nameAr)
            Spacer()
            Text(p.tz).font(.caption).foregroundColor(Theme.muted)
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

struct FeedbackView: View {
    @EnvironmentObject var state: AppState
    @State private var note = ""
    @State private var sending = false
    @State private var result: String? = nil
    var body: some View {
        VStack(spacing: 14) {
            Text(state.t("اكتب ملاحظتك أو المشكلة اللي واجهتك، وتوصلنا بدون ما يظهر عنوان.",
                         "Write your note or problem; it reaches us privately."))
                .font(.subheadline).foregroundColor(Theme.muted)
            TextEditor(text: $note)
                .frame(minHeight: 160)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.4)))
            Button(sending ? state.t("جارٍ الإرسال…", "Sending…")
                           : state.t("إرسال", "Send")) {
                sending = true; result = nil
                FeedbackService.send(note: note) { ok in
                    sending = false
                    if ok {
                        note = ""
                        result = state.t("وصلتنا ملاحظتك، شكرًا لك", "Received, thank you")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { result = nil }
                    } else {
                        result = state.t("ما وصلت، تأكد من الإنترنت وحاول مرة ثانية",
                                         "Failed; check connection and retry")
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(sending || note.trimmingCharacters(in: .whitespaces).isEmpty)
            if let result { Text(result).font(.subheadline) }
            Spacer()
        }
        .padding()
        .navigationTitle(state.t("الملاحظات", "Feedback"))
    }
}

struct AboutView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            Section {
                CreditView()
                let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
                Text(state.t("النسخة \(v)", "Version \(v)"))
            }
            Section(state.t("المصادر", "Sources")) {
                Text("نص المصحف: مشروع تنزيل Tanzil (tanzil.net) — CC BY 3.0")
                    .font(.caption)
                Text(state.t("بيانات المدن GeoNames بترخيص CC BY 4.0، وأسماء الدول العربية من Unicode CLDR.",
                             "City data GeoNames CC BY 4.0; Arabic country names from Unicode CLDR."))
                    .font(.caption)
                Text(state.t("الفتاوى تُعرض مباشرة من المواقع الرسمية مع رابط الأصل، ولا تُنسخ داخل التطبيق.",
                             "Fatwas are displayed directly from official sites with original links."))
                    .font(.caption)
            }
            Section(state.t("حدود آيفون", "iPhone limits")) {
                Text(state.t("صوت إشعار الأذان تكبير قصير (حد آبل 30 ثانية). الأذان الكامل يعمل داخل التطبيق إذا فتحته، ويُقفل بزر الصوت. الصامت التلقائي غير ممكن في آيفون؛ استخدم التركيز المجدول.",
                             "Notification adhan is a short takbir (Apple 30s limit). Full adhan plays in-app and volume buttons stop it. Auto-silent is not possible on iPhone; use scheduled Focus."))
                    .font(.caption)
            }
        }
        .navigationTitle(state.t("عن التطبيق", "About"))
    }
}

import AVFoundation
enum SpeechService {
    private static let synth = AVSpeechSynthesizer()
    static func speakTimes(state: AppState) {
        let times = DayTimes.compute(snapshot: state.snapshot(), on: Date())
        let text = PrayerCalc.prayers.map {
            "\(state.prayerName($0)) \(fmtTime(times.dates[$0], tz: state.timeZone, english: state.english))"
        }.joined(separator: "، ")
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: state.english ? "en-US" : "ar-SA")
        synth.speak(u)
    }
    static func stop() { synth.stopSpeaking(at: .immediate) }
}
