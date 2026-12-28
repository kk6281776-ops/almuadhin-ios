import SwiftUI
import AVFoundation

// MARK: - الفتاوى (نسخ أندرويد: تصفح وبحث وعرض داخل التطبيق من الموقع الرسمي مباشرة)
// لا يُنسخ المحتوى جماعيًا داخل التطبيق ولا يُحفظ؛ كل عرض جلب مباشر
// واحد عند الطلب من الموقع الرسمي، مع رابط الأصل، وإن تعذر ظهرت
// رسالة وزر لفتح الموقع الرسمي — كما SectionsActivity في أندرويد تمامًا.

struct FatwaRef: Identifiable {
    let title: String
    let url: String
    var id: String { url + "|" + title }
}

struct FatwaDetail {
    var title = ""
    var question = ""
    var answer = ""
    var url = ""
    var audioURL = ""
}

enum FatwaNet {
    /// روابط عربية (الخميس) تحتاج ترميزًا قبل URL وإلا رجعت nil.
    static func webURL(_ s: String) -> URL? {
        URLComponents(string: s)?.url ?? URL(string: s)
    }

    static func fetch(_ urlString: String, ua: String,
                      postJSON: [String: Any]? = nil) async throws -> String {
        guard let url = webURL(urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("text/html,application/json", forHTTPHeaderField: "Accept")
        if let postJSON {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: postJSON)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func regex(_ pattern: String, _ s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(
            pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i))
            }
        }
    }

    static func replace(_ pattern: String, _ s: String, _ with: String) -> String {
        guard let re = try? NSRegularExpression(
            pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
        else { return s }
        return re.stringByReplacingMatches(
            in: s, range: NSRange(location: 0, length: (s as NSString).length),
            withTemplate: with)
    }

    /// نفس BinBaz.stripTags في أندرويد.
    static func stripTags(_ html: String) -> String {
        var s = replace("<script.*?</script>", html, " ")
        s = replace("<style.*?</style>", s, " ")
        s = replace("<br\\s*/?>", s, "\n")
        s = replace("</(p|div|h[1-6]|li|tr)>", s, "\n")
        s = replace("<[^>]+>", s, " ")
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
        for m in regex("&#(\\d+);", s) where m.count > 1 {
            if let cp = Int(m[1]), let scalar = UnicodeScalar(cp) {
                s = s.replacingOccurrences(of: m[0], with: String(scalar))
            }
        }
        s = replace("[ \\t\\x0B\\f]+", s, " ")
        s = replace("\\n[ \\t]+", s, "\n")
        s = replace("\\n{3,}", s, "\n\n")
        return s
    }

    /// نهاية div متوازنة بدءًا من داخله (نفس divEnd في أندرويد).
    static func divEnd(_ html: String, from start: Int) -> Int {
        let ns = html as NSString
        guard let re = try? NSRegularExpression(
            pattern: "<(/?)div\\b[^>]*>", options: [.caseInsensitive]) else { return ns.length }
        var depth = 1
        var end = ns.length
        re.enumerateMatches(in: html,
                            range: NSRange(location: start, length: ns.length - start)) { m, _, stop in
            guard let m else { return }
            let slash = m.range(at: 1).location == NSNotFound
                ? "" : ns.substring(with: m.range(at: 1))
            if slash.isEmpty { depth += 1 }
            else {
                depth -= 1
                if depth == 0 { end = m.range.location; stop.pointee = true }
            }
        }
        return end
    }

    /// نص div يحمل صنفًا معينًا، بتوازن div الداخلية (نفس proseText).
    static func proseText(_ html: String, _ cls: String) -> String {
        let ns = html as NSString
        let i = ns.range(of: cls).location
        guard i != NSNotFound else { return "" }
        let gt = ns.range(of: ">", range: NSRange(location: i, length: ns.length - i)).location
        guard gt != NSNotFound else { return "" }
        let start = gt + 1
        let end = divEnd(html, from: start)
        return stripTags(ns.substring(with: NSRange(location: start, length: end - start)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func json(_ s: String) throws -> [String: Any] {
        let obj = try JSONSerialization.jsonObject(with: Data(s.utf8))
        guard let dict = obj as? [String: Any] else { throw URLError(.cannotParseResponse) }
        return dict
    }
    static func dict(_ v: Any?) -> [String: Any] { v as? [String: Any] ?? [:] }
    static func arr(_ v: Any?) -> [Any] { v as? [Any] ?? [] }
    static func str(_ v: Any?) -> String { (v as? String) ?? "" }
    static func encPath(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s
    }
}

// MARK: - عناصر مشتركة بنفس بطاقات أندرويد

struct FatwaSearchRow: View {
    let hint: String
    @Binding var query: String
    let action: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            TextField(hint, text: $query)
                .foregroundColor(Theme.text)
                .submitLabel(.search)
                .onSubmit(action)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.card2)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke, lineWidth: 1))
                .cornerRadius(14)
            AndroidButton(title: "بحث 🔍", action: action)
                .frame(width: 96)
        }
        .padding(.top, 8)
    }
}

