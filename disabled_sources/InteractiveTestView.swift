import SwiftUI
import AppKit
import AVFoundation

// MARK: - 交互测试主入口
struct InteractiveTestView: View {
    @State private var selection: String? = "keyboard"

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("输入设备")) {
                    NavigationLink(tag: "keyboard", selection: $selection) {
                        KeyboardTestView()
                    } label: {
                        Label("键盘测试", systemImage: "keyboard")
                    }
                    NavigationLink(tag: "trackpad", selection: $selection) {
                        TrackpadTestView()
                    } label: {
                        Label("触控板测试", systemImage: "trackpad")
                    }
                }
                Section(header: Text("显示与音频")) {
                    NavigationLink(tag: "screen", selection: $selection) {
                        ScreenTestView()
                    } label: {
                        Label("屏幕测试", systemImage: "display")
                    }
                    NavigationLink(tag: "speaker", selection: $selection) {
                        SpeakerTestView()
                    } label: {
                        Label("扬声器测试", systemImage: "speaker.wave.2.fill")
                    }
                    NavigationLink(tag: "microphone", selection: $selection) {
                        MicrophoneTestView()
                    } label: {
                        Label("麦克风测试", systemImage: "mic.fill")
                    }
                    NavigationLink(tag: "camera", selection: $selection) {
                        CameraTestView()
                    } label: {
                        Label("摄像头测试", systemImage: "camera.fill")
                    }
                }
                Section(header: Text("接口与连接")) {
                    NavigationLink(tag: "ports", selection: $selection) {
                        PortTestView()
                    } label: {
                        Label("接口测试", systemImage: "cable.connector")
                    }
                }
            }
            .listStyle(SidebarListStyle())
            .frame(minWidth: 200)

            KeyboardTestView()
        }
        .frame(minWidth: 900, minHeight: 600)
        .navigationTitle("交互测试")
    }
}

// MARK: - 键盘按下的共享状态
final class KeyboardPressTracker: ObservableObject {
    @Published var pressed: Set<String> = []
    func flash(_ key: String) {
        pressed.insert(key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.pressed.remove(key)
        }
    }
}

// 让 KeyboardTestView 真正接收 first responder,从而内建键盘事件流到 NSEvent local monitor
struct KeyEventCatcher: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = FirstRespView()
        DispatchQueue.main.async { v.window?.makeFirstResponder(v) }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { nsView.window?.makeFirstResponder(nsView) }
    }
}

final class FirstRespView: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { true }
    override func resignFirstResponder() -> Bool { true }
    override func keyDown(with event: NSEvent) { /* 吃掉所有按键,不让 AppKit 触发导航 */ }
    override func performKeyEquivalent(with event: NSEvent) -> Bool { true }
}

// MARK: - 键盘测试（Apple Magic Keyboard 布局：白底圆角按键，深色背景）
struct KeyboardTestView: View {
    @StateObject private var tracker = KeyboardPressTracker()
    @State private var keyMonitor: Any?

