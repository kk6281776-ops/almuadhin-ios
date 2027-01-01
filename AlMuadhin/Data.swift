import Foundation
import Compression

// MARK: - مدن العالم (GeoNames + CLDR، نفس بيانات أندرويد)
struct Country: Identifiable { let code: String; let nameAr: String; let nameEn: String
    var id: String { code } }
struct Region: Identifiable {
    let code: String; let name: String
    var id: String { code }
}
struct Place: Identifiable {
    let country: String; let admin1: String; let nameEn: String; let nameAr: String
    let lat: Double; let lng: Double; let tz: String; let population: Int
    var id: String { "\(country)|\(nameEn)|\(lat)" }
}

enum PlacesData {
    static private(set) var countries: [Country] = []
    static private(set) var regions: [String: [Region]] = [:] // cc -> مناطق برموزها
    static private(set) var places: [Place] = []
    private static var loaded = false

    static func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        if let url = Bundle.main.url(forResource: "countries", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            countries = text.split(separator: "\n").compactMap { line in
                let p = line.split(separator: "|", omittingEmptySubsequences: false)
                guard p.count >= 3 else { return nil }
                return Country(code: String(p[0]), nameAr: String(p[1]), nameEn: String(p[2]))
            }.sorted {
                if $0.code == "SA" { return true }
                if $1.code == "SA" { return false }
                return $0.nameAr < $1.nameAr
            }
        }
        if let url = Bundle.main.url(forResource: "admin1", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            for line in text.split(separator: "\n") {
                let p = line.split(separator: "|", omittingEmptySubsequences: false)
                guard p.count >= 2 else { continue }
                let key = String(p[0]) // CC.code
                let cc = String(key.prefix(2))
                let code = String(key.dropFirst(3))
                regions[cc, default: []].append(Region(code: code, name: String(p[1])))
            }
        }
        if let text = gunzip(resource: "places.txt") {
            places = text.split(separator: "\n").compactMap { line in
                let p = line.split(separator: "|", omittingEmptySubsequences: false)
                guard p.count >= 9, let lat = Double(p[5]), let lng = Double(p[6])
                else { return nil }
                return Place(country: String(p[0]), admin1: String(p[1]),
                             nameEn: String(p[3]),
                             nameAr: p[4].isEmpty ? String(p[3]) : String(p[4]),
                             lat: lat, lng: lng, tz: String(p[7]),
                             population: Int(p[8]) ?? 0)
            }
        }
    }

    /// مناطق دولة فيها مدن فعلًا في البيانات، مرتبة بالاسم.
    /// دولة بلا مناطق (أو مدنها بلا رمز منطقة) ترجع فارغة
    /// فينتقل الاختيار من الدولة للمدينة مباشرة.
    static func regions(country: String) -> [Region] {
        loadIfNeeded()
        let codes = Set(places.filter { $0.country == country }.map(\.admin1))
        return (regions[country] ?? []).filter { codes.contains($0.code) }
            .sorted { $0.name < $1.name }
    }
    /// مدن دولة، أو مدن منطقة واحدة منها إن حُددت برمزها.
    static func places(country: String, region: String?) -> [Place] {
        loadIfNeeded()
        return places.filter {
            $0.country == country && (region == nil || $0.admin1 == region)
        }.sorted { $0.population > $1.population }
    }
    static func normalize(_ text: String) -> String {
        var t = text.lowercased()
        for (a, b) in [("إ", "ا"), ("أ", "ا"), ("آ", "ا"), ("ة", "ه"),
                       ("ى", "ي"), ("ؤ", "و"), ("ئ", "ي"), ("ـ", "")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t
    }
    static func search(_ query: String) -> [Place] {
        loadIfNeeded()
        let q = normalize(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return [] }
        return places.filter {
            normalize($0.nameEn).contains(q) || normalize($0.nameAr).contains(q)
        }.sorted { $0.population > $1.population }.prefix(60).map { $0 }
    }
    /// أقرب مكان من البيانات المضمّنة دون إنترنت، مثل أندرويد.
    static func nearest(lat: Double, lng: Double) -> Place? {
        loadIfNeeded()
        return places.min {
            let d0 = ($0.lat - lat) * ($0.lat - lat) + ($0.lng - lng) * ($0.lng - lng)
            let d1 = ($1.lat - lat) * ($1.lat - lat) + ($1.lng - lng) * ($1.lng - lng)
            return d0 < d1
        }
    }
}

