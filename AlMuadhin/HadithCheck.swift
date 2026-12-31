import SwiftUI

// MARK: - التأكد من صحة الحديث (طلب عمر، آيفون/آيباد)
// بنفس طريقة الفتاوى: جلب مباشر عند الضغط فقط من مصدره،
// عرض كما ورد مع سطر المصدر وزر «فتح الأصل»، وبلا أي
// تخزين أو جمع للأحكام داخل التطبيق. الواجهة الرسمية
// المجانية بلا مفتاح: hdith.com/api/v1/hadiths/check
// وأصل الأحكام من الدرر السنية dorar.net. كل حكم يُعرض
// مع المحدث وكتابه، وعدم العثور لا يعني أن الحديث موضوع.
// حد المصدر 30 طلبًا في الدقيقة؛ عند 429 نعرض مدة
// الانتظار من Retry-After. يُرسل نص البحث فقط، ولا أي
// بيانات شخصية، ويحتاج إنترنت.

struct HadithResult: Decodable {
    var text: String?
    var narrator: String?
    var scholar: String?
    var book: String?
    var pageOrNumber: String?
    var verdict: String?

    enum CodingKeys: String, CodingKey {
        case text, narrator, scholar, book, verdict
        case pageOrNumber = "page_or_number"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        narrator = try c.decodeIfPresent(String.self, forKey: .narrator)
        scholar = try c.decodeIfPresent(String.self, forKey: .scholar)
        book = try c.decodeIfPresent(String.self, forKey: .book)
        verdict = try c.decodeIfPresent(String.self, forKey: .verdict)
        // الصفحة/الرقم قد يرد نصًا أو رقمًا حسب المصدر
        if let s = try? c.decodeIfPresent(String.self,
                                          forKey: .pageOrNumber) {
            pageOrNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self,
                                                 forKey: .pageOrNumber) {
            pageOrNumber = String(n)
        } else {
            pageOrNumber = nil
        }
    }
}

struct HadithResponse: Decodable {
    var data: [HadithResult]
    var source: String?
    var moreURL: String?
    var note: String?

    enum CodingKeys: String, CodingKey {
        case data, source, note
        case moreURL = "more_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        data = (try? c.decodeIfPresent([HadithResult].self,
                                       forKey: .data)) ?? []
        source = try c.decodeIfPresent(String.self, forKey: .source)
        moreURL = try c.decodeIfPresent(String.self, forKey: .moreURL)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }
}

enum HadithCheckError: Error {
    case rateLimited(seconds: Int?)
    case network
    case server
}

enum HadithCheckAPI {
    static let siteURL = "https://hdith.com"
    static let dorarURL = "https://dorar.net"

    /// جلسة عابرة بلا كاش ولا كوكيز: النتائج لا تُحفظ أبدًا.
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.urlCache = nil
        cfg.httpCookieStorage = nil
        cfg.timeoutIntervalForRequest = 25
        return URLSession(configuration: cfg)
    }()

    static func check(query: String) async throws -> HadithResponse {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "hdith.com"
        comps.path = "/api/v1/hadiths/check"
        comps.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = comps.url else { throw HadithCheckError.server }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("AlMuadhin-iOS (hadith check section)",
                     forHTTPHeaderField: "User-Agent")
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch is CancellationError {
            throw CancellationError()
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw HadithCheckError.network
        }
        guard let http = resp as? HTTPURLResponse else {
            throw HadithCheckError.server
        }
        if http.statusCode == 429 {
            throw HadithCheckError.rateLimited(
                seconds: retryAfterSeconds(http))
        }
        guard http.statusCode == 200 else {
            throw HadithCheckError.server
        }
        do {
            return try JSONDecoder().decode(HadithResponse.self,
                                            from: data)
        } catch {
            throw HadithCheckError.server
        }
    }

    /// Retry-After: ثوانٍ أو تاريخ HTTP.
    private static func retryAfterSeconds(
        _ http: HTTPURLResponse) -> Int? {
        guard let raw = http.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespaces), !raw.isEmpty
        else { return nil }
        if let s = Int(raw) { return max(1, s) }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = fmt.date(from: raw) {
            return max(1, Int(date.timeIntervalSinceNow.rounded(.up)))
        }
        return nil
    }

    /// رابط الأصل كما ورد، بشرط أن يكون https على نطاق
    /// الدرر السنية أو hdith.com حتى لا يفتح رابط غريب.
    static func originalURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw),
              url.scheme == "https", let host = url.host else {
            return nil
        }
        let ok = host == "dorar.net" || host.hasSuffix(".dorar.net")
            || host == "hdith.com" || host.hasSuffix(".hdith.com")
        return ok ? url : nil
    }
}