    var body: some View {
        GeometryReader { geo in
            // 主键盘宽 = 15u + 13 gaps*6 = 15u + 78；底部行 14.9u + 9*6 = 14.9u + 54
            // 留 60px 水平 padding → u 由最宽的"数字行"决定
            let budget = max(360.0, geo.size.width - 60)
            let unit = max(28.0, min(56.0, (budget - 78) / 15))

            VStack(alignment: .leading, spacing: 8) {
                // 顶行功能键：esc · F1-F12 · eject（14 个等宽键）
                HStack(spacing: 6) {
                    Key(label: "esc", id: "esc", unit: unit, tracker: tracker)
                    ForEach(1...12, id: \.self) { n in
                        Key(label: "F\(n)", id: "F\(n)", unit: unit, tracker: tracker)
                    }
                    Key(label: "eject", id: "eject", unit: unit, tracker: tracker)
                }

                // 数字行：` 1 ... = · delete
                HStack(spacing: 6) {
                    numberKeys(unit: unit, tracker: tracker)
                    Key(label: "delete", id: "delete", unit: unit * 2, tracker: tracker)
                }

                // tab 行：tab · Q ... ] · |\
                HStack(spacing: 6) {
                    Key(label: "tab", id: "tab", unit: unit * 1.5, tracker: tracker)
                    row2Letters(unit: unit, tracker: tracker)
                    Key(label: "|\\", id: "|\\", unit: unit * 1.5, tracker: tracker)
                }

                // caps 行：caps lock · A ... ' · enter
                HStack(spacing: 6) {
                    Key(label: "caps lock", id: "caps", unit: unit * 1.75, tracker: tracker)
                    row3Letters(unit: unit, tracker: tracker)
                    Key(label: "enter", id: "return", unit: unit * 2.25, tracker: tracker)
                }

                // shift 行：shift · Z ... / · shift · ↑ 居中
                HStack(spacing: 6) {
                    Key(label: "shift", id: "shift", unit: unit * 2.25, tracker: tracker)
                    row4Letters(unit: unit, tracker: tracker)
                    Key(label: "shift", id: "shift", unit: unit * 2.25, tracker: tracker)
                    // ↑ 居中在右侧 shift 旁
                    Key(label: "↑", id: "up", unit: unit, tracker: tracker)
                }

                // 底部行：fn · control · option · command · [SPACE] · command · option · ← ↓ →
                HStack(spacing: 6) {
                    Key(label: "fn", id: "fn", unit: unit, tracker: tracker)
                    Key(label: "control", id: "control", unit: unit * 1.25, tracker: tracker)
                    Key(label: "option", id: "option_l", unit: unit * 1.25, tracker: tracker)
                    Key(label: "command", id: "command_l", unit: unit * 1.5, tracker: tracker)
                    Key(label: "", id: "space", unit: unit * 5.0, tracker: tracker)
                    Key(label: "command", id: "command_r", unit: unit * 1.5, tracker: tracker)
                    Key(label: "option", id: "option_r", unit: unit * 1.25, tracker: tracker)
                    Key(label: "←", id: "left", unit: unit, tracker: tracker)
                    Key(label: "↓", id: "down", unit: unit, tracker: tracker)
                    Key(label: "→", id: "right", unit: unit, tracker: tracker)
                }
            }
.padding(.horizontal, 30)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 关键:让本 view 成为 first responder,内建键盘事件才能流到 NSEvent local monitor
        // (NavigationView 里 NavigationLink 会抢焦点,导致按键直接被路由走)
        .background(KeyEventCatcher())
        }
        .background(Color(white: 0.18))
        .onAppear(perform: startMonitoring)
        .onDisappear(perform: stopMonitoring)
    }

    // 数字行：` 1 2 3 4 5 6 7 8 9 0 - =
    private func numberKeys(unit: CGFloat, tracker: KeyboardPressTracker) -> some View {
        let keys = ["`","1","2","3","4","5","6","7","8","9","0","-","="]
        return HStack(spacing: 6) {
            ForEach(keys, id: \.self) { ch in
                NumberKey(ch: ch, unit: unit, tracker: tracker)
            }
        }
    }

    // Q W E R T Y U I O P { }
    private func row2Letters(unit: CGFloat, tracker: KeyboardPressTracker) -> some View {
        let keys = ["Q","W","E","R","T","Y","U","I","O","P","{","}"]
        return HStack(spacing: 6) {
            ForEach(keys, id: \.self) { ch in
                LetterKey(letter: ch, shift: shifted(ch), unit: unit, tracker: tracker)
            }
        }
    }

    // A S D F G H J K L ; :
    private func row3Letters(unit: CGFloat, tracker: KeyboardPressTracker) -> some View {
        let keys = ["A","S","D","F","G","H","J","K","L",";",":"]
        let shifted = ["a","s","d","f","g","h","j","k","l",";", "\""]
        return HStack(spacing: 6) {
            ForEach(keys.indices, id: \.self) { i in
                LetterKey(letter: keys[i], shift: shifted[i], unit: unit, tracker: tracker)
            }
        }
    }

    // Z X C V B N M < , > . ? /
    private func row4Letters(unit: CGFloat, tracker: KeyboardPressTracker) -> some View {
        let keys: [(String, String)] = [
            ("Z","z"), ("X","x"), ("C","c"), ("V","v"), ("B","b"),
            ("N","n"), ("M","m"), ("<",","), (">","."), ("?","/")
        ]
        return HStack(spacing: 6) {
            ForEach(keys.indices, id: \.self) { i in
                LetterKey(letter: keys[i].0, shift: keys[i].1, unit: unit, tracker: tracker)
            }
        }
    }