struct FatwaHeadCard<Content: View>: View {
    let source: String
    let note: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(note).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
        .androidCard()
    }
}

struct FatwaLoadingCard: View {
    let msg: String
    var body: some View {
        Text(msg).font(.system(size: fs(16))).foregroundColor(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .androidCard()
    }
}

struct FatwaErrorCard: View {
    let source: String
    let siteURL: String
    let retry: () -> Void
    @Environment(\.openURL) private var openURL
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("تعذّر الجلب من الموقع الرسمي — تحقق من الإنترنت ثم حاول مرة أخرى.")
                .font(.system(size: fs(16))).foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
            AndroidButton(title: "فتح الموقع الرسمي 🌐") {
                if let u = FatwaNet.webURL(siteURL) { openURL(u) }
            }
            AndroidButton(title: "حاول مرة أخرى ↻", action: retry)
        }
        .androidCard()
    }
}

struct FatwaRefCard: View {
    let title: String
    var body: some View {
        Text(title).font(.system(size: fs(18))).foregroundColor(Theme.text)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .androidCard()
    }
}

struct FatwaMoreButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        AndroidButton(title: title, action: action)
            .padding(.horizontal, 14).padding(.vertical, 4)
    }
}

/// شاشة قراءة الفتوى داخل التطبيق كما أندرويد: عنوان ذهبي، سؤال،
/// جواب، مصدر، رابط الأصل، رجوع. والصوت لابن عثيمين إن وجد.
struct FatwaDetailCard: View {
    let detail: FatwaDetail
    let source: String
    let backTitle: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var player: AVPlayer?
    @State private var playing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(detail.title)
                .font(.system(size: fs(21), weight: .bold)).foregroundColor(Theme.gold)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !detail.audioURL.isEmpty {
                AndroidButton(title: playing ? "⏹ إيقاف الصوت" : "▶ تشغيل صوت الفتوى") {
                    toggleAudio()
                }
            }
            if !detail.question.isEmpty {
                Text(detail.question)
                    .font(.system(size: fs(18))).foregroundColor(Theme.text)
                    .lineSpacing(fs(9))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !detail.answer.isEmpty {
                Text(detail.answer)
                    .font(.system(size: fs(18))).foregroundColor(Theme.text)
                    .lineSpacing(fs(11))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
            AndroidButton(title: "رابط الفتوى في الموقع الرسمي 🌐") {
                if let u = FatwaNet.webURL(detail.url) { openURL(u) }
            }
            AndroidButton(title: backTitle) { dismiss() }
        }
        .androidCard()
        .onDisappear { stopAudio() }
        .onReceive(NotificationCenter.default.publisher(
            for: .AVPlayerItemDidPlayToEndTime)) { _ in playing = false }
    }

    private func toggleAudio() {
        if playing { stopAudio(); return }
        guard let u = URL(string: detail.audioURL) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let p = AVPlayer(url: u)
        player = p
        p.play()
        playing = true
    }
    private func stopAudio() {
        player?.pause()
        player = nil
        playing = false
    }
}

private func fatwaScreen<Content: View>(title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0) {
        SectionHeader(title: title)
        ScrollView {
            VStack(spacing: 0) { content() }
                .padding(.top, 6).padding(.bottom, 110)
        }
    }
    .background(Theme.bg)
    .navigationBarHidden(true)
    .environment(\.layoutDirection, .rightToLeft)
}

// MARK: - فتاوى ابن باز (أقسام أربعة + بحث الموقع + قراءة داخل التطبيق)

