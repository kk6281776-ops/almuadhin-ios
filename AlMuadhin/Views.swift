import SwiftUI
import Combine
import WebKit

func fmtTime(_ date: Date, tz: TimeZone, english: Bool) -> String {
    let f = DateFormatter()
    f.timeZone = tz
    f.locale = Locale(identifier: english ? "en_US" : "ar_SA")
    f.dateFormat = "h:mm a"
    return f.string(from: date)
}
func countdownText(to date: Date, now: Date) -> String {
    let s = max(0, Int(date.timeIntervalSince(now)))
    return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
}

// MARK: - الرئيسية
struct HomeView: View {
    @EnvironmentObject var state: AppState
    @State private var now = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        let snap = state.snapshot()
        let times = DayTimes.compute(snapshot: snap, on: now)
        let next = NextPrayer.current(snapshot: snap, now: now)
        let hijri = Hijri.from(date: now, timeZone: state.timeZone, adjust: state.hijriAdjust)
        let isDay = now >= times.dates[1] && now < times.dates[4] // شروق..مغرب
        let header: Color = state.customHeader ? Color(hex: state.headerHex)
            : (isDay ? Color(hex: "#DCEBF5") : Color(hex: "#123A6D"))
        let headerText: Color = (!state.customHeader && isDay) ? Color(hex: "#173A5E") : .white

        ScrollView {
            VStack(spacing: 14) {
                if let banner = state.updateBanner {
                    Button {
                        UIApplication.shared.open(banner.url)
                    } label: {
                        HStack {
                            Image(systemName: "arrow.down.circle.fill")
                            Text(state.t("يوجد تحديث جديد: نسخة \(banner.version) — اضغط للتحديث من آبل ستور",
                                         "Update available: \(banner.version) — tap to update"))
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.orange.opacity(0.18))
                        .cornerRadius(14)
                    }
                }
                // الرأس: نهار شمس هادي من الشروق، ليل هلال من المغرب
                VStack(spacing: 6) {
                    HStack {
                        Text(state.city).font(.headline)
                        Spacer()
                        Image(systemName: state.customHeader || !isDay ? "moon.stars.fill" : "sun.max.fill")
                            .foregroundColor(.yellow)
                    }
                    Text("\(hijri.2) \(state.english ? Hijri.monthsEN[hijri.1] : Hijri.months[hijri.1]) \(hijri.0) \(state.english ? "AH" : "هـ")")
                        .font(.subheadline)
                    Text(next.isIqama
                         ? state.t("إقامة \(state.prayerName(next.index))", "\(state.prayerName(next.index)) iqama")
                         : state.prayerName(next.index))
                        .font(.title2.bold())
                    Text(fmtTime(next.isIqama
                                 ? times.dates[next.index] : next.date,
                                 tz: state.timeZone, english: state.english))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                    Text(countdownText(to: next.date, now: now))
                        .font(.title3.monospacedDigit())
                    // ساعة وطقس داخل الأزرق تحت العدّاد
                    HStack(spacing: 16) {
                        Text(fmtTime(now, tz: state.timeZone, english: state.english))
                        if let w = state.weatherText { Text(w) }
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Color.white.opacity(0.16))
                    .cornerRadius(12)
                }
                .foregroundColor(headerText)
                .padding(16)
                .background(header)
                .cornerRadius(20)

                // مواقيت اليوم والإقامة
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { i in
                        HStack {
                            Text(state.prayerName(i))
                                .fontWeight(i == next.index ? .bold : .regular)
                            Spacer()
                            if let order = PrayerCalc.prayers.firstIndex(of: i) {
                                Text(state.t("إقامة \(fmtTime(times.dates[i].addingTimeInterval(Double(state.iqama[order]) * 60), tz: state.timeZone, english: state.english))",
                                             "Iqama \(fmtTime(times.dates[i].addingTimeInterval(Double(state.iqama[order]) * 60), tz: state.timeZone, english: state.english))"))
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            Text(fmtTime(times.dates[i], tz: state.timeZone, english: state.english))
                                .monospacedDigit()
                        }
                        .padding(.vertical, 10).padding(.horizontal, 14)
                        .background(i == next.index ? Color(hex: state.accentHex).opacity(0.12) : Color.clear)
                        if i < 5 { Divider() }
                    }
                }
                .background(Color(.secondarySystemBackground))
                .cornerRadius(16)

                if AdhanPlayer.shared.playingPrayer != nil {
                    Button(state.t("إيقاف الأذان", "Stop adhan")) { AdhanPlayer.shared.stop() }
                        .buttonStyle(.borderedProminent)
                }
                CreditView()
            }
            .padding(16)
        }
        .onReceive(timer) { now = $0 }
        .onAppear { WeatherService.fetch(state: state) }
    }
}