    // MARK: - 所有 keyDown 事件全吃（屏蔽快捷键 + 防止 Tab/Return/箭头抢焦点跳转）
    private func startMonitoring() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak tracker] event in
            // 先把按键高亮，再返回 nil 让 AppKit 完全看不到这个事件
            if let tracker = tracker, let key = normalizedKey(event: event) {
                tracker.flash(key)
            }
            return nil
        }
    }

    private func stopMonitoring() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        tracker.pressed.removeAll()
    }

    // 把 NSEvent 归一化到 Key 的 id
    private func normalizedKey(event: NSEvent) -> String? {
        switch event.keyCode {
        case 36: return "return"
        case 48: return "tab"
        case 49: return "space"
        case 51: return "delete"
        case 53: return "esc"
        case 54: return "command_r"
        case 55: return "command_l"
        case 56, 60: return "shift"
        case 57: return "caps"
        case 58: return "option_l"
        case 59: return "control"
        case 61: return "option_r"
        case 62: return "fn"
        case 63: return "fn"
        case 123: return "left"
        case 124: return "right"
        case 125: return "down"
        case 126: return "up"
        default: break
        }
        if let s = event.charactersIgnoringModifiers?.lowercased(), !s.isEmpty {
            return s
        }
        return nil
    }

    private func shifted(_ ch: String) -> String {
        switch ch {
        case "Q": return "1"; case "W": return "2"; case "E": return "3"
        case "R": return "4"; case "T": return "5"; case "Y": return "6"
        case "U": return "7"; case "I": return "8"; case "O": return "9"
        case "P": return "0"; case "{": return "["; case "}": return "]"
        default: return ""
        }
    }
}

// MARK: - 单个按键（按下变绿色高亮，Magic Keyboard 风格）
struct Key: View {
    let label: String
    let id: String
    let unit: CGFloat
    @ObservedObject var tracker: KeyboardPressTracker

    var body: some View {
        Text(label)
            .font(.system(size: label.count > 1 ? 11 : 14, weight: .regular))
            .foregroundColor(Color.black.opacity(0.85))
            .frame(width: unit, height: 38)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(tracker.pressed.contains(id)
                          ? Color(red: 0.30, green: 0.85, blue: 0.39)   // 按下：亮绿
                          : Color(white: 0.94))                        // 默认：白
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.black.opacity(0.15), lineWidth: 0.5)
            )
    }
}

// MARK: - 字母按键（双字符：上为 shift 状态，下为默认状态）
struct LetterKey: View {
    let letter: String
    let shift: String
    let unit: CGFloat
    @ObservedObject var tracker: KeyboardPressTracker

    private var id: String { letter.lowercased() }

    var body: some View {
        VStack(spacing: 0) {
            if !shift.isEmpty {
                Text(shift)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundColor(Color.black.opacity(0.55))
            } else {
                Spacer().frame(height: 10)
            }
            Spacer(minLength: 0)
            Text(letter)
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(Color.black.opacity(0.85))
        }
        .frame(width: unit, height: 38)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(tracker.pressed.contains(id)
                      ? Color(red: 0.30, green: 0.85, blue: 0.39)
                      : Color(white: 0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.black.opacity(0.15), lineWidth: 0.5)
        )
    }
}

// MARK: - 数字按键（双字符：上为 !@# 等 shift 字符，下为数字）
struct NumberKey: View {
    let ch: String
    let unit: CGFloat
    @ObservedObject var tracker: KeyboardPressTracker

    private var id: String { ch }
    private var shiftChar: String {
        switch ch {
        case "`": return "~"
        case "1": return "!"
        case "2": return "@"
        case "3": return "#"
        case "4": return "$"
        case "5": return "%"
        case "6": return "^"
        case "7": return "&"
        case "8": return "*"
        case "9": return "("
        case "0": return ")"
        case "-": return "_"
        case "=": return "+"
        default: return ""
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(shiftChar)
                .font(.system(size: 10, weight: .regular))
                .foregroundColor(Color.black.opacity(0.55))
            Spacer(minLength: 0)
            Text(ch)
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(Color.black.opacity(0.85))
        }
        .frame(width: unit, height: 38)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(tracker.pressed.contains(id)
                      ? Color(red: 0.30, green: 0.85, blue: 0.39)
                      : Color(white: 0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.black.opacity(0.15), lineWidth: 0.5)
        )
    }
}

// MARK: - 屏幕测试
enum SolidColor: String, CaseIterable {
    case black, red, green, blue, white

    var color: Color {
        switch self {
        case .black: return .black
        case .red:   return .red
        case .green: return .green
        case .blue:  return .blue
        case .white: return .white
        }
    }
    var hex: String {
        switch self {
        case .black: return "#000000"
        case .red:   return "#FF0000"
        case .green: return "#00FF00"
        case .blue:  return "#0000FF"
        case .white: return "#FFFFFF"
        }
    }
    /// 是否浅色（用于决定 hex overlay 用黑字还是白字）
    var isLight: Bool {
        switch self {
        case .white: return true
        default:     return false
        }
    }
}

struct ScreenTestView: View {
    @State private var mode: ScreenMode = .solid
    @State private var solidColor: SolidColor = .black
    @State private var autoPlay = false
    @State private var timer: Timer?