enum BinBazAPI {
    static let base = "https://binbaz.org.sa"
    static let source = "المصدر: موقع الشيخ ابن باز الرسمي binbaz.org.sa"
    static let kinds = ["مجموع الفتاوى", "نور على الدرب", "فتاوى الدروس", "فتاوى الجامع الكبير"]
    static let ua = "AlMuadhin-iOS/1.0 (BinBaz fatwas section)"

    static func listKind(_ kind: Int, _ page: Int) async throws -> [FatwaRef] {
        let url = base + "/fatwas/kind/\(kind)" + (page > 1 ? "?page=\(page)" : "")
        let html = try await FatwaNet.fetch(url, ua: ua)
        var seen: [String: String] = [:]
        var order: [String] = []
        for m in FatwaNet.regex(
            "href=\"(https://binbaz\\.org\\.sa/fatwas/\\d+/[^\"]+)\"[^>]*>(.*?)</a>", html)
        where m.count > 2 {
            let title = FatwaNet.stripTags(m[2])
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            if !title.isEmpty && seen[m[1]] == nil {
                seen[m[1]] = title
                order.append(m[1])
            }
        }
        return order.map { FatwaRef(title: seen[$0] ?? "", url: $0) }
    }

    static func search(_ query: String) async throws -> [FatwaRef] {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let root = try FatwaNet.json(try await FatwaNet.fetch(
            base + "/api/search?type=fatwa&q=" + q, ua: ua))
        let results = FatwaNet.arr(FatwaNet.dict(root["Search"])["results"])
        var out: [FatwaRef] = []
        for r in results {
            let d = FatwaNet.dict(r)
            let title = FatwaNet.str(d["title"]).trimmingCharacters(in: .whitespaces)
            let ref = (d["reference"] as? NSNumber)?.int64Value ?? 0
            if title.isEmpty || ref <= 0 { continue }
            out.append(FatwaRef(title: title,
                                url: base + "/fatwas/\(ref)/" + slug(title)))
        }
        return out
    }

