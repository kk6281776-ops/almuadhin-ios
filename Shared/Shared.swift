import Foundation

/// بيانات مشتركة بين التطبيق والويدجتات عبر App Group.
public struct WidgetSnapshot: Codable {
    public var city: String = "جدة"
    public var lat: Double = 21.4858
    public var lng: Double = 39.1925
    public var timeZoneID: String = "Asia/Riyadh"
    public var countryCode: String = "SA"
    public var methodID: String = ""
    public var asrOverride: Int = 0
    public var hijriAdjust: Int = 0
    public var iqama: [Int] = [25, 15, 15, 10, 15]
    public var english: Bool = false
    public var accentHex: String = "#1B4F9C"
    public var tasbihCount: Int = 0
    public var tasbihStage: Int = 0
    public var istighfarCount: Int = 0
    public init() {}

    private enum CodingKeys: String, CodingKey {
        case city, lat, lng, timeZoneID, countryCode, methodID, asrOverride
        case hijriAdjust, iqama, english, accentHex, tasbihCount, tasbihStage
        case istighfarCount
    }
    // فك ترميز متسامح: لقطة قديمة ناقصة حقلًا جديدًا لا تسقط كلها
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        city = try c.decodeIfPresent(String.self, forKey: .city) ?? "جدة"
        lat = try c.decodeIfPresent(Double.self, forKey: .lat) ?? 21.4858
        lng = try c.decodeIfPresent(Double.self, forKey: .lng) ?? 39.1925
        timeZoneID = try c.decodeIfPresent(String.self, forKey: .timeZoneID) ?? "Asia/Riyadh"
        countryCode = try c.decodeIfPresent(String.self, forKey: .countryCode) ?? "SA"
        methodID = try c.decodeIfPresent(String.self, forKey: .methodID) ?? ""
        asrOverride = try c.decodeIfPresent(Int.self, forKey: .asrOverride) ?? 0
        hijriAdjust = try c.decodeIfPresent(Int.self, forKey: .hijriAdjust) ?? 0
        iqama = try c.decodeIfPresent([Int].self, forKey: .iqama) ?? [25, 15, 15, 10, 15]
        english = try c.decodeIfPresent(Bool.self, forKey: .english) ?? false
        accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#1B4F9C"
        tasbihCount = try c.decodeIfPresent(Int.self, forKey: .tasbihCount) ?? 0
        tasbihStage = try c.decodeIfPresent(Int.self, forKey: .tasbihStage) ?? 0
        istighfarCount = try c.decodeIfPresent(Int.self, forKey: .istighfarCount) ?? 0
    }
}

public enum SharedStore {
    public static let groupID = "group.com.omar.almuadhin"