    enum ScreenMode: String, CaseIterable {
        case solid = "纯色"
        case gray = "灰阶"
        case checker = "棋盘格"
        case white = "白屏"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题区
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "display")
                    .font(.system(size: 36))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 6) {
                    Text("屏幕测试")
                        .font(.title2.bold())
                    Text("纯色、灰阶、棋盘格全套画面轮播，用于查找坏点、亮点、色带与漏光。")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            // 控制按钮(紧凑布局,纯色用色块+名称,其他模式单按钮)
            HStack(spacing: 6) {
                ForEach(SolidColor.allCases, id: \.rawValue) { c in
                    colorSwatchButton(c)
                }
                Divider().frame(height: 20)
                modeButton(.gray, solidColor: nil, label: "灰阶")
                modeButton(.checker, solidColor: nil, label: "棋盘格")
                modeButton(.white, solidColor: nil, label: "白屏")
                Spacer()
                Toggle("自动轮播", isOn: $autoPlay)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                fullscreenButton
            }
            .padding(.horizontal, 24)

            // 大画面
            GeometryReader { _ in
                Rectangle()
                    .fill(colorForMode())
                    .overlay(checkerOverlay())
                    .overlay(hexLabel())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onChange(of: autoPlay) { value in
            if value {
                startAutoPlay()
            } else {
                timer?.invalidate()
                timer = nil
            }
        }
    }

    private func modeButton(_ m: ScreenMode, solidColor sc: SolidColor?, label: String) -> some View {
        Button(action: {
            mode = m
            if let sc = sc { solidColor = sc }
        }) {
            Text(label)
                .font(.system(size: 13))
                .frame(minWidth: 40)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isModeSelected(m, solidColor: sc) ? Color.accentColor.opacity(0.25) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isModeSelected(m, solidColor: sc) ? Color.accentColor : Color.gray.opacity(0.4), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func isModeSelected(_ m: ScreenMode, solidColor sc: SolidColor?) -> Bool {
        guard mode == m else { return false }
        if m == .solid, let sc = sc {
            return solidColor == sc
        }
        return true
    }

    /// 全屏按钮:弹出独立 NSWindow 仅显示颜色画面(不包含侧边栏/控制按钮),ESC 由本地 monitor 关闭
    private var fullscreenButton: some View {
        Button(action: togglePictureFullscreen) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12))
                Text("全屏")
                    .font(.system(size: 13))
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    /// 独立 borderless NSWindow 全屏显示当前画面色,覆盖整个屏幕
    /// 监听 ESC:在新建窗口里注册本地 monitor,捕获后关闭
    @State private var fullscreenWindow: NSWindow?
    @State private var fullscreenEscapeMonitor: Any?

    private func togglePictureFullscreen() {
        if let w = fullscreenWindow {
            w.close()
            fullscreenWindow = nil
            if let m = fullscreenEscapeMonitor {
                NSEvent.removeMonitor(m)
                fullscreenEscapeMonitor = nil
            }
            return
        }
        guard let screen = NSScreen.main else { return }
        let frame = screen.frame
        let w = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        w.level = .normal
        w.isOpaque = true
        w.backgroundColor = NSColor.black
        w.ignoresMouseEvents = false
        w.collectionBehavior = [.fullScreenAuxiliary, .stationary]
        let view = FullScreenPictureView(color: colorForMode())
        w.contentView = NSHostingView(rootView: view)
        w.makeKeyAndOrderFront(nil)
        // ESC 监听:在新建窗口的 monitor 中返回 nil 吃掉事件
        fullscreenEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // ESC
                DispatchQueue.main.async {
                    w.close()
                    self.fullscreenWindow = nil
                    if let m = self.fullscreenEscapeMonitor {
                        NSEvent.removeMonitor(m)
                        self.fullscreenEscapeMonitor = nil
                    }
                }
                return nil
            }
            return event
        }
        fullscreenWindow = w
    }

    private func colorForMode() -> Color {
        switch mode {
        case .solid: return solidColor.color
        case .gray:  return Color(white: 0.5)
        case .checker: return .black
        case .white: return .white
        }
    }

    @ViewBuilder
    private func checkerOverlay() -> some View {
        if mode == .checker {
            CheckerboardPattern()
        }
    }

    @ViewBuilder
    private func hexLabel() -> some View {
        switch mode {
        case .checker:
            Text("棋盘格模式")
                .font(.title.bold())
                .foregroundColor(.white)
                .shadow(radius: 4)
        case .gray:
            Text("灰阶 · 50%")
                .font(.title.bold())
                .foregroundColor(.white)
                .shadow(radius: 4)
        case .white:
            Text("白屏")
                .font(.title.bold())
                .foregroundColor(.black)
                .shadow(radius: 2)
        case .solid:
            Text(solidColor.hex)
                .font(.title.bold())
                .foregroundColor(solidColor.isLight ? .black : .white)
                .shadow(radius: 4)
        }
    }

    /// 全屏独立 NSWindow 显示画面