func gunzip(resource: String) -> String? {
    guard let url = Bundle.main.url(forResource: resource, withExtension: "gz"),
          let data = try? Data(contentsOf: url) else { return nil }
    // تخطي ترويسة gzip (10 بايت + حقول اختيارية) ثم فك deflate الخام
    guard data.count > 18 else { return nil }
    var offset = 10
    let flg = data[3]
    if flg & 0x04 != 0 { // FEXTRA
        let xlen = Int(data[offset]) | (Int(data[offset + 1]) << 8)
        offset += 2 + xlen
    }
    if flg & 0x08 != 0 { while offset < data.count && data[offset] != 0 { offset += 1 }; offset += 1 }
    if flg & 0x10 != 0 { while offset < data.count && data[offset] != 0 { offset += 1 }; offset += 1 }
    if flg & 0x02 != 0 { offset += 2 }
    let deflate = data.subdata(in: offset..<(data.count - 8))
    let capacity = max(deflate.count * 12, 1 << 20)
    var dst = Data(count: capacity)
    let written = dst.withUnsafeMutableBytes { dstPtr in
        deflate.withUnsafeBytes { srcPtr in
            compression_decode_buffer(
                dstPtr.baseAddress!.assumingMemoryBound(to: UInt8.self), capacity,
                srcPtr.baseAddress!.assumingMemoryBound(to: UInt8.self), deflate.count,
                nil, COMPRESSION_ZLIB)
        }
    }
    guard written > 0 else { return nil }
    dst.count = written
    return String(data: dst, encoding: .utf8)
}

// MARK: - المصحف: نص مصحف المدينة حفص KFGQPC UthmanicHafs
// v3.0 من مجمع الملك فهد حرفيًا بدون أي تعديل، نفس ملف
// أندرويد/هواوي (quran-uthmani.txt.gz: سطر لكل آية
// سورة|آية|نص، 114 سورة و6236 آية، بصمة النص المفكوك
// 416e231a…cf3760b6) وبخط المجمع الرسمي uthmanic-hafs.ttf
// (بصمة 5c476024…ad398). أسماء السور وعدد آياتها
// ومكية/مدنية في suras.json من Tanzil Metadata 1.0
// (CC BY)، وإشعار المصدر والرخصة في KFGQPC-NOTICE.txt.
// البسملة آية أولى في الفاتحة فقط؛ تُعرض سطر عنوان غير
// مرقّم قبل كل سورة عدا الفاتحة والتوبة منسوخة من 1:1.
struct Sura: Decodable, Identifiable {
    let n: Int; let name: String; let ayas: Int; let type: String
    var id: Int { n }
}
enum QuranData {
    static private(set) var suras: [Sura] = []
    static private(set) var verses: [Int: [String]] = [:] // سورة -> آيات
    private static var loaded = false

    static func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        if let url = Bundle.main.url(forResource: "suras", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([Sura].self, from: data) {
            suras = list
        }
        if let text = gunzip(resource: "quran-uthmani.txt") {
            for line in text.split(separator: "\n") {
                let p = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
                guard p.count == 3, let s = Int(p[0]) else { continue }
                verses[s, default: []].append(String(p[2]))
            }
        }
    }
    static var basmala: String { verses[1]?.first ?? "" } // من 1:1 حرفيًا
    static func verse(sura: Int, aya: Int) -> String {
        loadIfNeeded()
        guard let list = verses[sura], aya >= 1, aya <= list.count else { return "" }
        return list[aya - 1]
    }
    static func search(_ query: String) -> [(sura: Int, aya: Int, text: String)] {
        loadIfNeeded()
        var out: [(Int, Int, String)] = []
        for s in 1...114 {
            for (i, v) in (verses[s] ?? []).enumerated() where v.contains(query) {
                out.append((s, i + 1, v))
                if out.count >= 60 { return out }
            }
        }
        return out
    }
}


