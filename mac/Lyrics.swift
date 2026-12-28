import SwiftUI

func lyricFont(_ size: Double, _ choice: Int) -> Font {
    switch choice {
    case 1: return .custom("Futura-Bold", size: size)
    case 2: return .custom("AvenirNext-Heavy", size: size)
    case 3: return .custom("Didot-Bold", size: size)
    case 4: return .system(size: size, weight: .bold, design: .serif)
    case 5: return .custom("HelveticaNeue-CondensedBlack", size: size)
    case 6: return .system(size: size, weight: .bold, design: .monospaced)
    case 7: return .custom("SnellRoundhand-Black", size: size)
    default: return .system(size: size, weight: .heavy)
    }
}

// One word that fills with colour from its first letter to its last.
struct FlowWord: View {
    let text: String, progress: Double, font: Font, color: Color
    var body: some View {
        let edge = progress * 1.25
        Text(text).font(font).foregroundColor(.white.opacity(0.3))
            .overlay(Text(text).font(font).foregroundColor(color)
                .mask(LinearGradient(stops: [.init(color: .black, location: min(max(edge - 0.25, 0), 1)),
                                             .init(color: .clear, location: min(edge, 1))],
                                     startPoint: .leading, endPoint: .trailing)))
    }
}

struct LyricsView: View {
    let lines: [Line]; let time: Double; let style: Int; let size: Double
    var tone: Color? = nil
    var launch = 0.0
    var spot: Double? = nil
    var room: Double? = nil
    var artist = ""
    @AppStorage("hue") var hue = 0.11
    @AppStorage("font") var font = 0
    @AppStorage("glow") var glow = 8.0
    @AppStorage("height") var height = 0.55

    var accent: Color { tone ?? Color(hue: hue, saturation: 0.55, brightness: 1) }

    var body: some View {
        GeometryReader { g in
            content.compositingGroup().shadow(color: accent.opacity(0.45), radius: glow)
                .frame(width: g.size.width * (style == 4 ? 0.92 : 0.82), height: [0, 4, 6, 7].contains(style) ? (room ?? g.size.height * 0.6) : nil)
                .position(x: g.size.width / 2, y: g.size.height * (spot ?? height))
        }
    }

    @ViewBuilder var content: some View {
        if let i = lines.lastIndex(where: { $0.start <= time && !$0.words.isEmpty }) {
            switch style {
            case 1: bigWord(i)
            case 2: scroll(i)
            case 3: chat(i)
            case 4:
                GeometryReader { b in
                    Fit { poster(i, max(8, Int((2 * Double(lines[i].words.joined(separator: " ").count) * b.size.width / max(b.size.height, 1)).squareRoot()))) }.id(i)
                }
            case 5: typewriter(i)
            case 6: Fit(cap: 1) { wave(i).padding(.vertical, size * 0.4) }.id(i)
            case 7: Fit(cap: 1) { cards(i) }.id(i)
            default: karaoke(i)
            }
        }
    }

    func fill(_ span: (Double, Double)) -> Double { min(max((time - span.0) / max(span.1 - span.0, 0.05), 0), 1) }

    func flow(_ text: String, _ progress: Double) -> FlowWord {
        FlowWord(text: text, progress: progress, font: lyricFont(size, font), color: accent)
    }

    func rows(_ words: [String], _ limit: Int) -> [[Int]] {
        var out: [[Int]] = [[]], length = 0
        for (n, w) in words.enumerated() {
            if length > 0 && length + w.count > limit { out.append([]); length = 0 }
            out[out.count - 1].append(n)
            length += w.count + 1
        }
        return out
    }

    var entrance: AnyTransition {
        let arrive: AnyTransition = .offset(y: launch > 0 ? -launch : size).combined(with: .scale(scale: 0.5)).combined(with: .opacity)
        return .asymmetric(insertion: arrive, removal: .offset(y: size * 0.6).combined(with: .opacity))
    }

    func karaoke(_ i: Int) -> some View {
        let words = lines[i].words, t = spans(lines[i])
        return ZStack {
            Fit(cap: 1) {
            VStack(spacing: size * 0.2) {
                ForEach(rows(words, 22), id: \.self) { row in
                    HStack(spacing: size * 0.25) {
                        ForEach(row, id: \.self) { n in flow(words[n], fill(t[n])) }
                    }.lineLimit(1)
                }
            }
            }.id(i).transition(entrance)
        }.animation(.spring(response: 0.28, dampingFraction: 0.82), value: i)
    }

    func bigWord(_ i: Int) -> some View {
        let words = lines[i].words, t = estimate(lines[i])
        let n = t.lastIndex { $0.0 <= time } ?? 0
        return ZStack {
            Text(words[n].uppercased()).font(lyricFont(size * 2.3, font)).foregroundColor(accent)
                .lineLimit(1).minimumScaleFactor(0.4)
                .id("\(i)-\(n)").transition(.scale(scale: 1.6).combined(with: .opacity))
        }.animation(.spring(response: 0.18, dampingFraction: 0.65), value: "\(i)-\(n)")
    }