struct FullScreenPictureView: View {
    let color: Color
    var body: some View {
        Rectangle().fill(color)
    }
}

/// 纯色色块按钮:紧凑显示色块 + 一字名称
    private func colorSwatchButton(_ c: SolidColor) -> some View {
        let selected = isModeSelected(.solid, solidColor: c)
        return Button(action: {
            mode = .solid
            solidColor = c
        }) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(c.color)
                    .frame(width: 16, height: 16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Color.gray.opacity(0.4), lineWidth: 0.5)
                    )
                Text(c.label)
                    .font(.system(size: 12))
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(selected ? Color.accentColor.opacity(0.25) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(selected ? Color.accentColor : Color.gray.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func startAutoPlay() {
        timer?.invalidate()
        let cycles: [(ScreenMode, SolidColor)] = [
            (.solid, .black), (.solid, .red), (.solid, .green),
            (.solid, .blue), (.solid, .white),
            (.gray, .black), (.checker, .black), (.white, .white)
        ]
        var i = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { _ in
            let (m, c) = cycles[i % cycles.count]
            mode = m
            solidColor = c
            i += 1
        }
    }
}

extension SolidColor {
    var label: String {
        switch self {
        case .black: return "黑"
        case .red:   return "红"
        case .green: return "绿"
        case .blue:  return "蓝"
        case .white: return "白"
        }
    }
}

struct CheckerboardPattern: View {
    let size: CGFloat = 36

    var body: some View {
        GeometryReader { geo in
            let cols = Int(geo.size.width / size) + 1
            let rows = Int(geo.size.height / size) + 1
            ZStack(alignment: .topLeading) {
                ForEach(0..<rows, id: \.self) { row in
                    ForEach(0..<cols, id: \.self) { col in
                        Rectangle()
                            .fill((row + col) % 2 == 0 ? Color.white : Color.black)
                            .frame(width: size, height: size)
                            .position(x: CGFloat(col) * size + size/2, y: CGFloat(row) * size + size/2)
                    }
                }
            }
        }
    }
}

// MARK: - 扬声器测试
/// 包裹 AVAudioEngine 实例,避免 SwiftUI View struct 重复构造时丢失
final class SpeakerAudioBox {
    var engine: AVAudioEngine?
    var leftPlayer: AVAudioPlayerNode?
    var rightPlayer: AVAudioPlayerNode?
    var buffer: AVAudioPCMBuffer?
}

struct SpeakerTestView: View {
    @State private var playingLeft = false
    @State private var playingRight = false
    private let audioBox = SpeakerAudioBox()

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // 标题区
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 6) {
                    Text("扬声器 / 耳机测试")
                        .font(.title2.bold())
                    Text("分别播放左右声道，确认两侧都能听到清晰的声音。插入耳机可同时验证耳机接口。")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            // 按钮区
            HStack(spacing: 16) {
                channelButton(
                    channel: .left,
                    icon: "L",
                    title: "播放左声道",
                    isActive: playingLeft
                )
                channelButton(
                    channel: .right,
                    icon: "R",
                    title: "播放右声道",
                    isActive: playingRight
                )
                stopButton
            }
            .padding(.horizontal, 24)

            Spacer()
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onDisappear {
            stopAll()
        }
    }

    enum ToneChannel { case left, right }

    private func channelButton(channel: ToneChannel, icon: String, title: String, isActive: Bool) -> some View {
        Button(action: { play(channel: channel) }) {
            HStack(spacing: 8) {
                Text(icon)
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 18, height: 18)
                    .foregroundColor(.white)
                    .background(
                        Circle().fill(isActive ? Color.blue : Color.white.opacity(0.18))
                    )
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isActive ? Color(white: 0.25) : Color(white: 0.22))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(playingLeft || playingRight)
        .opacity((playingLeft || playingRight) && !isActive ? 0.5 : 1.0)
    }

    private var stopButton: some View {
        Button(action: stopAll) {
            HStack(spacing: 8) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 12))
                    .frame(width: 18, height: 18)
                    .foregroundColor(.black)
                    .background(
                        RoundedRectangle(cornerRadius: 3).fill(Color.black)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Color.black.opacity(0.4), lineWidth: 1)
                    )
                Text("停止")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.black)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(white: 0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!playingLeft && !playingRight)
        .opacity((!playingLeft && !playingRight) ? 0.5 : 1.0)
    }

    private var audioEngine: AVAudioEngine? { audioBox.engine }
    private var leftPlayer: AVAudioPlayerNode? { audioBox.leftPlayer }
    private var rightPlayer: AVAudioPlayerNode? { audioBox.rightPlayer }
    private var audioBuffer: AVAudioPCMBuffer? { audioBox.buffer }

    private func play(channel: ToneChannel) {
        setupEngineIfNeeded()

        switch channel {
        case .left:
            playingLeft = true
            leftPlayer?.play()
        case .right:
            playingRight = true
            rightPlayer?.play()
        }
        // 1.8 秒后自动复位(给用户听清时间)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            switch channel {
            case .left: playingLeft = false
            case .right: playingRight = false
            }
        }
    }

    private func stopAll() {
        playingLeft = false
        playingRight = false
        leftPlayer?.stop()
        rightPlayer?.stop()
    }

    /// 首次播放时构建引擎:左声道 440 Hz sine,右声道 880 Hz sine,通过 AVAudioMixerNode 拆分到两个 playerNode
    private func setupEngineIfNeeded() {
        guard audioBox.engine == nil else { return }
        let engine = AVAudioEngine()
        let sampleRate: Double = 44100
        let durationSec: Double = 1.5
        let frameCount = AVAudioFrameCount(sampleRate * durationSec)

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buf.frameLength = frameCount
        let leftCh = buf.floatChannelData![0]
        let rightCh = buf.floatChannelData![1]
        let twoPi = 2.0 * Double.pi
        let leftFreq = 440.0
        let rightFreq = 880.0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            // 0.3 振幅(避免太响),生成平滑 sine
            leftCh[i] = Float(0.3 * sin(twoPi * leftFreq * t))
            rightCh[i] = Float(0.3 * sin(twoPi * rightFreq * t))
        }

        let leftNode = AVAudioPlayerNode()
        let rightNode = AVAudioPlayerNode()
        engine.attach(leftNode)
        engine.attach(rightNode)

        // 主 mixer 输出 → 外放;左 playerNode 只接左 buffer 通道(pan=-1),右 playerNode 只接右 buffer 通道(pan=+1)
        let mainMixer = engine.mainMixerNode
        engine.connect(leftNode, to: mainMixer, fromBus: 0, toBus: 0, format: format)
        engine.connect(rightNode, to: mainMixer, fromBus: 0, toBus: 1, format: format)

        leftNode.pan = -1.0   // 强制输出到左声道
        rightNode.pan = 1.0   // 强制输出到右声道
        leftNode.volume = 0.8
        rightNode.volume = 0.8

        leftNode.scheduleBuffer(buf, at: nil, options: .loops, completionHandler: nil)
        rightNode.scheduleBuffer(buf, at: nil, options: .loops, completionHandler: nil)

        do {
            try engine.start()
        } catch {
            // 引擎启动失败回退 NSSound.beep
            NSSound.beep()
        }

        audioBox.engine = engine
        audioBox.leftPlayer = leftNode
        audioBox.rightPlayer = rightNode
        audioBox.buffer = buf
    }
}