    /// مجموعات التطبيق التي تمنحها شهادة التوقيع فعليًا،
    /// مقروءة من ملف التهيئة المضمّن بعد إعادة التوقيع.
    /// شهادة عمر قد لا تمنح المجموعة الأصلية
    /// `group.com.omar.almuadhin` (هي مسجلة لفريق آخر)،
    /// فتستبدل أداة التوقيع مجموعة من ملفها أو تحذف
    /// الصلاحية؛ والكود الذي يطلب الاسم الأصلي وحده لا
    /// يجد حاوية مشتركة فيبقى الويدجت على المعاينة
    /// الرمادية. التطبيق والامتداد يقرآن الملف نفسه
    /// فيجدان المجموعة نفسها أيًا كان اسمها.
    private static let profileGroupIDs: [String] = {
        var urls: [URL] = []
        if let u = Bundle.main.url(forResource: "embedded",
                                    withExtension: "mobileprovision") {
            urls.append(u)
        }
        // داخل الامتداد: ملف التطبيق الأب أيضًا إن وُجد
        let parent = Bundle.main.bundleURL
            .deletingLastPathComponent().deletingLastPathComponent()
        urls.append(parent.appendingPathComponent("embedded.mobileprovision"))
        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .isoLatin1),
                  let start = text.range(of: "<?xml"),
                  let end = text.range(of: "</plist>"),
                  let plistData = String(text[start.lowerBound..<end.upperBound])
                      .data(using: .utf8),
                  let obj = try? PropertyListSerialization.propertyList(
                      from: plistData, options: [], format: nil),
                  let dict = obj as? [String: Any],
                  let ent = dict["Entitlements"] as? [String: Any],
                  let groups = ent["com.apple.security.application-groups"]
                      as? [String], !groups.isEmpty
            else { continue }
            return groups
        }
        return []
    }()

    /// أول مجموعة لها حاوية مشتركة حقيقية على هذا الجهاز:
    /// الأصلية أولًا، ثم ما منحته الشهادة. التحقق بالحاوية
    /// نفسها لا بالاسم، لأن تفضيلات مجموعة غير ممنوحة قد
    /// تبدو عاملة وهي غير مشتركة فعليًا.
    public static let resolvedGroupID: String? = {
        for id in [groupID] + profileGroupIDs {
            if FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: id) != nil {
                return id
            }
        }
        return nil
    }()

    /// التخزين المشترك إن وُجدت مجموعة ممنوحة، وإلا تخزين
    /// العملية نفسها: الويدجت يرسم بيانات محسوبة حقيقية
    /// بدل الفراغ الرمادي، والعدّادات تعمل داخل الويدجت.
    public static var defaults: UserDefaults {
        if let id = resolvedGroupID,
           let d = UserDefaults(suiteName: id) { return d }
        return .standard
    }
    public static func save(_ s: WidgetSnapshot) {
        if let data = try? JSONEncoder().encode(s) {
            defaults.set(data, forKey: "snapshot")
        }
    }
    public static func load() -> WidgetSnapshot {
        var s: WidgetSnapshot
        if let data = defaults.data(forKey: "snapshot"),
           let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) {
            s = decoded
        } else { s = WidgetSnapshot() }
        // التسبيح مصدره التخزين المشترك حتى يعدّ الويدجت والتطبيق على نفس العدّاد
        s.tasbihCount = defaults.integer(forKey: "tasbihCount")
        s.tasbihStage = defaults.integer(forKey: "tasbihStage")
        s.istighfarCount = defaults.integer(forKey: "istighfarCount")
        // تحصين ضد لقطة قديمة/تالفة: قيمة واحدة خارج النطاق
        // كانت تسقط امتداد الويدجت فيعرض النظام هيكلًا رماديًا
        // فارغًا بدل البيانات. كل حقل يُرجع لنطاقه الآمن هنا،
        // في التطبيق والويدجتات معًا.
        if !s.lat.isFinite { s.lat = 21.4858 }
        if !s.lng.isFinite { s.lng = 39.1925 }
        s.lat = min(90, max(-90, s.lat))
        s.lng = min(180, max(-180, s.lng))
        if s.city.isEmpty { s.city = "جدة" }
        if TimeZone(identifier: s.timeZoneID) == nil {
            s.timeZoneID = "Asia/Riyadh"
        }
        s.hijriAdjust = min(2, max(-2, s.hijriAdjust))
        s.asrOverride = min(2, max(0, s.asrOverride))
        let iqamaDefaults = [25, 15, 15, 10, 15]
        s.iqama = (0..<5).map { i in
            let v = i < s.iqama.count ? s.iqama[i] : iqamaDefaults[i]
            return min(120, max(0, v))
        }
        s.tasbihCount = max(0, s.tasbihCount)
        s.tasbihStage = min(3, max(0, s.tasbihStage))
        s.istighfarCount = max(0, s.istighfarCount)
        return s
    }
}

/// عدّاد التسبيح المشترك بين التطبيق والويدجت (App Group):
/// سبحان الله 33، الحمد لله 33، الله أكبر 33، ثم التهليل مرة، ثم جولة جديدة.
public enum TasbihStore {
    public static func increment() {
        let d = SharedStore.defaults
        var count = d.integer(forKey: "tasbihCount") + 1
        var stage = d.integer(forKey: "tasbihStage")
        var round = max(1, d.integer(forKey: "tasbihRound"))
        let target = stage == 3 ? 1 : 33
        if count >= target {
            count = 0; stage += 1
            if stage > 3 { stage = 0; round += 1 }
        }
        d.set(count, forKey: "tasbihCount")
        d.set(stage, forKey: "tasbihStage")
        d.set(round, forKey: "tasbihRound")
    }
}

/// عدّاد «استغفر الله» المشترك: بدون حد (100 أو 200 أو أكثر)،
/// وزر الإعادة يرجّعه لصفر. الضغط في الويدجت يعدّ بدون فتح التطبيق.
public enum IstighfarStore {
    public static var count: Int {
        SharedStore.defaults.integer(forKey: "istighfarCount")
    }
    public static func increment() {
        let d = SharedStore.defaults
        d.set(d.integer(forKey: "istighfarCount") + 1, forKey: "istighfarCount")
    }
    public static func reset() {
        SharedStore.defaults.set(0, forKey: "istighfarCount")
    }
}

