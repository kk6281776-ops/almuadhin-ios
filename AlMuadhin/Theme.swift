import SwiftUI
import UIKit

/// آيباد/شاشة كبيرة: شكل أكبر متناسق، والآيفون كما هو تمامًا.
let isPadDevice = UIDevice.current.userInterfaceIdiom == .pad

/// عامل حجم خط التطبيق كما أندرويد: خيار «حجم الخط» (0.9/1/1.15/1.3)
/// مضروبًا في عامل «أصحاب الهمم» 1.18، يطبَّق على نصوص التطبيق كلها.
/// خط المصحف المضبوط بأزراره +/− لا يتأثر به كما أندرويد.
var appFontScale: CGFloat = 1
func fs(_ size: CGFloat) -> CGFloat { size * appFontScale * (isPadDevice ? 1.22 : 1) }

/// خط المصحف الرسمي لمجمع الملك فهد KFGQPC HAFS Uthmanic
/// Script v3.0 (uthmanic-hafs.ttf، نفس ملف أندرويد/هواوي
/// حرفيًا) مع نص مصحف المدينة حفص KFGQPC UthmanicHafs
/// v3.0 كما هو دون أي تعديل، فيعرض الهمزات والألفات
/// الخنجرية والوصل وعلامات الوقف والسجدة والربع وعلامة
/// نهاية الآية ۝ كما في المطبوع، مثل «وَبِٱلۡأٓخِرَةِ»
/// و«أُوْلَٰٓئِكَ» و«ٱلصَّلَوٰةَ». اسم PostScript داخل
/// الملف KFGQPCHAFSUthmanicScript-Regula واسم العائلة
/// KFGQPC HAFS Uthmanic Script؛ نجرب الاثنين، وإن غاب
/// الخط لأي سبب يرجع لخط النظام حتى لا يختفي النص أبدًا.
func mushafFont(_ size: CGFloat) -> Font {
    for name in ["KFGQPCHAFSUthmanicScript-Regula",
                 "KFGQPC HAFS Uthmanic Script"] {
        if UIFont(name: name, size: size) != nil {
            return .custom(name, size: size)
        }
    }
    return .system(size: size)
}

/// أعمدة شبكة الشاشات الكبيرة حسب العرض الفعلي (طول/عرض/تقسيم):
/// بطاقات متساوية تملأ العرض بدل بطاقتين ممتدتين وفراغات ميتة.
func padColumns(width: CGFloat, minCard: CGFloat, maxColumns: Int) -> Int {
    guard isPadDevice, width > 0 else { return 2 }
    return min(maxColumns, max(2, Int((width + 12) / (minCard + 12))))
}

/// لوحة أندرويد 1.46 الحرفية (BgTheme البني الداكن + Accent ذهبي هادئ).
enum Theme {
    static var bg: Color {
        let hex = UserDefaults.standard.string(forKey: "bgHex") ?? ""
        return hex.isEmpty ? Color(red: 20/255, green: 14/255, blue: 8/255)
            : Color(hex: hex)
    }
    static let card = Color(red: 36/255, green: 23/255, blue: 12/255)
    static let card2 = Color(red: 43/255, green: 28/255, blue: 16/255)
    static let bar = Color(red: 29/255, green: 18/255, blue: 8/255)
    static let text = Color(red: 245/255, green: 234/255, blue: 214/255)
    static var gold: Color {
        Color(hex: UserDefaults.standard.string(forKey: "accent") ?? "#C9AD7A")
    }
    // Accent.muted(gold) / stroke / dark / softFill محسوبة من كود أندرويد
    static let muted = Color(red: 197/255, green: 183/255, blue: 158/255)
    static let stroke = Color(red: 92/255, green: 78/255, blue: 54/255)
    static let goldDark = Color(red: 132/255, green: 112/255, blue: 77/255)
    static let soft = Color(red: 69/255, green: 53/255, blue: 34/255)
    static let inkOnGold = Color(red: 32/255, green: 24/255, blue: 14/255)
    static let iconCircle = Color(red: 78/255, green: 60/255, blue: 39/255)
    // المصحف
    static var mBgNight: Color { bg }
    static let mCardNight = card
    static let mBgDay = Color(red: 247/255, green: 239/255, blue: 216/255)
    static let mCardDay = Color(red: 255/255, green: 251/255, blue: 238/255)
    static let mTextDay = Color(red: 58/255, green: 38/255, blue: 16/255)
    static let mMutedDay = Color(red: 122/255, green: 94/255, blue: 58/255)
}