// MARK: - 麦克风测试
struct MicrophoneTestView: View {
    @State private var isRecording = false
    @State private var status = "未开始"
    @State private var audioLevel: CGFloat = 0
    @State private var recorder: AVAudioRecorder?
    @State private var audioLevelTimer: Timer?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // 标题区
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 6) {
                    Text("麦克风测试")
                        .font(.title2.bold())
                    Text("对着麦克风说话或发出声音，观察下方电平条是否随声音跳动。")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            // 彩色电平条
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(white: 0.95))
                    .frame(height: 28)

                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(red: 0.0, green: 0.7, blue: 0.0),
                                Color(red: 0.7, green: 0.85, blue: 0.0),
                                Color(red: 0.95, green: 0.65, blue: 0.0),
                                Color(red: 0.9, green: 0.1, blue: 0.0)
                            ]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(28, CGFloat(audioLevel) * 600), height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(.horizontal, 24)

            // 状态文字
            HStack {
                Text(isRecording ? "正在监听..." : "未开始")
                    .font(.callout)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.horizontal, 24)

            // 控制按钮
            HStack(spacing: 12) {
                Button(action: toggleRecording) {
                    HStack(spacing: 6) {
                        Image(systemName: isRecording ? "stop.circle.fill" : "mic.circle.fill")
                            .font(.system(size: 16))
                        Text(isRecording ? "停止监听" : "开始监听")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .frame(maxWidth: 200)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isRecording ? Color.red.opacity(0.85) : Color.accentColor)
                    )
                    .foregroundColor(.white)
                }
                .buttonStyle(.plain)

                if !status.isEmpty && status != "未开始" {
                    Text("· \(status)")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)

            Spacer()
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onDisappear(perform: stopRecording)
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        status = "正在请求麦克风权限..."
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted {
                DispatchQueue.main.async {
                    self.status = "麦克风权限被拒绝，请在系统设置中允许"
                }
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("mic_test_\(Date().timeIntervalSince1970).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            do {
                self.recorder = try AVAudioRecorder(url: url, settings: settings)
                self.recorder?.isMeteringEnabled = true   // 关键:开启电平计量
                self.recorder?.record()
                DispatchQueue.main.async {
                    self.status = "正在监听..."
                    self.isRecording = true
                }
                // 真实读取电平(recorder.averagePower 返回 dB,范围 -160 ~ 0,转 0~1)
                self.audioLevelTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak recorder] _ in
                    guard let rec = recorder else { return }
                    rec.updateMeters()
                    let db = rec.averagePower(forChannel: 0)
                    // dB -160..0 → 比例 0..1(指数曲线 -60 dB 映射到 0.5,更符合人耳感知)
                    let normalized: CGFloat
                    if db < -60 {
                        normalized = 0
                    } else if db > 0 {
                        normalized = 1
                    } else {
                        normalized = CGFloat((db + 60) / 60)
                    }
                    DispatchQueue.main.async {
                        self.audioLevel = normalized
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.status = "录音失败: \(error.localizedDescription)"
                }
            }
        }
    }

    private func stopRecording() {
        recorder?.stop()
        recorder = nil
        audioLevelTimer?.invalidate()
        audioLevelTimer = nil
        audioLevel = 0
        isRecording = false
        status = "已停止"
    }
}