/// حساب مواقيت الصلاة — منقول من PrayerCalc في أندرويد 1.46 بنفس الطرق والتقريب.
public struct PrayerMethod: Identifiable {
    public let id: String; public let name: String
    public let fajrAngle: Double; public let ishaAngle: Double
    public let ishaMinutes: Int; public let ishaRamadanMinutes: Int
    public let maghribAngle: Double; public let asrFactor: Int
    public let adjust: [Int]
    public init(_ id: String, _ name: String, _ fajr: Double, _ isha: Double,
                _ ishaMin: Int = 0, _ ishaRamadan: Int = 0, _ maghrib: Double = 0,
                _ asr: Int = 1, _ adjust: [Int] = [0,0,0,0,0,0]) {
        self.id = id; self.name = name; fajrAngle = fajr; ishaAngle = isha
        ishaMinutes = ishaMin; ishaRamadanMinutes = ishaRamadan
        maghribAngle = maghrib; asrFactor = asr; self.adjust = adjust
    }
}

public enum PrayerCalc {
    public static let names = ["الفجر", "الشروق", "الظهر", "العصر", "المغرب", "العشاء"]
    public static let namesEN = ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"]
    public static let prayers = [0, 2, 3, 4, 5]

    /// يوم الجمعة فقط (بتوقيت المدينة): وقت الظهر هو صلاة
    /// الجمعة، فيظهر «صلاة الجمعة» في البطاقات و«أذان
    /// الجمعة»/«إقامة الجمعة» في العبارات، بدل الظهر. بقية
    /// الأيام «الظهر» كما هو، ولا يتغير حساب الوقت ولا
    /// مدة الإقامة. التحديد بتاريخ الصلاة نفسها لا بتاريخ
    /// العرض، حتى لا يظهر اسم الجمعة لظهر السبت مثلًا.
    public static func isFriday(_ date: Date, timeZone: TimeZone) -> Bool {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        return cal.component(.weekday, from: date) == 6 // الجمعة
    }
    /// الاسم الكامل للبطاقات والعناوين المستقلة.
    public static func displayName(_ index: Int, on date: Date,
                                   timeZone: TimeZone, english: Bool) -> String {
        if index == 2 && isFriday(date, timeZone: timeZone) {
            return english ? "Jumu'ah" : "صلاة الجمعة"
        }
        return english ? namesEN[index] : names[index]
    }
    /// الاسم القصير داخل عبارة: «أذان الجمعة»، «إقامة
    /// الجمعة»، «دخل وقت صلاة الجمعة».
    public static func shortName(_ index: Int, on date: Date,
                                 timeZone: TimeZone, english: Bool) -> String {
        if index == 2 && isFriday(date, timeZone: timeZone) {
            return english ? "Jumu'ah" : "الجمعة"
        }
        return english ? namesEN[index] : names[index]
    }

    public static let methods: [PrayerMethod] = [
        .init("ummalqura", "أم القرى (السعودية)", 18.5, 0, 90, 120),
        .init("uae", "الإمارات (الرسمية)", 18.2, 18.2),
        .init("oman", "عُمان (الرسمية)", 18, 18),
        .init("gulf", "الخليج (تقريبية)", 19.5, 0, 90, 90),
        .init("qatar", "قطر", 18, 0, 90, 90),
        .init("kuwait", "الكويت", 18, 17.5),
        .init("egypt", "مصر", 19.5, 17.5),
        .init("karachi", "كراتشي (عصر حنفي)", 18, 18, 0, 0, 0, 2),
        .init("tehran", "طهران", 17.7, 14, 0, 0, 4.5),
        .init("jafari", "جعفري (إثنا عشري)", 16, 14, 0, 0, 4),
        .init("turkey", "تركيا (ديانت مع التمكين)", 18, 17, 0, 0, 0, 1, [0,-7,5,4,7,0]),
        .init("isna", "أمريكا الشمالية ISNA", 15, 15),
        .init("france", "فرنسا UOIF", 12, 12),
        .init("russia", "روسيا", 16, 15),
        .init("malaysia", "ماليزيا (الرسمية)", 18, 18),
        .init("jakim", "سنغافورة وإندونيسيا وبروناي JAKIM", 20, 18),
        .init("mwl", "رابطة العالم الإسلامي", 18, 17),
    ]

    public static func method(id: String) -> PrayerMethod? { methods.first { $0.id == id } }

    public static func autoMethod(country: String) -> PrayerMethod {
        switch country.uppercased() {
        case "SA": return methods[0]
        case "AE": return methods[1]
        case "OM": return methods[2]
        case "QA": return methods[4]
        case "KW": return methods[5]
        case "EG", "LY", "SD": return methods[6]
        case "PK", "IN", "BD", "AF": return methods[7]
        case "IR": return methods[8]
        case "TR": return methods[10]
        case "US", "CA", "MX": return methods[11]
        case "FR": return methods[12]
        case "RU": return methods[13]
        case "MY": return methods[14]
        case "SG", "ID", "BN": return methods[15]
        default: return methods[16]
        }
    }