    private static func slug(_ title: String) -> String {
        var s = title.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\\s+", with: "-", options: .regularExpression)
        for ch in "؟?،,.:؛;()«»\"'" { s = s.replacingOccurrences(of: String(ch), with: "") }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    static func fatwa(_ url: String) async throws -> FatwaDetail {
        let html = try await FatwaNet.fetch(url, ua: ua)
        var f = FatwaDetail()
        f.url = url
        if let m = FatwaNet.regex("<title>(.*?)</title>", html).first, m.count > 1 {
            f.title = FatwaNet.stripTags(m[1])
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        }
        if let m = FatwaNet.regex("article-title__question[^>]*>(.*?)</h2>", html).first,
           m.count > 1 {
            f.question = FatwaNet.stripTags(m[1])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let ns = html as NSString
        let i = ns.range(of: "article-content").location
        if i != NSNotFound {
            let gt = ns.range(of: ">", range: NSRange(location: i, length: ns.length - i)).location
            if gt != NSNotFound {
                let start = gt + 1
                let end = FatwaNet.divEnd(html, from: start)
                f.answer = FatwaNet.stripTags(
                    ns.substring(with: NSRange(location: start, length: end - start)))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if f.answer.isEmpty { throw URLError(.cannotParseResponse) }
        return f
    }
}

struct BinBazView: View {
    @State private var kind = 1
    @State private var page = 1
    @State private var refs: [FatwaRef] = []
    @State private var query = ""
    @State private var searchQuery: String?
    @State private var loading = false
    @State private var failed = false
    @State private var loadedKey = ""

    var body: some View {
        fatwaScreen(title: "فتاوى ابن باز") {
            if let sq = searchQuery {
                VStack(alignment: .leading, spacing: 8) {
                    Text("نتائج البحث في الموقع الرسمي عن: \(sq)")
                        .font(.system(size: fs(17), weight: .bold)).foregroundColor(Theme.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(BinBazAPI.source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                    AndroidButton(title: "↩ رجوع لأقسام الفتاوى") {
                        searchQuery = nil
                        loadedKey = ""
                        Task { await loadList(reset: true) }
                    }
                }
                .androidCard()
            } else {
                FatwaHeadCard(source: BinBazAPI.source,
                              note: "تُجلب الفتاوى مباشرة من الموقع الرسمي عند الطلب فقط، ونصها عربي كما في المصدر.") {
                    FatwaSearchRow(hint: "ابحث في فتاوى ابن باز…", query: $query) {
                        let q = query.trimmingCharacters(in: .whitespaces)
                        if !q.isEmpty {
                            searchQuery = q
                            Task { await loadSearch(q) }
                        }
                    }
                }
                ForEach([0, 1], id: \.self) { r in
                    HStack(spacing: 8) {
                        ForEach([1, 2], id: \.self) { c in
                            AndroidButton(title: BinBazAPI.kinds[r * 2 + c - 1],
                                          gold: r * 2 + c == kind) {
                                kind = r * 2 + c
                                page = 1
                                Task { await loadList(reset: true) }
                            }
                        }
                    }
                    .padding(.horizontal, 11).padding(.vertical, 4)
                }
            }
            if loading && refs.isEmpty {
                FatwaLoadingCard(msg: searchQuery == nil
                                ? "جارٍ جلب العناوين من الموقع الرسمي…"
                                : "جارٍ البحث في الموقع الرسمي…")
            } else if failed {
                FatwaErrorCard(source: BinBazAPI.source,
                               siteURL: BinBazAPI.base + "/fatwas/kind/\(kind)") {
                    Task {
                        if let sq = searchQuery { await loadSearch(sq) }
                        else { await loadList(reset: true) }
                    }
                }
            } else if refs.isEmpty && !loading {
                Text("لا نتائج").font(.system(size: fs(16))).foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .androidCard()
            } else {
                ForEach(refs) { ref in
                    NavigationLink {
                        BinBazDetailView(url: ref.url)
                    } label: { FatwaRefCard(title: ref.title) }
                    .buttonStyle(.plain)
                }
                if searchQuery == nil && !refs.isEmpty {
                    FatwaMoreButton(title: loading ? "جارٍ الجلب…" : "المزيد من العناوين ↓") {
                        if !loading {
                            page += 1
                            Task { await loadList(reset: false) }
                        }
                    }
                }
            }
        }
        .task {
            if refs.isEmpty && searchQuery == nil { await loadList(reset: true) }
        }
    }

    @MainActor private func loadList(reset: Bool) async {
        if loading && !reset { return }
        loading = true
        failed = false
        if reset { refs = []; page = 1 }
        let k = kind, p = page
        do {
            let got = try await BinBazAPI.listKind(k, p)
            if reset { refs = got } else { refs += got }
            loadedKey = "list\(k)"
        } catch {
            if refs.isEmpty { failed = true }
        }
        loading = false
    }

    @MainActor private func loadSearch(_ q: String) async {
        loading = true
        failed = false
        refs = []
        do { refs = try await BinBazAPI.search(q) }
        catch { failed = true }
        loading = false
    }
}

struct BinBazDetailView: View {
    let url: String
    @State private var detail: FatwaDetail?
    @State private var failed = false
    var body: some View {
        fatwaScreen(title: "فتاوى ابن باز") {
            if let detail {
                FatwaDetailCard(detail: detail, source: BinBazAPI.source,
                                backTitle: "↩ رجوع للعناوين")
            } else if failed {
                FatwaErrorCard(source: BinBazAPI.source, siteURL: url) {
                    Task { await load() }
                }
            } else {
                FatwaLoadingCard(msg: "جارٍ جلب الفتوى من الموقع الرسمي…")
            }
        }
        .task { if detail == nil { await load() } }
    }
    @MainActor private func load() async {
        failed = false
        do { detail = try await BinBazAPI.fatwa(url) }
        catch { failed = true }
    }
}

// MARK: - فتاوى ابن عثيمين (أشرطة نور على الدرب + بحث + نص وصوت داخل التطبيق)

enum UthaymeenAPI {
    static let base = "https://binothaimeen.net"
    static let api = "https://shekhapi.binothaimeen.net"
    static let cp = "https://shekhcp.binothaimeen.net"
    static let rootID = "e78c2ce4-2d2e-455e-9bae-2b435a10e5d8"
    static let source = "المصدر: موقع الشيخ ابن عثيمين الرسمي binothaimeen.net"
    static let ua = "AlMuadhin-iOS/1.0 (Ibn Uthaymeen fatwas section)"
    static var rootURL: String {
        base + "/ar/voice_library/" + FatwaNet.encPath("اللقاءات والفتاوى") + "/"
            + FatwaNet.encPath("فتاوى نور على الدرب") + "/lesson/" + rootID + "/"
            + FatwaNet.encPath("فتاوى نور على الدرب")
    }

    struct Tape: Identifiable {
        let id: String
        let title: String
        let count: Int
        var url: String {
            UthaymeenAPI.base + "/ar/voice_library/"
                + FatwaNet.encPath("اللقاءات والفتاوى") + "/"
                + FatwaNet.encPath("فتاوى نور على الدرب") + "/lesson/" + id + "/"
                + FatwaNet.encPath(title.trimmingCharacters(in: .whitespaces))
        }
    }

    struct Item: Identifiable {
        var id = ""
        var title = ""
        var text = ""
        var audioURL = ""
        var url: String {
            UthaymeenAPI.base + "/ar/voice_library/lessonDetails/"
                + FatwaNet.encPath("فتاوى نور على الدرب") + "/"
                + FatwaNet.encPath(title.trimmingCharacters(in: .whitespaces)) + "/" + id + "/"
                + FatwaNet.encPath(title.trimmingCharacters(in: .whitespaces))
        }
        var detail: FatwaDetail {
            FatwaDetail(title: title, question: "", answer: text,
                        url: url, audioURL: audioURL)
        }
    }

    static func tapes() async throws -> [Tape] {
        let root = try FatwaNet.json(try await FatwaNet.fetch(
            api + "/course/sections/audio_library/show/" + rootID
                + "/10?getSectionsOneLevel=1", ua: ua))
        let children = FatwaNet.arr(FatwaNet.dict(root["data"])["children"])
        return children.compactMap { c in
            let d = FatwaNet.dict(c)
            let title = FatwaNet.str(FatwaNet.dict(d["title"])["ar"])
                .trimmingCharacters(in: .whitespaces)
            if title.isEmpty { return nil }
            return Tape(id: FatwaNet.str(d["id"]), title: title,
                        count: (d["many_all_lessons_count"] as? NSNumber)?.intValue ?? 0)
        }
    }

    static func tapeFatwas(_ tapeID: String, _ page: Int) async throws -> [Item] {
        let root = try FatwaNet.json(try await FatwaNet.fetch(
            api + "/course/sections/audio_library/many_lessons/" + tapeID
                + "/20?page=\(page)", ua: ua))
        return FatwaNet.arr(root["data"]).map { parseItem(FatwaNet.dict($0)) }
    }

    static func search(_ query: String) async throws -> [Item] {
        let root = try FatwaNet.json(try await FatwaNet.fetch(
            cp + "/api/search-data", ua: ua,
            postJSON: ["pageSize": 15, "searchTerm": query, "type": "audios",
                       "page": 1, "mode": "wide"]))
        return FatwaNet.arr(root["data"]).compactMap { r in
            let d = FatwaNet.dict(r)
            var f = Item()
            f.id = FatwaNet.str(d["id"])
            f.title = FatwaNet.str(FatwaNet.dict(d["title"])["ar"])
                .trimmingCharacters(in: .whitespaces)
            return (!f.id.isEmpty && !f.title.isEmpty) ? f : nil
        }
    }

    static func fatwa(_ id: String) async throws -> Item {
        let root = try FatwaNet.json(try await FatwaNet.fetch(
            api + "/lessons/audios/show/" + id + "/1/1", ua: ua))
        return parseItem(FatwaNet.dict(root["data"]))
    }

    private static func parseItem(_ o: [String: Any]) -> Item {
        var f = Item()
        f.id = FatwaNet.str(o["id"])
        f.title = FatwaNet.str(FatwaNet.dict(o["title"])["ar"])
            .trimmingCharacters(in: .whitespaces)
        let content = FatwaNet.dict(FatwaNet.dict(o["objective"])["content"])
        f.text = FatwaNet.stripTags(FatwaNet.str(content["ar"]))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let audio = FatwaNet.str(o["certificate_url"])
        if audio.hasSuffix(".mp3") { f.audioURL = cp + "/storage/" + audio }
        return f
    }
}

struct UthaymeenView: View {
    @State private var tapes: [UthaymeenAPI.Tape] = []
    @State private var shown = 30
    @State private var query = ""
    @State private var searchQuery: String?
    @State private var results: [UthaymeenAPI.Item] = []
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        fatwaScreen(title: "فتاوى ابن عثيمين") {
            if let sq = searchQuery {
                VStack(alignment: .leading, spacing: 8) {
                    Text("نتائج البحث في الموقع الرسمي عن: \(sq)")
                        .font(.system(size: fs(17), weight: .bold)).foregroundColor(Theme.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(UthaymeenAPI.source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                    AndroidButton(title: "↩ رجوع للأشرطة") { searchQuery = nil }
                }
                .androidCard()
                if loading {
                    FatwaLoadingCard(msg: "جارٍ الجلب من الموقع الرسمي…")
                } else if failed {
                    FatwaErrorCard(source: UthaymeenAPI.source,
                                   siteURL: UthaymeenAPI.rootURL) {
                        Task { await loadSearch(sq) }
                    }
                } else if results.isEmpty {
                    Text("لا نتائج").font(.system(size: fs(16))).foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .androidCard()
                } else {
                    ForEach(results) { item in
                        NavigationLink {
                            UthaymeenDetailView(itemID: item.id, preset: nil,
                                                backTitle: "↩ رجوع للأشرطة")
                        } label: { FatwaRefCard(title: item.title) }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("فتاوى نور على الدرب")
                        .font(.system(size: fs(20), weight: .bold)).foregroundColor(Theme.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(UthaymeenAPI.source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                    Text("تُجلب الأشرطة والفتاوى نصًا وصوتًا مباشرة من الموقع الرسمي عند الطلب فقط.")
                        .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    FatwaSearchRow(hint: "ابحث في فتاوى ابن عثيمين…", query: $query) {
                        let q = query.trimmingCharacters(in: .whitespaces)
                        if !q.isEmpty {
                            searchQuery = q
                            Task { await loadSearch(q) }
                        }
                    }
                }
                .androidCard()
                if loading && tapes.isEmpty {
                    FatwaLoadingCard(msg: "جارٍ الجلب من الموقع الرسمي…")
                } else if failed && tapes.isEmpty {
                    FatwaErrorCard(source: UthaymeenAPI.source,
                                   siteURL: UthaymeenAPI.rootURL) {
                        Task { await loadTapes() }
                    }
                } else {
                    ForEach(Array(tapes.prefix(shown))) { tape in
                        NavigationLink {
                            UthaymeenTapeView(tape: tape)
                        } label: {
                            FatwaRefCard(title: tape.title
                                         + (tape.count > 0 ? "  (\(tape.count) فتوى)" : ""))
                        }
                        .buttonStyle(.plain)
                    }
                    if shown < tapes.count {
                        FatwaMoreButton(title: "المزيد من الأشرطة ↓") { shown += 30 }
                    }
                }
            }
        }
        .task { if tapes.isEmpty { await loadTapes() } }
    }

    @MainActor private func loadTapes() async {
        loading = true
        failed = false
        do { tapes = try await UthaymeenAPI.tapes() }
        catch { failed = true }
        loading = false
    }
    @MainActor private func loadSearch(_ q: String) async {
        loading = true
        failed = false
        results = []
        do { results = try await UthaymeenAPI.search(q) }
        catch { failed = true }
        loading = false
    }
}

struct UthaymeenTapeView: View {
    let tape: UthaymeenAPI.Tape
    @State private var items: [UthaymeenAPI.Item] = []
    @State private var page = 1
    @State private var loading = false
    @State private var failed = false
    @State private var lastCount = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        fatwaScreen(title: "فتاوى ابن عثيمين") {
            VStack(alignment: .leading, spacing: 8) {
                Text(tape.title)
                    .font(.system(size: fs(20), weight: .bold)).foregroundColor(Theme.gold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(UthaymeenAPI.source).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                AndroidButton(title: "رابط الشريط في الموقع الرسمي 🌐") {
                    if let u = FatwaNet.webURL(tape.url) { openURL(u) }
                }
                AndroidButton(title: "↩ رجوع للأشرطة") { dismiss() }
            }
            .androidCard()
            if loading && items.isEmpty {
                FatwaLoadingCard(msg: "جارٍ الجلب من الموقع الرسمي…")
            } else if failed && items.isEmpty {
                FatwaErrorCard(source: UthaymeenAPI.source, siteURL: tape.url) {
                    Task { await load(reset: true) }
                }
            } else {
                ForEach(items) { item in
                    NavigationLink {
                        UthaymeenDetailView(itemID: item.id, preset: item,
                                            backTitle: "↩ رجوع لفتاوى الشريط")
                    } label: { FatwaRefCard(title: item.title) }
                    .buttonStyle(.plain)
                }
                if lastCount >= 20 {
                    FatwaMoreButton(title: loading ? "جارٍ الجلب…" : "المزيد من الفتاوى ↓") {
                        if !loading {
                            page += 1
                            Task { await load(reset: false) }
                        }
                    }
                }
            }
        }
        .task { if items.isEmpty { await load(reset: true) } }
    }

    @MainActor private func load(reset: Bool) async {
        loading = true
        failed = false
        if reset { items = []; page = 1 }
        do {
            let got = try await UthaymeenAPI.tapeFatwas(tape.id, page)
            lastCount = got.count
            if reset { items = got } else { items += got }
        } catch {
            if items.isEmpty { failed = true }
        }
        loading = false
    }
}

struct UthaymeenDetailView: View {
    let itemID: String
    let preset: UthaymeenAPI.Item?
    let backTitle: String
    @State private var item: UthaymeenAPI.Item?
    @State private var failed = false
    var body: some View {
        fatwaScreen(title: "فتاوى ابن عثيمين") {
            if let shown = item ?? preset {
                FatwaDetailCard(detail: shown.detail, source: UthaymeenAPI.source,
                                backTitle: backTitle)
            } else if failed {
                FatwaErrorCard(source: UthaymeenAPI.source,
                               siteURL: UthaymeenAPI.rootURL) {
                    Task { await load() }
                }
            } else {
                FatwaLoadingCard(msg: "جارٍ الجلب من الموقع الرسمي…")
            }
        }
        .task { if preset == nil && item == nil { await load() } }
    }
    @MainActor private func load() async {
        failed = false
        do { item = try await UthaymeenAPI.fatwa(itemID) }
        catch { failed = true }
    }
}

// MARK: - فتاوى عثمان الخميس (أقسام + عناوين + قراءة داخل التطبيق،
// والبحث يفتح بحث الموقع الرسمي نفسه في المتصفح كما أندرويد)

enum KhameesAPI {
    static let base = "https://othmanalkamees.net"
    static let source = "المصدر: موقع الشيخ عثمان الخميس الرسمي othmanalkamees.net"
    static let ua = "AlMuadhin-iOS/1.0 (Othman Al-Khamees fatwas section)"
    static let categories: [(String, String)] = [
        ("الكل", ""), ("الحديث وعلومه", "lhdyth-oaalomh"), ("الرقائق", "lrkk"),
        ("العقيدة", "aqeedah"), ("الفقه وأصوله", "fiqh"),
        ("القرآن وعلومه", "lkrn-oaalomh"), ("المعاملات", "muamalat"),
        ("فقه الدعوة", "fkh-ldaao"), ("متفرقات", "mtfrkt"),
    ]

    static func listURL(_ category: String, _ page: Int) -> String {
        var url = base + "/fatwas" + (category.isEmpty ? "" : "/category/" + category)
        if page > 1 { url += "/page/\(page)" }
        return url
    }
    static func searchURL(_ query: String) -> String {
        base + "/search?q=" + (query.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed) ?? "")
    }

    static func list(_ category: String, _ page: Int) async throws -> [FatwaRef] {
        let html = try await FatwaNet.fetch(listURL(category, page), ua: ua)
        let ns = html as NSString
        let i = ns.range(of: "اقرأ المزيد").location
        let seg = i == NSNotFound ? html
            : ns.substring(from: max(0, i - 3000))
        var seen: [String: String] = [:]
        var order: [String] = []
        for m in FatwaNet.regex("href=\"(/fatwas/[^\"]+)\"[^>]*>(.*?)</a>", seg)
        where m.count > 2 {
            let href = m[1]
            if href.contains("/category/") || href.contains("/page/") { continue }
            let title = FatwaNet.stripTags(m[2])
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            if !title.isEmpty && title.count < 200 && seen[href] == nil {
                seen[href] = title
                order.append(href)
            }
        }
        return order.map { FatwaRef(title: seen[$0] ?? "", url: base + $0) }
    }

    static func fatwa(_ url: String) async throws -> FatwaDetail {
        let html = try await FatwaNet.fetch(url, ua: ua)
        var f = FatwaDetail()
        f.url = url
        if let m = FatwaNet.regex("<title>(.*?)</title>", html).first, m.count > 1 {
            f.title = FatwaNet.stripTags(m[1])
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            if let cut = f.title.range(of: " | ") {
                f.title = String(f.title[..<cut.lowerBound])
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        f.question = FatwaNet.proseText(html, "bg-muted/50 p-4 rounded-lg prose")
        f.answer = FatwaNet.proseText(html, "prose leading-loose")
        if f.answer.isEmpty && !f.question.isEmpty {
            f.answer = f.question
            f.question = ""
        }
        if f.answer.isEmpty { throw URLError(.cannotParseResponse) }
        return f
    }
}

struct KhameesView: View {
    @State private var category = ""
    @State private var page = 1
    @State private var refs: [FatwaRef] = []
    @State private var query = ""
    @State private var loading = false
    @State private var failed = false
    @State private var lastCount = 0
    @Environment(\.openURL) private var openURL

    var body: some View {
        fatwaScreen(title: "فتاوى عثمان الخميس") {
            FatwaHeadCard(source: KhameesAPI.source,
                          note: "تُجلب الفتاوى مباشرة من الموقع الرسمي عند الطلب فقط، ونصها عربي كما في المصدر. البحث يفتح بحث الموقع الرسمي نفسه في المتصفح.") {
                FatwaSearchRow(hint: "ابحث في فتاوى عثمان الخميس…", query: $query) {
                    let q = query.trimmingCharacters(in: .whitespaces)
                    if !q.isEmpty, let u = FatwaNet.webURL(KhameesAPI.searchURL(q)) {
                        openURL(u)
                    }
                }
            }
            ForEach([0, 3, 6], id: \.self) { r in
                HStack(spacing: 8) {
                    ForEach([0, 1, 2], id: \.self) { c in
                        AndroidButton(title: KhameesAPI.categories[r + c].0,
                                      gold: KhameesAPI.categories[r + c].1 == category,
                                      fontSize: 14) {
                            category = KhameesAPI.categories[r + c].1
                            page = 1
                            Task { await load(reset: true) }
                        }
                    }
                }
                .padding(.horizontal, 11).padding(.vertical, 4)
            }
            if loading && refs.isEmpty {
                FatwaLoadingCard(msg: "جارٍ جلب العناوين من الموقع الرسمي…")
            } else if failed && refs.isEmpty {
                FatwaErrorCard(source: KhameesAPI.source,
                               siteURL: KhameesAPI.listURL(category, page)) {
                    Task { await load(reset: true) }
                }
            } else if refs.isEmpty && !loading {
                Text("لا نتائج").font(.system(size: fs(16))).foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .androidCard()
            } else {
                ForEach(refs) { ref in
                    NavigationLink {
                        KhameesDetailView(url: ref.url)
                    } label: { FatwaRefCard(title: ref.title) }
                    .buttonStyle(.plain)
                }
                if lastCount >= 20 {
                    FatwaMoreButton(title: loading ? "جارٍ الجلب…" : "المزيد من العناوين ↓") {
                        if !loading {
                            page += 1
                            Task { await load(reset: false) }
                        }
                    }
                }
            }
        }
        .task { if refs.isEmpty { await load(reset: true) } }
    }

    @MainActor private func load(reset: Bool) async {
        loading = true
        failed = false
        if reset { refs = []; page = 1 }
        do {
            let got = try await KhameesAPI.list(category, page)
            lastCount = got.count
            if reset { refs = got } else { refs += got }
        } catch {
            if refs.isEmpty { failed = true }
        }
        loading = false
    }
}

struct KhameesDetailView: View {
    let url: String
    @State private var detail: FatwaDetail?
    @State private var failed = false
    var body: some View {
        fatwaScreen(title: "فتاوى عثمان الخميس") {
            if let detail {
                FatwaDetailCard(detail: detail, source: KhameesAPI.source,
                                backTitle: "↩ رجوع للعناوين")
            } else if failed {
                FatwaErrorCard(source: KhameesAPI.source, siteURL: url) {
                    Task { await load() }
                }
            } else {
                FatwaLoadingCard(msg: "جارٍ جلب الفتوى من الموقع الرسمي…")
            }
        }
        .task { if detail == nil { await load() } }
    }
    @MainActor private func load() async {
        failed = false
        do { detail = try await KhameesAPI.fatwa(url) }
        catch { failed = true }
    }
}