// MARK: - 摄像头测试
struct CameraTestView: View {
    @State private var cameras: [AVCaptureDevice] = []
    @State private var selectedCamera: AVCaptureDevice?
    @State private var session = AVCaptureSession()
    @State private var previewLayer: AVCaptureVideoPreviewLayer?

    var body: some View {
        VStack(spacing: 20) {
            Text("摄像头测试")
                .font(.title2.bold())
            Text("下方应显示实时摄像头画面。如无画面，检查摄像头是否被遮挡或权限未授予。")
                .font(.caption)
                .foregroundColor(.secondary)
            if let previewLayer = previewLayer {
                VideoPreviewView(previewLayer: previewLayer)
                    .cornerRadius(8)
                    .shadow(radius: 4)
                    .frame(height: 360)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.1))
                    .frame(height: 360)
                    .overlay(
                        Text("未检测到摄像头或无法启动预览")
                            .foregroundColor(.secondary)
                    )
            }
            HStack {
                Text("设备: \(selectedCamera?.localizedName ?? "未选择")")
                    .font(.caption)
                Spacer()
            }
        }
        .padding(24)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear(perform: setupCamera)
        .onDisappear(perform: stopCamera)
    }

    private func setupCamera() {
        cameras = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .externalUnknown],
            mediaType: .video,
            position: .unspecified
        ).devices
        guard let camera = cameras.first else { return }
        selectedCamera = camera
        session.beginConfiguration()
        session.sessionPreset = .high
        if let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) {
            session.addInput(input)
        }
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        if session.canAddOutput(output) {
            session.addOutput(output)
        }
        session.commitConfiguration()
        session.startRunning()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        layer.frame = CGRect(x: 0, y: 0, width: 640, height: 360)
        previewLayer = layer
    }

    private func stopCamera() {
        session.stopRunning()
        previewLayer = nil
    }
}

struct VideoPreviewView: NSViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        previewLayer.frame = view.bounds
        view.wantsLayer = true
        view.layer = previewLayer
        view.layer?.frame = view.bounds
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        previewLayer.frame = nsView.bounds
        nsView.layer?.frame = nsView.bounds
    }
}

// MARK: - 触控板测试(支持单击 / 拖拽 / 缩放 / 旋转 / 压力)
struct TrackpadTestView: View {
    @State private var touches: [TouchPoint] = []
    @State private var tracking = false
    @State private var pinchScale: CGFloat = 1.0
    @State private var rotation: Angle = .zero
    @State private var pressure: CGFloat = 0.0   // 当前压感 0~1
    @State private var gestureInfo: String = "等待输入"
    @State private var gestureColor: Color = .secondary

    struct TouchPoint: Identifiable {
        let id = UUID()
        let position: CGPoint
        let time = Date()
    }

    @State private var pressureMonitor: Any?