    private static func dtr(_ d: Double) -> Double { d * .pi / 180 }
    private static func rtd(_ r: Double) -> Double { r * 180 / .pi }
    private static func fixAngle(_ a: Double) -> Double {
        let v = a - 360 * floor(a / 360); return v < 0 ? v + 360 : v
    }
    private static func fixHour(_ h: Double) -> Double {
        let v = h - 24 * floor(h / 24); return v < 0 ? v + 24 : v
    }
    private static func julian(_ y0: Int, _ m0: Int, _ d: Int) -> Double {
        var y = y0, m = m0
        if m <= 2 { y -= 1; m += 12 }
        let a = floor(Double(y) / 100)
        let b = 2 - a + floor(a / 4)
        return floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + Double(d) + b - 1524.5
    }
    private static func sunPosition(_ jd: Double) -> (decl: Double, eqt: Double) {
        let d = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * sin(dtr(g)) + 0.020 * sin(dtr(2 * g)))
        let e = 23.439 - 0.00000036 * d
        var ra = rtd(atan2(cos(dtr(e)) * sin(dtr(l)), cos(dtr(l)))) / 15
        ra = fixHour(ra)
        let decl = rtd(asin(sin(dtr(e)) * sin(dtr(l))))
        return (decl, q / 15 - ra)
    }
    private static func midDay(_ jd: Double, _ t: Double) -> Double {
        fixHour(12 - sunPosition(jd + t).eqt)
    }
    private static func sunAngleTime(_ jd: Double, _ angle: Double, _ t: Double,
                                     _ lat: Double, _ morning: Bool) -> Double {
        let decl = sunPosition(jd + t).decl
        let noon = midDay(jd, t)
        let cosH = (-sin(dtr(angle)) - sin(dtr(decl)) * sin(dtr(lat)))
            / (cos(dtr(decl)) * cos(dtr(lat)))
        if cosH < -1 || cosH > 1 { return .nan }
        let h = rtd(acos(cosH)) / 15
        return morning ? noon - h : noon + h
    }
    private static func asrTime(_ jd: Double, _ t: Double, _ lat: Double, _ factor: Int) -> Double {
        let decl = sunPosition(jd + t).decl
        let angle = -rtd(atan(1.0 / (Double(factor) + tan(dtr(abs(lat - decl))))))
        let v = sunAngleTime(jd, angle, t, lat, false)
        return v.isNaN ? midDay(jd, t) + 3 : v
    }

    /// دقائق من منتصف الليل المحلي: فجر، شروق، ظهر، عصر، مغرب، عشاء.
    public static func times(date: Date, lat: Double, lng: Double, ramadan: Bool,
                             method: PrayerMethod, tzOffsetHours: Double,
                             asrOverride: Int = 0, timeZone: TimeZone) -> [Int] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let y = cal.component(.year, from: date)
        let m = cal.component(.month, from: date)
        let d = cal.component(.day, from: date)
        let jd = julian(y, m, d) - lng / (15 * 24)
        var useLat = lat
        var sunrise = sunAngleTime(jd, 0.833, 6.0/24, useLat, true)
        var sunset = sunAngleTime(jd, 0.833, 18.0/24, useLat, false)
        if sunrise.isNaN || sunset.isNaN {
            useLat = max(-48.5, min(48.5, lat))
            sunrise = sunAngleTime(jd, 0.833, 6.0/24, useLat, true)
            sunset = sunAngleTime(jd, 0.833, 18.0/24, useLat, false)
        }
        var fajr = sunAngleTime(jd, method.fajrAngle, 5.0/24, useLat, true)
        let dhuhr = midDay(jd, 12.0/24)
        let asr = asrTime(jd, 13.0/24, useLat, asrOverride > 0 ? asrOverride : method.asrFactor)
        var maghrib = method.maghribAngle > 0
            ? sunAngleTime(jd, method.maghribAngle, 18.0/24, useLat, false) : sunset
        var isha = method.ishaMinutes > 0
            ? maghrib + Double(ramadan ? method.ishaRamadanMinutes : method.ishaMinutes) / 60
            : sunAngleTime(jd, method.ishaAngle, 18.0/24, useLat, false)
        let night = fixHour(sunrise - sunset)
        let fajrPortion = method.fajrAngle / 60 * night
        if fajr.isNaN || fixHour(sunrise - fajr) > fajrPortion { fajr = sunrise - fajrPortion }
        if method.maghribAngle > 0 {
            let p = method.maghribAngle / 60 * night
            if maghrib.isNaN || fixHour(maghrib - sunset) > p { maghrib = sunset + p }
            if method.ishaMinutes > 0 {
                isha = maghrib + Double(ramadan ? method.ishaRamadanMinutes : method.ishaMinutes) / 60
            }
        }
        if method.ishaMinutes <= 0 {
            let p = method.ishaAngle / 60 * night
            if isha.isNaN || fixHour(isha - sunset) > p { isha = sunset + p }
        }
        let raw = [fajr, sunrise, dhuhr, asr, maghrib, isha]
        let tzAdjust = tzOffsetHours - lng / 15
        return (0..<6).map { i in
            let mins = fixHour(raw[i] + tzAdjust) * 60 + Double(method.adjust[i])
            let v = i == 1 ? Int(floor(mins)) : Int(ceil(mins - 1e-9))
            return ((v % 1440) + 1440) % 1440
        }
    }

    public static func qiblaBearing(lat: Double, lng: Double) -> Double {
        let kaabaLat = 21.422487, kaabaLng = 39.826206
        let dLng = dtr(kaabaLng - lng)
        let y = sin(dLng)
        let x = cos(dtr(lat)) * tan(dtr(kaabaLat)) - sin(dtr(lat)) * cos(dLng)
        return fixAngle(rtd(atan2(y, x)))
    }
}