struct HadithCheckView: View {
    @Environment(\.openURL) private var openURL
    @State private var query = ""
    @State private var loading = false
    @State private var results: [HadithResult]? = nil
    @State private var sourceLine = ""
    @State private var moreURL: String? = nil
    @State private var note: String? = nil
    @State private var errorText: String? = nil
    @State private var searchedQuery = ""
    @State private var generation = 0
    @State private var searchTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(title: "التأكد من صحة الحديث")
            ScrollView {
                VStack(spacing: 0) {
                    headCard
                    if loading {
                        FatwaLoadingCard(
                            msg: "جارٍ البحث في المصدر… يحتاج إنترنت")
                    } else if let errorText {
                        errorCard(errorText)
                    } else if let results {
                        if results.isEmpty {
                            emptyCard
                        } else {
                            resultsSection(results)
                        }
                    }
                }
                // آيباد طولًا وعرضًا: المحتوى بعرض مقروء
                // متمركز، وبطاقات النتائج شبكة تتسع حسب
                // العرض الفعلي؛ الآيفون عمود واحد كما هو.
                .frame(maxWidth: isPadDevice ? 1100 : .infinity)
                .frame(maxWidth: .infinity)
                .padding(.top, 6).padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .environment(\.layoutDirection, .rightToLeft)
        .onDisappear {
            // الخروج يلغي البحث الجاري ولا يحفظ شيئًا
            generation += 1
            searchTask?.cancel()
            searchTask = nil
            loading = false
        }
    }

    private var headCard: some View {
        FatwaHeadCard(
            source: "المصدر: hdith.com — وأصل الأحكام من الدرر السنية dorar.net",
            note: "اكتب نص الحديث أو جزءًا منه ثم اضغط بحث. يُجلب الحكم مباشرة من المصدر عند الضغط فقط ويحتاج إنترنت، ولا تُحفظ النتائج داخل التطبيق. عدم العثور على نتيجة لا يعني أن الحديث موضوع؛ جرّب كلمات أخرى أو تحقق من الأصل.") {
            FatwaSearchRow(hint: "اكتب نص الحديث…", query: $query) {
                search()
            }
            HStack(spacing: 8) {
                AndroidButton(title: "فتح hdith.com 🌐") {
                    if let u = URL(string: HadithCheckAPI.siteURL) {
                        openURL(u)
                    }
                }
                .frame(maxWidth: .infinity)
                AndroidButton(title: "الدرر السنية dorar.net 🌐") {
                    if let u = URL(string: HadithCheckAPI.dorarURL) {
                        openURL(u)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 8)
        }
    }

    private func resultsSection(_ results: [HadithResult]) -> some View {
        VStack(spacing: 0) {
            Text("عدد النتائج المعروضة كما وردت: \(arabicNum(results.count))")
                .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 2)
            LazyVGrid(columns: [GridItem(
                        .adaptive(minimum: isPadDevice ? 360 : 280),
                        spacing: 12, alignment: .top)],
                      spacing: 0) {
                ForEach(Array(results.enumerated()), id: \.offset) { pair in
                    resultCard(pair.element)
                }
            }
            sourceCard
        }
    }

    /// كل حكم مع المحدث وكتابه كما وردا؛ ما غاب من المصدر
    /// يظهر «غير مذكور في المصدر» ولا يُخترع.
    private func resultCard(_ r: HadithResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let text = clean(r.text) {
                Text(text)
                    .font(.system(size: fs(18)))
                    .foregroundColor(Theme.text)
                    .lineSpacing(fs(9))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("الحكم: \(clean(r.verdict) ?? "غير مذكور في المصدر")")
                .font(.system(size: fs(17), weight: .bold))
                .foregroundColor(Theme.gold)
                .lineSpacing(fs(8))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("المحدث: \(clean(r.scholar) ?? "غير مذكور في المصدر")")
                .font(.system(size: fs(15))).foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("الكتاب: \(clean(r.book) ?? "غير مذكور في المصدر")"
                 + (clean(r.pageOrNumber).map { " — الصفحة/الرقم: \($0)" }
                    ?? ""))
                .font(.system(size: fs(15))).foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let narrator = clean(r.narrator) {
                Text("الراوي: \(narrator)")
                    .font(.system(size: fs(14)))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .androidCard(outerH: 7)
    }

    /// سطر المصدر كما ورد وزر فتح الأصل (more_url).
    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(sourceLine.isEmpty
                 ? "المصدر: hdith.com — وأصل الأحكام من الدرر السنية dorar.net"
                 : "المصدر كما ورد: \(sourceLine) — عبر hdith.com")
                .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let note = clean(note) {
                Text(note)
                    .font(.system(size: fs(14)))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let url = HadithCheckAPI.originalURL(moreURL) {
                AndroidButton(title: "فتح الأصل 🌐") { openURL(url) }
            }
        }
        .androidCard()
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("لا توجد نتائج لهذا النص في المصدر.")
                .font(.system(size: fs(16), weight: .bold))
                .foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("عدم العثور لا يعني أن الحديث موضوع؛ جرّب كلمات أقل أو صياغة أخرى، أو تحقق من الأصل في الدرر السنية.")
                .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let note = clean(note) {
                Text(note)
                    .font(.system(size: fs(14)))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("المصدر: hdith.com — وأصل الأحكام من الدرر السنية dorar.net")
                .font(.system(size: fs(14))).foregroundColor(Theme.muted)
            if let url = HadithCheckAPI.originalURL(moreURL) {
                AndroidButton(title: "فتح الأصل 🌐") { openURL(url) }
            }
        }
        .androidCard()
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.system(size: fs(16))).foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("المصدر: hdith.com — وأصل الأحكام من الدرر السنية dorar.net")
                .font(.system(size: fs(14))).foregroundColor(Theme.muted)
            AndroidButton(title: "حاول مرة أخرى ↻") {
                query = searchedQuery
                search()
            }
            AndroidButton(title: "فتح hdith.com 🌐") {
                if let u = URL(string: HadithCheckAPI.siteURL) {
                    openURL(u)
                }
            }
        }
        .androidCard()
    }