    var body: some View {
        VStack(spacing: 16) {
            Text("触控板测试")
                .font(.title2.bold())
            Text("在下方区域单击 / 拖拽 / 双指缩放旋转 / 加压,观察下方指标实时变化")
                .font(.caption)
                .foregroundColor(.secondary)

            // 状态条
            HStack(spacing: 18) {
                statusItem(label: "缩放", value: String(format: "%.2fx", pinchScale))
                statusItem(label: "旋转", value: String(format: "%.0f°", rotation.degrees))
                statusItem(label: "压感", value: String(format: "%.0f%%", pressure * 100))
                statusItem(label: "触点", value: "\(touches.count)")
            }
            .padding(.horizontal, 24)

            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.2), lineWidth: 1))

                ForEach(touches) { point in
                    Circle()
                        .fill(Color.accentColor.opacity(0.6))
                        .frame(width: 20, height: 20)
                        .position(point.position)
                }

                // 压感指示圆环(中心)
                Circle()
                    .stroke(gestureColor, lineWidth: 3)
                    .frame(width: 80 + CGFloat(pressure * 80), height: 80 + CGFloat(pressure * 80))
                    .opacity(0.4 + pressure * 0.6)
            }
            .frame(height: 360)
            .background(Color.clear)
            // 单指 / 多指拖拽 → 触点轨迹
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !tracking {
                            tracking = true
                            touches.removeAll()
                        }
                        touches.append(TouchPoint(position: value.location))
                        if touches.count > 30 {
                            touches.removeFirst()
                        }
                    }
                    .onEnded { _ in
                        tracking = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            touches.removeAll()
                            self.pressure = 0
                        }
                    }
            )
            // 双指缩放
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        pinchScale = value
                        gestureInfo = "缩放中"
                        gestureColor = .blue
                    }
                    .onEnded { _ in
                        gestureInfo = "就绪"
                        gestureColor = .secondary
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            pinchScale = 1.0
                        }
                    }
            )
            // 双指旋转
            .gesture(
                RotationGesture()
                    .onChanged { angle in
                        rotation = angle
                        gestureInfo = "旋转中"
                        gestureColor = .purple
                    }
                    .onEnded { _ in
                        gestureInfo = "就绪"
                        gestureColor = .secondary
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            rotation = .zero
                        }
                    }
            )
            .simultaneousGesture(
                TapGesture(count: 1)
                    .onEnded {
                        gestureInfo = "单击"
                        gestureColor = .green
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            gestureInfo = "就绪"
                            gestureColor = .secondary
                        }
                    }
            )

            Text("提示: 内建 Mac 触控板支持 Force Touch 压感,多指缩放旋转需用两根手指")
                .font(.caption2)
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding(24)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            // 监听 NSEvent pressure 事件(Force Touch 触控板才有,普通触控板一直是 1.0)
            pressureMonitor = NSEvent.addLocalMonitorForEvents(matching: [.pressure]) { [self] event in
                DispatchQueue.main.async {
                    self.pressure = CGFloat(event.pressure)
                }
                return event
            }
        }
        .onDisappear {
            if let m = pressureMonitor {
                NSEvent.removeMonitor(m)
                pressureMonitor = nil
            }
        }
    }

    private func statusItem(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundColor(.secondary)
            Text(value).font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(.primary)
        }
    }
}

// MARK: - 接口测试
struct PortTestView: View {
    @State private var usbDevices: String = "读取中..."
    @State private var thunderboltDevices: String = "读取中..."

    var body: some View {
        VStack(spacing: 20) {
            Text("接口测试")
                .font(.title2.bold())
            Text("列出当前 Mac 的 USB / Thunderbolt 接口及连接设备。")
                .font(.caption)
                .foregroundColor(.secondary)
            GroupBox(label: Text("USB 设备")) {
                Text(usbDevices)
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            GroupBox(label: Text("Thunderbolt / 雷雳设备")) {
                Text(thunderboltDevices)
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: loadPorts) {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            Spacer()
        }
        .padding(24)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear(perform: loadPorts)
    }

    private func loadPorts() {
        let usb = SystemRunner.bash("system_profiler SPUSBDataType -detailLevel mini 2>/dev/null", timeout: 15)
        usbDevices = usb.isEmpty ? "未读取到 USB 设备" : usb
        let tb = SystemRunner.bash("system_profiler SPThunderboltDataType -detailLevel mini 2>/dev/null", timeout: 15)
        thunderboltDevices = tb.isEmpty ? "未读取到 Thunderbolt 设备" : tb
    }
}

// （旧的 NSColor / SwiftUI Color 互转辅助已移除——macOS 11 上 NSColor.getRed
// 在 device color space 下会触发 NSColorRaiseWithColorSpaceError 崩溃；
// ScreenTestView 现已改用 SolidColor 枚举直接硬编码 hex/isLight，零风险。）