/// التقويم الهجري المدني الحسابي — نفس خوارزمية أندرويد.
public enum Hijri {
    public static let months = ["محرم","صفر","ربيع الأول","ربيع الآخر","جمادى الأولى",
        "جمادى الآخرة","رجب","شعبان","رمضان","شوال","ذو القعدة","ذو الحجة"]
    public static let monthsEN = ["Muharram","Safar","Rabiʻ I","Rabiʻ II","Jumada I",
        "Jumada II","Rajab","Shaʻban","Ramadan","Shawwal","Dhu al-Qaʻdah","Dhu al-Hijjah"]

    private static func gregorianToJd(_ y0: Int, _ m0: Int, _ d: Int) -> Int {
        var y = y0, m = m0
        if m <= 2 { y -= 1; m += 12 }
        let a = y / 100
        let b = 2 - a + a / 4
        return Int(365.25 * Double(y + 4716)) + Int(30.6001 * Double(m + 1)) + d + b - 1524
    }
    private static func hijriToJd(_ y: Int, _ m: Int, _ d: Int) -> Int {
        d + Int(ceil(29.5 * Double(m - 1))) + (y - 1) * 354 + (3 + 11 * y) / 30 + 1948440 - 1
    }
    /// (سنة، شهر 0..11، يوم)
    public static func fromGregorian(year: Int, month: Int, day: Int) -> (Int, Int, Int) {
        let jd = gregorianToJd(year, month, day)
        var l = jd - 1948440 + 10632
        let n = (l - 1) / 10631
        l = l - 10631 * n + 354
        let j = ((10985 - l) / 5316) * ((50 * l) / 17719) + (l / 5670) * ((43 * l) / 15238)
        l = l - ((30 - j) / 15) * ((17719 * j) / 50) - (j / 16) * ((15238 * j) / 43) + 29
        let month = (24 * l) / 709
        let day = l - (709 * month) / 24
        let year = 30 * n + j - 30
        return (year, month - 1, day)
    }
    public static func from(date: Date, timeZone: TimeZone, adjust: Int = 0) -> (Int, Int, Int) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let d = cal.date(byAdding: .day, value: adjust, to: date) ?? date
        return fromGregorian(year: cal.component(.year, from: d),
                             month: cal.component(.month, from: d),
                             day: cal.component(.day, from: d))
    }
    public static func isLeap(_ y: Int) -> Bool { ((11 * y + 14) % 30) < 11 }
    public static func monthLength(year: Int, month0: Int) -> Int {
        if month0 == 11 { return isLeap(year) ? 30 : 29 }
        return (month0 + 1) % 2 == 1 ? 30 : 29
    }
    /// تاريخ ميلادي (سنة، شهر 0..11، يوم) من هجري.
    public static func toGregorian(year: Int, month0: Int, day: Int) -> (Int, Int, Int) {
        let jd = hijriToJd(year, month0 + 1, day)
        let a = jd + 32044
        let b = (4 * a + 3) / 146097
        let c = a - 146097 * b / 4
        let d = (4 * c + 3) / 1461
        let e = c - 1461 * d / 4
        let m = (5 * e + 2) / 153
        let day = e - (153 * m + 2) / 5 + 1
        let month = m + 3 - 12 * (m / 10)
        let year = 100 * b + d - 4800 + m / 10
        return (year, month - 1, day)
    }
    public static func occasion(month0: Int, day: Int) -> String? {
        if month0 == 0 && day == 10 { return "يوم عاشوراء" }
        if month0 == 8 && day == 1 { return "أول رمضان" }
        if month0 == 9 && day == 1 { return "عيد الفطر" }
        if month0 == 11 && day == 9 { return "يوم عرفة" }
        if month0 == 11 && day == 10 { return "عيد الأضحى" }
        if month0 == 11 && day >= 11 && day <= 13 { return "أيام التشريق" }
        if day >= 13 && day <= 15 { return "الأيام البيض" }
        return nil // لا «رأس السنة الهجرية» بطلب عمر
    }
}