    // A scrolling column: the current line large, its neighbours waiting.
    func scroll(_ i: Int) -> some View {
        VStack(alignment: .leading, spacing: size * 0.35) {
            ForEach(max(i - 1, 0)...min(i + 2, lines.count - 1), id: \.self) { k in
                Text(lines[k].words.isEmpty ? "♪" : lines[k].words.joined(separator: " "))
                    .font(lyricFont(size * 0.7, font))
                    .foregroundColor(k == i ? accent : .white.opacity(0.25))
                    .scaleEffect(k == i ? 1 : 0.8, anchor: .leading)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: i)
    }

    // Two people texting the song to each other, with typing dots before each reply.
    func chat(_ i: Int) -> some View {
        let said = Array(lines.indices.filter { $0 <= i && !lines[$0].words.isEmpty }.suffix(3))
        let typing = i + 1 < lines.count && !lines[i + 1].words.isEmpty && lines[i + 1].start - time < 1.2
        return VStack(spacing: size * 0.22) {
            ForEach(said, id: \.self) { k in bubble(lines[k].words.joined(separator: " "), k) }
            if typing { bubble(String(repeating: "●", count: 1 + Int(time * 5) % 3), i + 1) }
        }
        .frame(maxWidth: size * 14)
        .animation(.spring(response: 0.28, dampingFraction: 0.75), value: i)
        .animation(.spring(response: 0.28, dampingFraction: 0.75), value: typing)
    }

    func bubble(_ text: String, _ k: Int) -> some View {
        let mine = lines[..<k].filter { !$0.words.isEmpty }.count % 2 == 1
        var names = artist.components(separatedBy: CharacterSet(charactersIn: ",&;/")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let spare = ["Mira", "Kabir", "Zoe", "Arjun", "Luna", "Theo", "Isha", "Noah"]
        let seed = artist.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        while names.count < 2 { names.append(spare[(seed + names.count * 3) % spare.count]) }
        let name = names[mine ? 1 : 0]
        let face = Circle().fill(mine ? accent : Color(white: 0.75))
            .frame(width: size * 0.65, height: size * 0.65)
            .overlay(Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.32, weight: .bold)).foregroundColor(.black))
        return HStack(alignment: .bottom, spacing: size * 0.18) {
            if mine { Spacer(minLength: size * 2) } else { face }
            VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
            Text(name).font(.system(size: size * 0.24, weight: .semibold)).foregroundColor(.white.opacity(0.6))
            Text(text).font(lyricFont(size * 0.5, font)).foregroundColor(mine ? .black : .white)
                .padding(.horizontal, size * 0.38).padding(.vertical, size * 0.2)
                .background(mine ? accent : Color(white: 0.22), in: RoundedRectangle(cornerRadius: size * 0.42, style: .continuous))
            }
            if mine { face } else { Spacer(minLength: size * 2) }
        }.transition(.move(edge: .bottom).combined(with: .opacity))
    }

    func poster(_ i: Int, _ limit: Int) -> some View {
        let words = lines[i].words, t = estimate(lines[i])
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(rows(words, limit), id: \.self) { row in
                HStack(spacing: size * 0.25) {
                    ForEach(row, id: \.self) { n in
                        let on = t[n].0 <= time
                        Text(words[n].uppercased()).font(lyricFont(size * (n % 3 == 0 ? 1.35 : 0.85), font))
                            .foregroundColor(n % 3 == 0 ? accent : .white)
                            .opacity(on ? 1 : 0).offset(x: on ? 0 : -size * 2)
                            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: on)
                    }
                }.lineLimit(1)
            }
        }.rotationEffect(.degrees(-5))
    }

    func typewriter(_ i: Int) -> some View {
        let text = lines[i].words.joined(separator: " ")
        var typed = Int(Double(text.count) * min(max((time - lines[i].start) / 0.8, 0), 1))
        if !lines[i].times.isEmpty {
            typed = zip(lines[i].words, lines[i].times).filter { $0.1.0 <= time }.reduce(0) { $0 + $1.0.count + 1 }
        }
        return Text(String(text.prefix(typed)) + (Int(time * 3) % 2 == 0 ? "▌" : " "))
            .font(lyricFont(size * 0.85, font)).foregroundColor(accent)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    func wave(_ i: Int) -> some View {
        let words = lines[i].words, t = spans(lines[i])
        return VStack(spacing: size * 0.55) {
            ForEach(rows(words, 22), id: \.self) { row in
                HStack(spacing: size * 0.28) {
                    ForEach(row, id: \.self) { n in
                        let phase = time * 4.5 + Double(n) * 0.9
                        flow(words[n], fill(t[n]))
                            .offset(y: sin(phase) * size * 0.4)
                            .rotationEffect(.degrees(cos(phase) * 8))
                    }
                }.lineLimit(1)
            }
        }
    }

    func cards(_ i: Int) -> some View {
        let words = lines[i].words, t = spans(lines[i])
        return VStack(spacing: size * 0.18) {
            ForEach(rows(words, 18), id: \.self) { row in
                HStack(spacing: size * 0.16) {
                    ForEach(row, id: \.self) { n in
                        let on = t[n].0 <= time
                        Text(words[n]).font(lyricFont(size * 0.8, font)).foregroundColor(on ? .black : .clear)
                            .padding(.horizontal, size * 0.22).padding(.vertical, size * 0.08)
                            .background(on ? accent : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.14))
                            .rotation3DEffect(.degrees(on ? 0 : 180), axis: (x: 1, y: 0, z: 0))
                            .animation(.spring(response: 0.26, dampingFraction: 0.65), value: on)
                    }
                }.lineLimit(1)
            }
        }.id(i)
    }
}

// Scales its content up or down so it always fills the space without leaving it.
struct Fit<V: View>: View {
    var cap = 9.0
    @ViewBuilder var content: () -> V
    @State private var natural = CGSize.zero
    var body: some View {
        GeometryReader { g in
            content().fixedSize()
                .background(GeometryReader { m in Color.clear.onAppear { natural = m.size } })
                .scaleEffect(natural.width > 0 ? min(cap, 0.9 * min(g.size.width / natural.width, g.size.height / natural.height)) : 1)
                .opacity(natural.width > 0 ? 1 : 0)
                .position(x: g.size.width / 2, y: g.size.height / 2)
        }
    }
}