func arabicNum(_ v: Int) -> String {
    let digits: [Character] = ["٠","١","٢","٣","٤","٥","٦","٧","٨","٩"]
    return String(String(v).map { ch in
        ch.isNumber ? digits[Int(String(ch))!] : ch
    })
}

/// بطاقة أندرويد: CARD بحد STROKE وزوايا 18 وهوامش 14/7 وحشوة 16/14.
struct AndroidCard: ViewModifier {
    var fill: Color = Theme.card
    var radius: CGFloat = 18
    var innerH: CGFloat = 16
    var innerV: CGFloat = 14
    var outerH: CGFloat = 14
    var outerV: CGFloat = 7
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, innerH).padding(.vertical, innerV)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill)
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.stroke, lineWidth: 1))
            .cornerRadius(radius)
            .padding(.horizontal, outerH).padding(.vertical, outerV)
    }
}
extension View {
    func androidCard(fill: Color = Theme.card, radius: CGFloat = 18,
                     innerH: CGFloat = 16, innerV: CGFloat = 14,
                     outerH: CGFloat = 14, outerV: CGFloat = 7) -> some View {
        modifier(AndroidCard(fill: fill, radius: radius, innerH: innerH,
                             innerV: innerV, outerH: outerH, outerV: outerV))
    }
}

/// حامل أيقونة القسم: دائرة 48 ناعمة بلون التمييز وحد ذهبي داكن.
struct IconHolder: View {
    let kind: String
    var size: CGFloat = 48
    var body: some View {
        ZStack {
            Circle().fill(Theme.iconCircle)
                .overlay(Circle().stroke(Theme.goldDark, lineWidth: 1))
            DrawnIcon(kind: kind, color: Theme.gold)
        }
        .frame(width: size, height: size)
    }
}