// MARK: - صفحات المصحف الكاملة (ترقيم ثابت من بيانات الآيات نفسها)
// لا توجد في المشروع بيانات فواصل صفحات مصحف المدينة
// المطبوع، فهذا ترقيم صفحات ثابت مبني من بيانات الآيات
// الحالية نفسها دون مسّ النص أبدًا، بنفس منطق أندرويد
// 1.77 (MushafPages.java) حرفيًا حتى تتطابق الفواصل آيةً
// بآية بين النسخ: تُجمَّع الآيات المتتالية في صفحات بسعة
// ثابتة محسوبة من طول كل آية (مع علامة نهايتها ۝ ورقمها،
// وكلفة عنوان السورة وبسملتها عند بدايتها)، والفاتحة
// وحدها في الصفحة الأولى كالمصحف. السعة مضبوطة فتخرج
// ٦٠٤ صفحات بالضبط، والترقيم ثابت لا يتغير بتغير الجهاز
// أو حجم الخط أو الوضع الليلي؛ تكبير الخط يجعل الصفحة
// تُمرَّر عموديًا داخل إطارها فلا يُقصّ شيء. فواصل
// الصفحات قد تختلف عن مطبوع المدينة لأن بياناته ليست في
// المشروع، والنص والخط كما هما من المجمع. الآيات متصلة
// في الصفحة ورقم كل آية داخل علامة ۝ كما في العرض الحالي.
struct MushafPageItem: Hashable {
    let sura: Int
    let aya: Int
}
struct MushafPage: Identifiable {
    let number: Int // ١-based كما يظهر للمستخدم
    let items: [MushafPageItem]
    var id: Int { number }
}
enum MushafPages {
    /// سعة الصفحة الثابتة بوحدة طول الآية وعلامتها، نفس
    /// PAGE_CAPACITY في أندرويد 1.77.
    static let capacity = 1330
    /// كلفة عنوان السورة وبسملتها عند بدايتها في الصفحة،
    /// نفس SURA_HEAD_COST في أندرويد 1.77.
    static let suraHeadCost = 90
    /// بدايات الأجزاء الثلاثين المعروفة (سورة:آية).
    static let juzStarts: [(sura: Int, aya: Int)] = [
        (1, 1), (2, 142), (2, 253), (3, 93), (4, 24), (4, 148),
        (5, 82), (6, 111), (7, 88), (8, 41), (9, 93), (11, 6),
        (12, 53), (15, 1), (17, 1), (18, 75), (21, 1), (23, 1),
        (25, 21), (27, 56), (29, 46), (33, 31), (36, 28),
        (39, 32), (41, 47), (46, 1), (51, 31), (58, 1),
        (67, 1), (78, 1),
    ]
    static func juz(sura: Int, aya: Int) -> Int {
        var result = 1
        for (i, start) in juzStarts.enumerated()
        where sura > start.sura || (sura == start.sura && aya >= start.aya) {
            result = i + 1
        }
        return result
    }
    private static var cached: [MushafPage]? = nil
    static var all: [MushafPage] {
        if let cached { return cached }
        QuranData.loadIfNeeded()
        var pages: [MushafPage] = []
        var items: [MushafPageItem] = []
        var chars = 0
        func flush() {
            guard !items.isEmpty else { return }
            pages.append(MushafPage(number: pages.count + 1, items: items))
            items = []; chars = 0
        }
        // نفس حلقة أندرويد 1.77 بالضبط: سورة ١..١١٤ وآية
        // ١..عددها، والوزن طول الآية بوحدات UTF-16 (نفس
        // String.length في جافا؛ verse.count في سويفت تعدّ
        // الحروف المركّبة حرفًا واحدًا فتختلف الفواصل) + ٦
        // لعلامة النهاية ورقمها، وكلفة العنوان عند آية ١
        // عدا الفاتحة، وكسر إجباري قبل البقرة فالفاتحة
        // وحدها في الصفحة الأولى.
        for sura in 1...114 {
            let verses = QuranData.verses[sura] ?? []
            for (i, verse) in verses.enumerated() {
                let aya = i + 1
                let weight = verse.utf16.count + 6
                    + (aya == 1 && sura != 1 ? suraHeadCost : 0)
                if !items.isEmpty
                    && (chars + weight > capacity
                        || (sura == 2 && aya == 1)) { flush() }
                items.append(MushafPageItem(sura: sura, aya: aya))
                chars += weight
            }
        }
        flush()
        cached = pages
        return pages
    }
    /// رقم الصفحة (صفر-الأساس) التي فيها الآية، للعلامة
    /// ومتابعة القراءة والبحث: الرجوع لنفس الصفحة دائمًا.
    static func pageIndex(sura: Int, aya: Int) -> Int {
        let target = MushafPageItem(sura: sura, aya: aya)
        return all.firstIndex { $0.items.contains(target) } ?? 0
    }
}

// MARK: - الأذكار والأدعية والرقية وأسماء الله (منقولة من أندرويد)
struct AdhkarItem: Decodable {
    let text: String; let source: String; let repeatCount: Int
    let sura: Int; let from: Int; let to: Int; let title: String
    enum CodingKeys: String, CodingKey {
        case text, source, sura, from, to, title
        case repeatCount = "repeat"
    }
    var displayText: String {
        if sura > 0 {
            return (from...to).map { QuranData.verse(sura: sura, aya: $0) }
                .joined(separator: " ")
        }
        return text
    }
}
struct AdhkarCategory: Decodable, Identifiable {
    let id: String; let title: String; let items: [AdhkarItem]
}
struct AdhkarFile: Decodable {
    let categories: [AdhkarCategory]; let names99: [String]
}
enum AdhkarData {
    static let file: AdhkarFile? = {
        guard let url = Bundle.main.url(forResource: "adhkar", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AdhkarFile.self, from: data)
    }()
}