struct CreditView: View {
    var body: some View {
        VStack(spacing: 2) {
            Text("تطوير عمر فاروق الزهراني")
            Text("عني وعن والديّ")
            Text("الحقوق محفوظة لـ عالم هواوي huaweiworld")
        }
        .font(.caption).foregroundColor(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

// MARK: - القبلة
struct QiblaView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var location = LocationService.shared
    var body: some View {
        let bearing = PrayerCalc.qiblaBearing(lat: state.lat, lng: state.lng)
        let heading = location.heading ?? 0
        VStack(spacing: 18) {
            Text(state.t("اتجاه القبلة", "Qibla direction")).font(.title2.bold())
            ZStack {
                Circle().stroke(Color(hex: state.accentHex), lineWidth: 3)
                    .frame(width: 260, height: 260)
                Text("N").offset(y: -115)
                Image(systemName: "location.north.fill")
                    .font(.system(size: 54))
                    .foregroundColor(Color(hex: state.accentHex))
                    .rotationEffect(.degrees(bearing - heading))
            }
            Text("\(Int(bearing.rounded()))°")
                .font(.title3.monospacedDigit())
            Text(state.city).foregroundColor(.secondary)
            if location.heading == nil {
                Text(state.t("حرّك الجوال على شكل 8 لمعايرة البوصلة",
                             "Move the phone in a figure-8 to calibrate"))
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .padding()
    }
}

// MARK: - المصحف
struct MushafView: View {
    @EnvironmentObject var state: AppState
    @State private var query = ""
    @AppStorage("mushafFont") private var fontSize = 24.0
    @AppStorage("lastSura") private var lastSura = 1
    @AppStorage("bookmarkSura") private var bookmarkSura = 0
    @AppStorage("bookmarkAya") private var bookmarkAya = 0
    @AppStorage("mushafNight") private var night = false

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    ForEach(QuranData.suras) { sura in
                        NavigationLink {
                            SuraView(sura: sura, fontSize: $fontSize, night: $night,
                                     bookmarkSura: $bookmarkSura, bookmarkAya: $bookmarkAya)
                                .onAppear { lastSura = sura.n }
                        } label: {
                            HStack {
                                Text("\(sura.n)").foregroundColor(.secondary)
                                Text("سورة \(sura.name)")
                                Spacer()
                                Text("\(sura.ayas) \(state.t("آية", "verses"))")
                                    .font(.caption).foregroundColor(.secondary)
                                Text(sura.type == "Meccan" ? state.t("مكية", "Meccan")
                                     : state.t("مدنية", "Medinan"))
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                } else {
                    ForEach(Array(QuranData.search(query).enumerated()), id: \.offset) { _, hit in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hit.text).font(.title3)
                            Text("\(QuranData.suras.first { $0.n == hit.sura }?.name ?? "") \(hit.aya)")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: state.t("ابحث في المصحف", "Search the Quran"))
            .navigationTitle(state.t("المصحف", "Mushaf"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        Button { fontSize = max(16, fontSize - 2) } label: { Image(systemName: "textformat.size.smaller") }
                        Button { fontSize = min(40, fontSize + 2) } label: { Image(systemName: "textformat.size.larger") }
                        Button { night.toggle() } label: { Image(systemName: night ? "sun.max" : "moon") }
                    }
                }
            }
            .onAppear { QuranData.loadIfNeeded() }
        }
    }
}

struct SuraView: View {
    let sura: Sura
    @Binding var fontSize: Double
    @Binding var night: Bool
    @Binding var bookmarkSura: Int
    @Binding var bookmarkAya: Int
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("سورة \(sura.name)").font(.title2.bold())
                if sura.n != 1 && sura.n != 9 {
                    Text(QuranData.basmala).font(.system(size: fontSize))
                }
                ForEach(Array((QuranData.verses[sura.n] ?? []).enumerated()), id: \.offset) { i, verse in
                    HStack(alignment: .top) {
                        Text("\(verse) ﴿\(i + 1)﴾")
                            .font(.system(size: fontSize))
                            .lineSpacing(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            bookmarkSura = sura.n; bookmarkAya = i + 1
                        } label: {
                            Image(systemName: bookmarkSura == sura.n && bookmarkAya == i + 1
                                  ? "bookmark.fill" : "bookmark")
                        }
                    }
                }
                Text("نص المصحف: مشروع تنزيل Tanzil (tanzil.net) — CC BY 3.0")
                    .font(.caption2).foregroundColor(.secondary)
            }
            .padding()
            .environment(\.layoutDirection, .rightToLeft)
        }
        .background(night ? Color.black : Color(.systemBackground))
        .foregroundColor(night ? .white : .primary)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - الأقسام
struct SectionsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        NavigationStack {
            List {
                Section(state.t("الأذكار والأدعية", "Adhkar & duas")) {
                    ForEach(AdhkarData.file?.categories ?? []) { cat in
                        NavigationLink(cat.title) { AdhkarListView(category: cat) }
                    }
                    NavigationLink(state.t("أسماء الله الحسنى", "99 Names of Allah")) { NamesView() }
                    NavigationLink(state.t("المسبحة", "Tasbih")) { TasbihView() }
                }
                Section(state.t("التقويم والمناسبات", "Calendar & occasions")) {
                    NavigationLink(state.t("التقويم", "Calendar")) { CalendarView() }
                    NavigationLink(state.t("المناسبات والعدّادات", "Occasions")) { OccasionsView() }
                }
                Section(state.t("الفتاوى من المواقع الرسمية", "Fatwas from official sites")) {
                    NavigationLink(state.t("فتاوى ابن باز", "Ibn Baz fatwas")) {
                        FatwaView(title: "فتاوى ابن باز",
                                  url: URL(string: "https://binbaz.org.sa/fatwas/kind/1")!)
                    }
                    NavigationLink(state.t("فتاوى ابن عثيمين", "Ibn Uthaymeen fatwas")) {
                        FatwaView(title: "فتاوى ابن عثيمين",
                                  url: URL(string: "https://binothaimeen.net")!)
                    }
                    NavigationLink(state.t("فتاوى عثمان الخميس", "Othman Al-Khamees fatwas")) {
                        FatwaView(title: "فتاوى عثمان الخميس",
                                  url: URL(string: "https://othmanalkamees.net/fatwas")!)
                    }
                }
            }
            .navigationTitle(state.t("الأقسام", "Sections"))
            .onAppear { QuranData.loadIfNeeded() }
        }
    }
}