/// مواقيت يوم كامل بتواريخ مطلقة + الصلاة القادمة/الإقامة.
public struct DayTimes {
    public let dates: [Date] // 6
    public let minutes: [Int]
    public static func compute(snapshot s: WidgetSnapshot, on day: Date) -> DayTimes {
        let tz = TimeZone(identifier: s.timeZoneID) ?? .current
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let start = cal.startOfDay(for: day)
        let hijri = Hijri.from(date: start, timeZone: tz, adjust: s.hijriAdjust)
        let method = PrayerCalc.method(id: s.methodID) ?? PrayerCalc.autoMethod(country: s.countryCode)
        // إزاحة الظهر وبناء جداري مثل أندرويد، حتى لا ينزاح يوم
        // انتقال التوقيت الصيفي ساعةً.
        let noon = cal.date(byAdding: .hour, value: 12, to: start) ?? start
        let offset = Double(tz.secondsFromGMT(for: noon)) / 3600
        let mins = PrayerCalc.times(date: start, lat: s.lat, lng: s.lng,
                                    ramadan: hijri.1 == 8, method: method,
                                    tzOffsetHours: offset, asrOverride: s.asrOverride,
                                    timeZone: tz)
        let dates = mins.map { minute -> Date in
            var comps = cal.dateComponents([.year, .month, .day], from: start)
            comps.hour = minute / 60; comps.minute = minute % 60; comps.second = 0
            comps.timeZone = tz
            return cal.date(from: comps) ?? start.addingTimeInterval(Double(minute) * 60)
        }
        return DayTimes(dates: dates, minutes: mins)
    }
}

public struct NextPrayer {
    public let index: Int        // 0..5 في قائمة الستة
    public let date: Date
    public let isIqama: Bool
    public static func current(snapshot s: WidgetSnapshot, now: Date = Date()) -> NextPrayer {
        let today = DayTimes.compute(snapshot: s, on: now)
        for (order, idx) in PrayerCalc.prayers.enumerated() {
            let t = today.dates[idx]
            let iqamaDate = t.addingTimeInterval(Double(s.iqama[order]) * 60)
            if now < t { return NextPrayer(index: idx, date: t, isIqama: false) }
            if now < iqamaDate { return NextPrayer(index: idx, date: iqamaDate, isIqama: true) }
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: s.timeZoneID) ?? .current
        let tomorrow = DayTimes.compute(
            snapshot: s, on: cal.date(byAdding: .day, value: 1, to: now) ?? now)
        return NextPrayer(index: 0, date: tomorrow.dates[0], isIqama: false)
    }
}

/// طقس صغير (تجربة iOS فقط بطلب عمر 2026-12-30): Open-Meteo
/// المفتوح بلا مفتاح — نفس مصدر الطقس قبل حذفه. إحداثيات
/// مقرّبة لخانتين (~1 كم) لموقع/مدينة الصلاة الحالية، كاش
/// مشترك 30 دقيقة بين التطبيق والويدجتات، وبدون اسم مدينة.
public struct WeatherHour: Codable, Equatable {
    public var date: Date
    public var temp: Double
    public var code: Int
    public var isDay: Bool
    public init(date: Date, temp: Double, code: Int, isDay: Bool) {
        self.date = date; self.temp = temp; self.code = code; self.isDay = isDay
    }
}

public struct WeatherDay: Codable, Equatable {
    public var date: Date
    public var code: Int
    public var maxTemp: Double
    public var minTemp: Double
    public var sunrise: Date?
    public var sunset: Date?
    public init(date: Date, code: Int, maxTemp: Double, minTemp: Double,
                sunrise: Date? = nil, sunset: Date? = nil) {
        self.date = date; self.code = code
        self.maxTemp = maxTemp; self.minTemp = minTemp
        self.sunrise = sunrise; self.sunset = sunset
    }
}