    private func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(
            in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// بحث عند الضغط فقط (زر بحث أو إدخال)، بلا بحث تلقائي
    /// أثناء الكتابة وبلا تخزين للنتائج.
    private func search() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !loading else { return }
        guard !q.isEmpty else {
            results = nil
            errorText = "اكتب نص الحديث أو جزءًا منه أولًا ثم اضغط بحث."
            return
        }
        guard q.count <= 500 else {
            results = nil
            errorText = "النص طويل؛ اكتب جزءًا أقصر من الحديث ثم اضغط بحث."
            return
        }
        searchedQuery = q
        loading = true
        errorText = nil
        results = nil
        generation += 1
        let gen = generation
        searchTask?.cancel()
        searchTask = Task { @MainActor in
            do {
                let resp = try await HadithCheckAPI.check(query: q)
                guard gen == generation, !Task.isCancelled else { return }
                results = resp.data
                sourceLine = resp.source ?? ""
                moreURL = resp.moreURL
                note = resp.note
            } catch is CancellationError {
                guard gen == generation else { return }
            } catch HadithCheckError.rateLimited(let seconds) {
                guard gen == generation else { return }
                if let seconds {
                    errorText = "طلبات كثيرة في وقت قصير (حد المصدر ٣٠ طلبًا في الدقيقة). انتظر \(arabicNum(seconds)) ثانية ثم حاول مرة أخرى."
                } else {
                    errorText = "طلبات كثيرة في وقت قصير (حد المصدر ٣٠ طلبًا في الدقيقة). انتظر قليلًا ثم حاول مرة أخرى."
                }
            } catch HadithCheckError.network {
                guard gen == generation else { return }
                errorText = "تعذّر الاتصال بالمصدر — هذا القسم يحتاج إنترنت. تحقق من الاتصال ثم حاول مرة أخرى."
            } catch {
                guard gen == generation else { return }
                errorText = "تعذّر جلب النتيجة من المصدر الآن. حاول مرة أخرى بعد قليل، أو افتح hdith.com مباشرة."
            }
            if gen == generation { loading = false }
        }
    }
}