/// أيقونات أندرويد المرسومة نفسها (IconView، صندوق 48) منقولة رسمًا برسم.
struct DrawnIcon: View {
    let kind: String
    var color: Color = Theme.gold
    var filled: Bool = false
    var body: some View {
        Canvas { ctx, size in
            let bb = bbox()
            let maxDim = max(bb.2 - bb.0, bb.3 - bb.1) + (filled ? 0 : 3.7)
            let target: CGFloat = filled ? 0.90 : 0.79
            let scale = min(size.width, size.height) * target / maxDim
            let ox = size.width / 2 - (bb.0 + bb.2) / 2 * scale
            let oy = size.height / 2 - (bb.1 + bb.3) / 2 * scale
            func X(_ v: CGFloat) -> CGFloat { ox + v * scale }
            func Y(_ v: CGFloat) -> CGFloat { oy + v * scale }
            func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: X(x), y: Y(y)) }
            let lw = 3.7 * scale
            let style = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
            func stroke(_ path: Path, _ c: Color? = nil, width: CGFloat? = nil) {
                ctx.stroke(path, with: .color(c ?? color),
                           style: StrokeStyle(lineWidth: width ?? lw, lineCap: .round, lineJoin: .round))
            }
            func fill(_ path: Path, _ c: Color? = nil) { ctx.fill(path, with: .color(c ?? color)) }
            func line(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) {
                var p = Path(); p.move(to: P(a, b)); p.addLine(to: P(c, d)); stroke(p)
            }
            func poly(_ close: Bool, _ pts: [CGFloat]) {
                var p = Path()
                for i in stride(from: 0, to: pts.count, by: 2) {
                    if i == 0 { p.move(to: P(pts[i], pts[i+1])) }
                    else { p.addLine(to: P(pts[i], pts[i+1])) }
                }
                if close { p.closeSubpath() }
                stroke(p)
            }
            func polyFill(_ pts: [CGFloat], _ c: Color? = nil) {
                var p = Path()
                for i in stride(from: 0, to: pts.count, by: 2) {
                    if i == 0 { p.move(to: P(pts[i], pts[i+1])) }
                    else { p.addLine(to: P(pts[i], pts[i+1])) }
                }
                p.closeSubpath(); fill(p, c)
            }
            func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
                stroke(Path(ellipseIn: CGRect(x: X(cx-r), y: Y(cy-r), width: 2*r*scale, height: 2*r*scale)))
            }
            func dot(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
                fill(Path(ellipseIn: CGRect(x: X(cx-r), y: Y(cy-r), width: 2*r*scale, height: 2*r*scale)))
            }
            func crescent(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
                ctx.drawLayer { layer in
                    layer.fill(Path(ellipseIn: CGRect(x: X(cx-r), y: Y(cy-r),
                                                      width: 2*r*scale, height: 2*r*scale)),
                               with: .color(color))
                    layer.blendMode = .destinationOut
                    let r2 = r * 0.86
                    layer.fill(Path(ellipseIn: CGRect(x: X(cx + r*0.48 - r2), y: Y(cy - r*0.34 - r2),
                                                      width: 2*r2*scale, height: 2*r2*scale)),
                               with: .color(.black))
                }
            }
            func sparkle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
                let i = r * 0.34
                polyFill([cx,cy-r, cx+i,cy-i, cx+r,cy, cx+i,cy+i, cx,cy+r, cx-i,cy+i, cx-r,cy, cx-i,cy-i])
            }
            func rrect(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ rad: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: X(a), y: Y(b), width: (c-a)*scale, height: (d-b)*scale),
                     cornerRadius: rad * scale)
            }
            _ = style
            if filled { drawFilled(ctx: &ctx, size: size, X: X, Y: Y, P: P, scale: scale,
                                   rrect: rrect); return }
            switch kind {
            case "home":
                poly(false, [6,23, 24,8, 42,23]); poly(false, [11,20, 11,40, 37,40, 37,20])
                poly(false, [19,40, 19,29, 29,29, 29,40])
            case "kaaba":
                poly(true, [11,19, 33,19, 33,39, 11,39])
                poly(false, [11,19, 17,10, 39,10, 33,19]); poly(false, [39,10, 39,30, 33,39])
                line(11,25,33,25); line(33,25,39,19); poly(false, [19,39, 19,30, 25,30, 25,39])
            case "book":
                var p = Path()
                p.move(to: P(24,14))
                p.addCurve(to: P(7,11), control1: P(18,10), control2: P(12,9))
                p.addLine(to: P(7,38))
                p.addCurve(to: P(24,41), control1: P(12,36), control2: P(18,37))
                p.addCurve(to: P(41,38), control1: P(30,37), control2: P(36,36))
                p.addLine(to: P(41,11))
                p.addCurve(to: P(24,14), control1: P(36,9), control2: P(30,10))
                stroke(p); line(24,14,24,41)
                line(11,19,20,18); line(28,18,37,19); line(11,26,20,25); line(28,25,37,26)
            case "star":
                var pts: [CGFloat] = []
                for i in 0..<10 {
                    let a = -Double.pi/2 + Double(i) * Double.pi/5
                    let r: CGFloat = i % 2 == 0 ? 17.5 : 7.4
                    pts += [24 + r * CGFloat(cos(a)), 24 + r * CGFloat(sin(a))]
                }
                poly(true, pts)
            case "sunrise":
                var p = Path()
                p.addArc(center: P(24,30), radius: 11*scale,
                         startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                stroke(p)
                line(24,8,24,13); line(12,13,15,17); line(36,13,33,17)
                line(7,24,11,26); line(41,24,37,26); line(6,36,42,36); line(13,42,35,42)
            case "sun":
                circle(24,24,9.5)
                for i in 0..<8 {
                    let a = Double(i) * Double.pi/4
                    line(24+13.5*CGFloat(cos(a)), 24+13.5*CGFloat(sin(a)),
                         24+18*CGFloat(cos(a)), 24+18*CGFloat(sin(a)))
                }
            case "moon": crescent(20,25,15.5); sparkle(37,12,6.5)
            case "moonFull":
                circle(24,24,16.5); circle(19,20,3.2); circle(29,29,2.4); dot(30,17,1.4)
            case "sleep":
                crescent(18,26,14.5); poly(false, [31,8, 42,8, 31,19, 42,19])
            case "mosque":
                var p = Path()
                p.move(to: P(14,40)); p.addLine(to: P(14,29))
                p.addCurve(to: P(24,12), control1: P(14,21), control2: P(20,19))
                p.addCurve(to: P(34,29), control1: P(28,19), control2: P(34,21))
                p.addLine(to: P(34,40)); stroke(p)
                line(24,12,24,8); dot(24,7,1.6)
                line(9,18,9,40); line(39,18,39,40); dot(9,15,1.8); dot(39,15,1.8); line(6,40,42,40)
            case "alarm":
                circle(24,27,14); line(24,27,24,19); line(24,27,30,30)
                line(14,16,8,9); line(34,16,40,9); line(15,39,12,44); line(33,39,36,44)
            case "sparkle": sparkle(20,25,16); sparkle(37,11,7); dot(38,34,1.6)
            case "arch":
                var p = Path()
                p.move(to: P(11,41)); p.addLine(to: P(11,23))
                p.addCurve(to: P(24,6), control1: P(11,14), control2: P(18,12))
                p.addCurve(to: P(37,23), control1: P(30,12), control2: P(37,14))
                p.addLine(to: P(37,41)); stroke(p)
                sparkle(24,26,7.5); line(7,41,41,41)
            case "shield":
                poly(true, [24,5, 40,10, 40,24, 32,38, 24,44, 16,38, 8,24, 8,10])
                poly(false, [16,24, 22,30, 32,17])
            case "hands":
                var l = Path(); l.move(to: P(22,42))
                l.addCurve(to: P(13,14), control1: P(13,36), control2: P(10,26))
                l.addCurve(to: P(22,42), control1: P(18,20), control2: P(21,28))
                stroke(l)
                var r = Path(); r.move(to: P(26,42))
                r.addCurve(to: P(35,14), control1: P(35,36), control2: P(38,26))
                r.addCurve(to: P(26,42), control1: P(30,20), control2: P(27,28))
                stroke(r); sparkle(24,9,5)
            case "beads":
                for i in 0..<12 {
                    let a = Double(i) * Double.pi/6
                    dot(24+14.5*CGFloat(cos(a)), 20+14.5*CGFloat(sin(a)), 2.5)
                }
                line(24,35,24,40); line(24,40,19,44); line(24,40,29,44)
            case "sprout":
                var s = Path(); s.move(to: P(24,42))
                s.addCurve(to: P(24,22), control1: P(24,34), control2: P(24,28)); stroke(s)
                var ll = Path(); ll.move(to: P(24,27))
                ll.addCurve(to: P(9,11), control1: P(15,27), control2: P(9,20))
                ll.addCurve(to: P(24,27), control1: P(18,11), control2: P(24,18)); stroke(ll)
                var rr = Path(); rr.move(to: P(24,22))
                rr.addCurve(to: P(39,8), control1: P(24,13), control2: P(30,8))
                rr.addCurve(to: P(24,22), control1: P(39,17), control2: P(33,22)); stroke(rr)
                line(13,42,35,42)
            case "check": circle(24,24,17.5); poly(false, [15,24, 22,31, 34,16])
            case "calendar":
                stroke(rrect(8,12,40,41,4)); line(8,20,40,20)
                line(16,7,16,15); line(32,7,32,15)
                dot(16,27,1.7); dot(24,27,1.7); dot(32,27,1.7); dot(16,34,1.7); dot(24,34,1.7)
            case "lantern":
                line(24,4,24,9); line(15,9,33,9)
                poly(true, [14,13, 34,13, 38,24, 34,37, 14,37, 10,24])
                crescent(23,25,7.5); line(17,42,31,42)
            case "grid":
                for gy in 0..<2 { for gx in 0..<2 {
                    stroke(rrect(CGFloat(8+gx*19), CGFloat(8+gy*19),
                                 CGFloat(21+gx*19), CGFloat(21+gy*19), 3.5))
                } }
            case "gear":
                circle(24,24,13)
                for i in 0..<8 {
                    let a = Double(i) * Double.pi/4
                    line(24+15.5*CGFloat(cos(a)), 24+15.5*CGFloat(sin(a)),
                         24+20*CGFloat(cos(a)), 24+20*CGFloat(sin(a)))
                }
                circle(24,24,5.5)
            case "compass":
                circle(24,24,17); poly(true, [24,11, 28.5,24, 24,37, 19.5,24]); dot(24,24,1.8)
            case "clock":
                circle(24,24,17); line(24,24,24,14); line(24,24,31,27); dot(24,24,1.8)
            default: circle(24,24,16.5)
            }
        }
    }

    private func bbox() -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        if filled {
            switch kind {
            case "home": return (5,5,43,41)
            case "kaaba": return (11,10,39,39)
            case "book": return (7,9,41,41)
            case "grid": return (8,8,40,40)
            case "gear": return (4.5,4.5,43.5,43.5)
            default: return (7.5,7.5,40.5,40.5)
            }
        }
        switch kind {
        case "home": return (6,8,42,40)
        case "clock", "compass": return (7,7,41,41)
        case "kaaba": return (11,10,39,39)
        case "book": return (7,9,41,41)
        case "star": return (6.5,6.5,41.5,38.5)
        case "sunrise": return (6,8,42,42)
        case "sun": return (6,6,42,42)
        case "moon": return (4.5,5.5,43.5,40.5)
        case "moonFull": return (7.5,7.5,40.5,40.5)
        case "sleep": return (3.5,8,42,40.5)
        case "mosque": return (6,5.4,42,40)
        case "alarm": return (8,9,40,44)
        case "sparkle": return (4,4,44,41)
        case "arch": return (7,6,41,41)
        case "shield": return (8,5,40,44)
        case "hands": return (10,4,38,42)
        case "beads": return (7,3,41,44)
        case "sprout": return (9,8,39,42)
        case "check": return (6.5,6.5,41.5,41.5)
        case "calendar": return (8,7,40,41)
        case "lantern": return (10,4,38,42)
        case "grid": return (8,8,40,40)
        case "gear": return (4,4,44,44)
        default: return (7.5,7.5,40.5,40.5)
        }
    }

    /// الممتلئ للشريط السفلي كما أندرويد: صورة ظلية وتفاصيل مقصوصة.
    private func drawFilled(ctx: inout GraphicsContext, size: CGSize,
                            X: (CGFloat) -> CGFloat, Y: (CGFloat) -> CGFloat,
                            P: (CGFloat, CGFloat) -> CGPoint, scale: CGFloat,
                            rrect: (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) -> Path) {
        ctx.drawLayer { layer in
        func fillL(_ path: Path, _ c: Color?) { layer.fill(path, with: .color(c ?? color)) }
        func polyFillL(_ pts: [CGFloat], _ c: Color?) {
            var p = Path()
            for i in stride(from: 0, to: pts.count, by: 2) {
                if i == 0 { p.move(to: P(pts[i], pts[i+1])) }
                else { p.addLine(to: P(pts[i], pts[i+1])) }
            }
            p.closeSubpath(); fillL(p, c)
        }
        switch kind {
        case "home":
            polyFillL([24,5, 43,21, 38,21, 38,41, 10,41, 10,21, 5,21], nil)
            layer.blendMode = .destinationOut
            layer.fill(rrect(20,29,28,41,4), with: .color(.black))
        case "kaaba":
            polyFillL([11,19, 17,10, 39,10, 39,30, 33,39, 11,39], nil)
            polyFillL([33,19, 39,10, 39,30, 33,39], Color.black.opacity(0.27))
            polyFillL([11,19, 17,10, 39,10, 33,19], Color.white.opacity(0.18))
            layer.blendMode = .destinationOut
            var p = Path(); p.move(to: P(11,25)); p.addLine(to: P(33,25)); p.addLine(to: P(39,19))
            layer.stroke(p, with: .color(.black),
                         style: StrokeStyle(lineWidth: 3.2*scale, lineCap: .round, lineJoin: .round))
            layer.fill(Path(CGRect(x: X(19), y: Y(30), width: 6*scale, height: 9*scale)),
                       with: .color(.black))
        case "book":
            var p = Path()
            p.move(to: P(24,14))
            p.addCurve(to: P(7,11), control1: P(18,10), control2: P(12,9))
            p.addLine(to: P(7,38))
            p.addCurve(to: P(24,41), control1: P(12,36), control2: P(18,37))
            p.addCurve(to: P(41,38), control1: P(30,37), control2: P(36,36))
            p.addLine(to: P(41,11))
            p.addCurve(to: P(24,14), control1: P(36,9), control2: P(30,10))
            p.closeSubpath(); fillL(p, nil)
            layer.blendMode = .destinationOut
            func cut(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ w: CGFloat) {
                var q = Path(); q.move(to: P(a,b)); q.addLine(to: P(c,d))
                layer.stroke(q, with: .color(.black),
                             style: StrokeStyle(lineWidth: w*scale, lineCap: .round))
            }
            cut(24,14,24,41,2.6)
            cut(11,20,20,19,2.4); cut(28,19,37,20,2.4)
            cut(11,27,20,26,2.4); cut(28,26,37,27,2.4)
        case "grid":
            for gy in 0..<2 { for gx in 0..<2 {
                fillL(rrect(CGFloat(8+gx*19), CGFloat(8+gy*19),
                           CGFloat(21+gx*19), CGFloat(21+gy*19), 4), nil)
            } }
        case "gear":
            for i in 0..<8 {
                let a = Double(i) * Double.pi/4, d = 0.20
                polyFillL([24+12.5*CGFloat(cos(a-d)), 24+12.5*CGFloat(sin(a-d)),
                          24+19.5*CGFloat(cos(a-d*0.72)), 24+19.5*CGFloat(sin(a-d*0.72)),
                          24+19.5*CGFloat(cos(a+d*0.72)), 24+19.5*CGFloat(sin(a+d*0.72)),
                          24+12.5*CGFloat(cos(a+d)), 24+12.5*CGFloat(sin(a+d))], nil)
            }
            fillL(Path(ellipseIn: CGRect(x: X(10), y: Y(10), width: 28*scale, height: 28*scale)), nil)
            layer.blendMode = .destinationOut
            layer.fill(Path(ellipseIn: CGRect(x: X(18), y: Y(18), width: 12*scale, height: 12*scale)),
                       with: .color(.black))
        default:
            fillL(Path(ellipseIn: CGRect(x: X(7.5), y: Y(7.5), width: 33*scale, height: 33*scale)), nil)
        }
        }
    }
}