public struct WeatherInfo: Codable, Equatable {
    public var temp: Double
    public var code: Int
    public var isDay: Bool
    public var lat: Double
    public var lng: Double
    public var fetchedAt: Date
    // تفاصيل شاشة الطقس في الإعدادات (اختيارية حتى يبقى كاش
    // النسخ السابقة قابلًا للقراءة ولا ينكسر الطقس الصغير)
    public var feelsLike: Double?
    public var humidity: Int?
    public var windSpeed: Double?
    public var windDirection: Int?
    public var hours: [WeatherHour]?
    public var days: [WeatherDay]?
    public init(temp: Double, code: Int, isDay: Bool,
                lat: Double, lng: Double, fetchedAt: Date,
                feelsLike: Double? = nil, humidity: Int? = nil,
                windSpeed: Double? = nil, windDirection: Int? = nil,
                hours: [WeatherHour]? = nil, days: [WeatherDay]? = nil) {
        self.temp = temp; self.code = code; self.isDay = isDay
        self.lat = lat; self.lng = lng; self.fetchedAt = fetchedAt
        self.feelsLike = feelsLike; self.humidity = humidity
        self.windSpeed = windSpeed; self.windDirection = windDirection
        self.hours = hours; self.days = days
    }
    /// صيغة صغيرة: «🌤️ 27° غائم جزئيًا» أو بدون وصف للأماكن الضيقة.
    public func text(english: Bool, withDesc: Bool = true) -> String {
        let t = "\(WeatherText.emoji(code: code, isDay: isDay)) \(Int(temp.rounded()))°"
        return withDesc ? "\(t) \(WeatherText.desc(code: code, english: english))" : t
    }
}

public enum WeatherText {
    public static func emoji(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "☀️" : "🌙"
        case 1: return isDay ? "🌤️" : "🌙"
        case 2: return "⛅"
        case 3: return "☁️"
        case 45, 48: return "🌫️"
        case 51, 53, 55, 56, 57: return "🌦️"
        case 61, 63, 65, 66, 67, 80, 81, 82: return "🌧️"
        case 71, 73, 75, 77, 85, 86: return "🌨️"
        case 95, 96, 99: return "⛈️"
        default: return "🌤️"
        }
    }
    public static func desc(code: Int, english: Bool) -> String {
        let ar: String, en: String
        switch code {
        case 0: ar = "صافٍ"; en = "Clear"
        case 1: ar = "صافٍ غالبًا"; en = "Mostly clear"
        case 2: ar = "غائم جزئيًا"; en = "Partly cloudy"
        case 3: ar = "غائم"; en = "Cloudy"
        case 45, 48: ar = "ضباب"; en = "Fog"
        case 51, 53, 55, 56, 57: ar = "رذاذ"; en = "Drizzle"
        case 61, 80: ar = "مطر خفيف"; en = "Light rain"
        case 63, 81: ar = "مطر"; en = "Rain"
        case 65, 82: ar = "مطر غزير"; en = "Heavy rain"
        case 66, 67: ar = "مطر متجمد"; en = "Freezing rain"
        case 71, 73, 75, 77, 85, 86: ar = "ثلج"; en = "Snow"
        case 95, 96, 99: ar = "عواصف رعدية"; en = "Thunderstorms"
        default: ar = "غائم جزئيًا"; en = "Partly cloudy"
        }
        return english ? en : ar
    }
    /// اتجاه الرياح بالكلمات من الدرجات (0 = شمال).
    public static func windDirection(degrees: Int, english: Bool) -> String {
        let ar = ["شمالية", "شمالية شرقية", "شرقية", "جنوبية شرقية",
                  "جنوبية", "جنوبية غربية", "غربية", "شمالية غربية"]
        let en = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let idx = Int((Double(degrees).truncatingRemainder(dividingBy: 360) + 382.5) / 45) % 8
        return english ? en[idx] : ar[idx]
    }
}