struct AdhkarListView: View {
    let category: AdhkarCategory
    @State private var counts: [Int: Int] = [:]
    var body: some View {
        List(Array(category.items.enumerated()), id: \.offset) { i, item in
            VStack(alignment: .leading, spacing: 6) {
                if !item.title.isEmpty { Text(item.title).font(.headline) }
                Text(item.displayText).font(.title3).lineSpacing(6)
                Text(item.source).font(.caption).foregroundColor(.secondary)
                HStack {
                    Text("التكرار: \(item.repeatCount)").font(.caption)
                    Spacer()
                    Button("\(counts[i] ?? 0) / \(item.repeatCount)") {
                        counts[i] = min(item.repeatCount, (counts[i] ?? 0) + 1)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 4)
        }
        .navigationTitle(category.title)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct NamesView: View {
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 12) {
                ForEach(Array((AdhkarData.file?.names99 ?? []).enumerated()), id: \.offset) { i, name in
                    VStack {
                        Text(name).font(.title3.bold())
                        Text("\(i + 1)").font(.caption).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(Color(.secondarySystemBackground)).cornerRadius(12)
                }
            }
            .padding()
            Text("العدد والفضل متفق عليهما، وسرد الأسماء بالترتيب المشهور في رواية الترمذي مختلف في ثبوته مرفوعًا، وأسماء الله لا تنحصر فيها.")
                .font(.caption).foregroundColor(.secondary).padding()
        }
        .navigationTitle("أسماء الله الحسنى")
    }
}

struct TasbihView: View {
    @AppStorage("tasbihCount") private var count = 0
    @AppStorage("tasbihStage") private var stage = 0
    @AppStorage("tasbihRound") private var round = 1
    private let phrases = ["سبحان الله", "الحمد لله", "الله أكبر",
                           "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير"]
    var body: some View {
        VStack(spacing: 20) {
            Text(phrases[stage]).font(.title2.bold()).multilineTextAlignment(.center)
            Text("\(count)").font(.system(size: 72, weight: .bold, design: .rounded))
            Text(stage == 3 ? "مرة واحدة • الجولة \(round)" : "من 33 • الجولة \(round)")
                .foregroundColor(.secondary)
            Button("＋ سبّح") {
                count += 1
                let target = stage == 3 ? 1 : 33
                if count >= target {
                    count = 0
                    stage += 1
                    if stage > 3 { stage = 0; round += 1 }
                }
                AppState.shared.syncSnapshot()
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button("تصفير") { count = 0; stage = 0; round = 1; AppState.shared.syncSnapshot() }
        }
        .padding()
        .navigationTitle("المسبحة")
    }
}

// MARK: - التقويم هجري/ميلادي
struct CalendarView: View {
    @EnvironmentObject var state: AppState
    @State private var hijriMode = true
    @State private var monthOffset = 0
    private let weekdaysAr = ["أحد","اثنين","ثلاثاء","أربعاء","خميس","جمعة","سبت"]
    private let weekdaysEn = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]

    var body: some View {
        let now = Date()
        let todayH = Hijri.from(date: now, timeZone: state.timeZone, adjust: state.hijriAdjust)
        let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = state.timeZone; return c }()
        let base = cal.date(byAdding: .month, value: monthOffset, to: now) ?? now

        VStack(spacing: 12) {
            Picker("", selection: $hijriMode) {
                Text(state.t("هجري", "Hijri")).tag(true)
                Text(state.t("ميلادي", "Gregorian")).tag(false)
            }
            .pickerStyle(.segmented)
            HStack {
                Button { monthOffset -= 1 } label: { Image(systemName: "chevron.right") }
                Spacer()
                Text(title(todayH: todayH, base: base, cal: cal)).font(.headline)
                Spacer()
                Button { monthOffset += 1 } label: { Image(systemName: "chevron.left") }
            }
            HStack {
                ForEach(state.english ? weekdaysEn : weekdaysAr, id: \.self) {
                    Text($0).font(.caption).frame(maxWidth: .infinity).lineLimit(1)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(cells(todayH: todayH, base: base, cal: cal), id: \.id) { cell in
                    VStack(spacing: 1) {
                        Text(cell.main).fontWeight(cell.isToday ? .bold : .regular)
                        Text(cell.sub).font(.caption2).foregroundColor(.secondary)
                        if let occ = cell.occasion {
                            Text(occ).font(.caption2).foregroundColor(.orange).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background(cell.isToday ? Color.yellow.opacity(0.35) : Color.clear)
                    .cornerRadius(8)
                }
            }
            Button(state.t("اليوم", "Today")) { monthOffset = 0 }
            Text(state.t("التقويم الهجري حسابي، وقد يختلف يومًا عن رؤية الهلال الرسمية.",
                         "Hijri calendar is calculated and may differ by a day from official sighting."))
                .font(.caption).foregroundColor(.secondary)
        }
        .padding()
        .navigationTitle(state.t("التقويم", "Calendar"))
    }

    private func title(todayH: (Int, Int, Int), base: Date, cal: Calendar) -> String {
        if hijriMode {
            let total = todayH.0 * 12 + todayH.1 + monthOffset
            let y = total / 12, m = total % 12
            return "\(state.english ? Hijri.monthsEN[m] : Hijri.months[m]) \(y) \(state.english ? "AH" : "هـ")"
        }
        let f = DateFormatter(); f.timeZone = state.timeZone
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: base)
    }

    private struct Cell: Identifiable {
        let id: String; let main: String; let sub: String
        let isToday: Bool; let occasion: String?
    }
    private func cells(todayH: (Int, Int, Int), base: Date, cal: Calendar) -> [Cell] {
        var out: [Cell] = []
        if hijriMode {
            let total = todayH.0 * 12 + todayH.1 + monthOffset
            let y = total / 12, m = total % 12
            let g1 = Hijri.toGregorian(year: y, month0: m, day: 1)
            var comps = DateComponents(); comps.year = g1.0; comps.month = g1.1 + 1; comps.day = g1.2
            comps.timeZone = TimeZone(identifier: "UTC")
            let first = Calendar(identifier: .gregorian).date(from: comps) ?? Date()
            let weekday = Calendar(identifier: .gregorian).component(.weekday, from: first) - 1
            for i in 0..<weekday { out.append(Cell(id: "e\(i)", main: "", sub: "", isToday: false, occasion: nil)) }
            for day in 1...Hijri.monthLength(year: y, month0: m) {
                let g = Hijri.toGregorian(year: y, month0: m, day: day)
                out.append(Cell(id: "h\(day)", main: "\(day)", sub: "\(g.2)/\(g.1 + 1)",
                                isToday: y == todayH.0 && m == todayH.1 && day == todayH.2,
                                occasion: Hijri.occasion(month0: m, day: day)))
            }
        } else {
            let range = cal.range(of: .day, in: .month, for: base) ?? 1..<31
            let first = cal.date(from: cal.dateComponents([.year, .month], from: base)) ?? base
            let weekday = cal.component(.weekday, from: first) - 1
            for i in 0..<weekday { out.append(Cell(id: "e\(i)", main: "", sub: "", isToday: false, occasion: nil)) }
            for day in range {
                let date = cal.date(byAdding: .day, value: day - 1, to: first) ?? first
                let h = Hijri.from(date: date, timeZone: state.timeZone, adjust: state.hijriAdjust)
                out.append(Cell(id: "g\(day)", main: "\(day)", sub: "\(h.2)/\(h.1 + 1)",
                                isToday: cal.isDateInToday(date),
                                occasion: Hijri.occasion(month0: h.1, day: h.2)))
            }
        }
        return out
    }
}

struct OccasionsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        let now = Date()
        let h = Hijri.from(date: now, timeZone: state.timeZone, adjust: state.hijriAdjust)
        let items: [(String, Int, String)] = [
            ("🌙 رمضان", daysUntil(h, 8, 1), "1 رمضان"),
            ("🎉 عيد الفطر", daysUntil(h, 9, 1), "1 شوال"),
            ("🕋 يوم عرفة", daysUntil(h, 11, 9), "9 ذو الحجة"),
            ("🐑 عيد الأضحى", daysUntil(h, 11, 10), "10 ذو الحجة"),
            ("يوم عاشوراء", daysUntil(h, 0, 10), "10 محرم"),
        ]
        List(items, id: \.0) { item in
            HStack {
                VStack(alignment: .leading) {
                    Text(item.0).font(.headline)
                    Text(item.2).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Text(item.1 == 0 ? "اليوم" : "\(item.1) يوم").font(.title3.bold())
            }
        }
        .navigationTitle(state.t("المناسبات والعدّادات", "Occasions"))
    }
    private func dayOfYear(_ y: Int, _ m: Int, _ d: Int) -> Int {
        (0..<m).reduce(0) { $0 + Hijri.monthLength(year: y, month0: $1) } + d
    }
    private func daysUntil(_ h: (Int, Int, Int), _ m: Int, _ d: Int) -> Int {
        let today = dayOfYear(h.0, h.1, h.2)
        let target = dayOfYear(h.0, m, d)
        if target >= today { return target - today }
        let yearLen = dayOfYear(h.0, 11, Hijri.monthLength(year: h.0, month0: 11))
        return yearLen - today + dayOfYear(h.0 + 1, m, d)
    }
}

// MARK: - الفتاوى: عرض مباشر من الموقع الرسمي مع رابط الأصل
struct FatwaView: View {
    let title: String
    let url: URL
    @State private var query = ""
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("ابحث في الفتاوى", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { }
                Link("رابط الأصل", destination: url).font(.caption)
            }
            .padding(10)
            WebView(url: searchURL)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
    private var searchURL: URL {
        guard !query.isEmpty else { return url }
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if url.host?.contains("binbaz") == true {
            return URL(string: "https://binbaz.org.sa/search?q=\(q)") ?? url
        }
        if url.host?.contains("binothaimeen") == true {
            return URL(string: "https://binothaimeen.net/content/search?query=\(q)") ?? url
        }
        return URL(string: "https://othmanalkamees.net/fatwas?search=\(q)") ?? url
    }
}

struct WebView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let v = WKWebView()
        v.load(URLRequest(url: url))
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {
        if v.url != url { v.load(URLRequest(url: url)) }
    }
}