public enum WeatherStore {
    private static let key = "weatherCache"
    public static func cached() -> WeatherInfo? {
        guard let data = SharedStore.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WeatherInfo.self, from: data)
    }
    /// صالح للعرض: لنفس المكان تقريبًا وأحدث من 6 ساعات؛
    /// أقدم من ذلك يختفي بنظافة بدل عرض طقس قديم.
    public static func displayable(lat: Double, lng: Double,
                                   now: Date = Date()) -> WeatherInfo? {
        guard let w = cached(),
              abs(w.lat - lat) < 0.1, abs(w.lng - lng) < 0.1,
              now.timeIntervalSince(w.fetchedAt) < 6 * 3600 else { return nil }
        return w
    }
    public static func isFresh(lat: Double, lng: Double,
                               now: Date = Date()) -> Bool {
        guard let w = cached() else { return false }
        return abs(w.lat - lat) < 0.05 && abs(w.lng - lng) < 0.05
            && now.timeIntervalSince(w.fetchedAt) < 30 * 60
    }
    /// يجلب عند الحاجة فقط (كاش 30 دقيقة) ويخزّن في المشترك،
    /// في طلب واحد: الحالي + ساعات قادمة + أيام قادمة لشاشة
    /// الطقس شبه المفصّلة. الفشل صامت: يبقى الكاش السابق إن وجد.
    /// force لتحديث يدوي من شاشة الطقس.
    public static func refreshIfNeeded(lat: Double, lng: Double,
                                       force: Bool = false) async {
        if !force && isFresh(lat: lat, lng: lng) { return }
        let rLat = (lat * 100).rounded() / 100
        let rLng = (lng * 100).rounded() / 100
        let urlString = "https://api.open-meteo.com/v1/forecast"
            + "?latitude=\(rLat)&longitude=\(rLng)"
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m,wind_direction_10m"
            + "&hourly=temperature_2m,weather_code,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset"
            + "&forecast_days=6&timezone=auto"
        guard let url = URL(string: urlString) else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = obj["current"] as? [String: Any],
              let temp = (cur["temperature_2m"] as? NSNumber)?.doubleValue,
              let code = (cur["weather_code"] as? NSNumber)?.intValue
        else { return }
        let isDay = ((cur["is_day"] as? NSNumber)?.intValue ?? 1) == 1
        let offset = (obj["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0
        let tz = TimeZone(secondsFromGMT: offset) ?? .current
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.timeZone = tz
        iso.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.timeZone = tz
        dayFmt.dateFormat = "yyyy-MM-dd"
        func num(_ a: [Any]?, _ i: Int) -> Double? {
            guard let a, i < a.count else { return nil }
            return (a[i] as? NSNumber)?.doubleValue
        }
        var hours: [WeatherHour] = []
        if let h = obj["hourly"] as? [String: Any],
           let times = h["time"] as? [String] {
            let temps = h["temperature_2m"] as? [Any]
            let codes = h["weather_code"] as? [Any]
            let daysArr = h["is_day"] as? [Any]
            let now = Date()
            for i in times.indices {
                guard let d = iso.date(from: times[i]),
                      d > now,
                      let t = num(temps, i), let c = num(codes, i)
                else { continue }
                hours.append(WeatherHour(
                    date: d, temp: t, code: Int(c),
                    isDay: (num(daysArr, i) ?? 1) == 1))
                if hours.count >= 8 { break }
            }
        }
        var days: [WeatherDay] = []
        if let dly = obj["daily"] as? [String: Any],
           let times = dly["time"] as? [String] {
            let codes = dly["weather_code"] as? [Any]
            let maxs = dly["temperature_2m_max"] as? [Any]
            let mins = dly["temperature_2m_min"] as? [Any]
            let rises = dly["sunrise"] as? [String]
            let sets = dly["sunset"] as? [String]
            for i in times.indices {
                guard let d = dayFmt.date(from: times[i]),
                      let c = num(codes, i), let mx = num(maxs, i),
                      let mn = num(mins, i) else { continue }
                days.append(WeatherDay(
                    date: d, code: Int(c), maxTemp: mx, minTemp: mn,
                    sunrise: rises.flatMap { i < $0.count ? iso.date(from: $0[i]) : nil },
                    sunset: sets.flatMap { i < $0.count ? iso.date(from: $0[i]) : nil }))
            }
        }
        let w = WeatherInfo(
            temp: temp, code: code, isDay: isDay,
            lat: lat, lng: lng, fetchedAt: Date(),
            feelsLike: (cur["apparent_temperature"] as? NSNumber)?.doubleValue,
            humidity: (cur["relative_humidity_2m"] as? NSNumber)?.intValue,
            windSpeed: (cur["wind_speed_10m"] as? NSNumber)?.doubleValue,
            windDirection: (cur["wind_direction_10m"] as? NSNumber)?.intValue,
            hours: hours.isEmpty ? nil : hours,
            days: days.isEmpty ? nil : days)
        if let encoded = try? JSONEncoder().encode(w) {
            SharedStore.defaults.set(encoded, forKey: key)
        }
    }
}
