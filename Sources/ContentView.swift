import SwiftUI
import AppKit

// MARK: - 应用模型
final class AppModel: ObservableObject {
    @Published var result = InspectionResult()
    @Published var isScanning = false
    @Published var selection: String? = "overview"

    private let engine = InspectionEngine()

    /// 开始一次完整检测(后台线程执行)
    func startScan() {
        guard !isScanning else { return }
        isScanning = true
        AppLog.clear()
        AppLog.write("=== 开始检测 \(Date()) ===")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            self.engine.collect()   // 必须先采集系统信息,再生成检查项(此前漏调导致 GUI 读不到序列号等)
            let res = self.engine.runAll()
            DispatchQueue.main.async {
                self.result = res
                self.isScanning = false
                AppLog.write("=== 检测完成: risk=\(res.riskScore) pass=\(res.passCount) warn=\(res.warnCount) fail=\(res.failCount) ===")
                AppLog.write("serial=\(res.deviceSummary["serial"] ?? "?") model=\(res.deviceSummary["model"] ?? "?") arch=\(res.deviceSummary["arch"] ?? "?")")
            }
        }
    }

    /// 点击统计卡片,跳转到对应状态的检查项列表
    func openStatus(_ status: CheckStatus) {
        selection = "status:\(status.rawValue)"
    }

    /// 打开「系统信息」App(完整硬件报告,与 App 内各项数据同源对照)
    func openSystemInformation() {
        let candidates = [
            "/System/Applications/Utilities/System Information.app",
            "/System/Library/CoreServices/Applications/System Information.app",
        ]
        for p in candidates where FileManager.default.fileExists(atPath: p) {
            NSWorkspace.shared.open(URL(fileURLWithPath: p))
            return
        }
        // 兜底:按 Bundle ID 打开
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.SystemProfiler") {
            NSWorkspace.shared.open(app)
        }
    }

    /// 导出 HTML 报告
    func exportReport() {
        let html = ReportGenerator.html(from: result)
        let panel = NSSavePanel()
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        panel.nameFieldStringValue = "MacInspect验机报告_\(df.string(from: Date())).html"
        panel.allowedContentTypes = [.html]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert()
            alert.messageText = "导出失败"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func copySerial() {
        let serial = result.deviceSummary["serial"] ?? ""
        guard !serial.isEmpty, !serial.contains("未读取") else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(serial, forType: .string)
    }

    /// 勾选/取消人工检查项(macOS 11 兼容:手动通知视图更新)
    func toggleManual(_ index: Int) {
        guard result.manualChecks.indices.contains(index) else { return }
        result.manualChecks[index].done.toggle()
        objectWillChange.send()
    }
}

// MARK: - 分类定义
let kCategories = [
    ("hardware", "硬件身份"),
    ("mdm", "企业锁 / MDM"),
    ("firmware", "固件与启动安全"),
    ("security", "安全态势"),
    ("battery", "电池"),
    ("cpu", "CPU 与内存"),
    ("storage", "存储"),
    ("display", "显示"),
    ("camera", "摄像头与音频"),
    ("pairing", "组件配对"),
    ("network", "网络"),
    ("os", "系统信息"),
    ("users", "用户账户"),
    ("activation", "激活锁"),
    ("logs", "日志取证"),
    ("backup", "备份"),
]

// MARK: - 颜色
extension Color {
    static let passGreen = Color(red: 0.09, green: 0.64, blue: 0.29)
    static let warnOrange = Color(red: 0.85, green: 0.55, blue: 0.0)
    static let failRed = Color(red: 0.86, green: 0.15, blue: 0.15)
    static let infoBlue = Color(red: 0.15, green: 0.44, blue: 0.9)
    static let grayDim = Color(red: 0.45, green: 0.47, blue: 0.52)

    static func statusColor(_ s: CheckStatus) -> Color {
        switch s {
        case .pass: return .passGreen
        case .warn: return .warnOrange
        case .fail: return .failRed
        case .info: return .infoBlue
        case .unknown: return .grayDim
        }
    }
}

// MARK: - 主视图
struct ContentView: View {
    @StateObject var model = AppModel()

    var body: some View {
        NavigationView {
            sidebar
                .listStyle(SidebarListStyle())
                .frame(minWidth: 210)
            detail
        }
        .navigationTitle("MacInspect 验机助手")
        .frame(minWidth: 920, minHeight: 640)
        .onAppear {
            if model.result.items.isEmpty && !model.isScanning {
                model.startScan()
            }
        }
    }

    private var sidebar: some View {
        List(selection: $model.selection) {
            Section(header: Text("验机")) {
                NavigationLink(tag: "overview", selection: $model.selection) {
                    OverviewView(model: model)
                } label: {
                    Label("总览", systemImage: "gauge")
                }
                ForEach(kCategories, id: \.0) { key, name in
                    NavigationLink(tag: key, selection: $model.selection) {
                        CategoryView(model: model, category: name)
                    } label: {
                        Label(name, systemImage: icon(for: key))
                        if badgeCount(for: name) > 0 {
                            Spacer()
                            Text("\(badgeCount(for: name))")
                                .font(.caption2)
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(badgeCount(for: name) > 0 ? Color.failRed : Color.gray))
                        }
                    }
                }
                NavigationLink(tag: "manual", selection: $model.selection) {
                    ManualCheckView(model: model)
                } label: {
                    Label("人工检查清单", systemImage: "checklist")
                }
                NavigationLink(tag: "crosscheck", selection: $model.selection) {
                    ComparisonView(model: model)
                } label: {
                    Label("数据交叉验证", systemImage: "checkmark.seal")
                }
            }
            Section(header: Text("关于")) {
                NavigationLink(tag: "about", selection: $model.selection) {
                    AboutView()
                } label: {
                    Label("关于 MacInspect", systemImage: "info.circle")
                }
            }
        }
    }

    private func icon(for key: String) -> String {
        switch key {
        case "hardware": return "desktopcomputer"
        case "mdm": return "lock.shield"
        case "firmware": return "memorychip"
        case "security": return "shield.checkered"
        case "battery": return "battery.75"
        case "cpu": return "cpu"
        case "storage": return "internaldrive"
        case "display": return "display"
        case "camera": return "camera"
        case "pairing": return "link"
        case "network": return "wifi"
        case "os": return "macwindow"
        case "users": return "person.2"
        case "activation": return "lock"
        case "logs": return "doc.text.magnifyingglass"
        case "backup": return "clock.arrow.circlepath"
        default: return "circle"
        }
    }

    private func badgeCount(for category: String) -> Int {
        model.result.items(in: category).filter { $0.status == .fail || $0.status == .warn }.count
    }

    @ViewBuilder
    private var detail: some View {
        switch model.selection {
        case "overview": OverviewView(model: model)
        case "manual": ManualCheckView(model: model)
        case "crosscheck": ComparisonView(model: model)
        case "about": AboutView()
        case let s? where s.hasPrefix("status:"):
            let st = s.replacingOccurrences(of: "status:", with: "")
            StatusListView(model: model, status: CheckStatus(rawValue: st) ?? .info)
        default:
            let name = kCategories.first { $0.0 == model.selection }?.1 ?? ""
            CategoryView(model: model, category: name)
        }
    }
}

// MARK: - 总览
struct OverviewView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.isScanning {
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                        Text("正在检测硬件信息…首次约需 10-40 秒(已并行加速,请稍候)")
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 40)
                } else {
                    header
                    scoreCard
                    crossCheckCard
                    deviceCard
                    summaryCard
                }
            }
            .padding(24)
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("🛡️ Mac 验机")
                    .font(.title.bold())
                Text("全部检测均在本地完成,不上传序列号与结果")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button(action: { model.startScan() }) {
                Label("重新检测", systemImage: "arrow.clockwise")
            }
            .disabled(model.isScanning)
            Button(action: { model.exportReport() }) {
                Label("导出报告", systemImage: "square.and.arrow.up")
            }
            .disabled(model.isScanning || model.result.items.isEmpty)
        }
    }

    private var scoreCard: some View {
        let score = model.result.riskScore
        return HStack(spacing: 28) {
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: CGFloat(score) / 100)
                    .stroke(scoreColor(score), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text("\(score)")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundColor(scoreColor(score))
                    Text("/ 100 风险分")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 14) {
                Text("结论:\(model.result.riskLevel.text)")
                    .font(.headline)
                    .foregroundColor(scoreColor(score))
                HStack(spacing: 18) {
                    StatMini(count: model.result.passCount, label: "通过", color: .passGreen) {
                        model.openStatus(.pass)
                    }
                    StatMini(count: model.result.warnCount, label: "警告", color: .warnOrange) {
                        model.openStatus(.warn)
                    }
                    StatMini(count: model.result.failCount, label: "高风险", color: .failRed) {
                        model.openStatus(.fail)
                    }
                    StatMini(count: model.result.infoCount, label: "信息", color: .infoBlue) {
                        model.openStatus(.info)
                    }
                }
            }
            Spacer()
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(NSColor.controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.15), lineWidth: 1))
    }

    private func scoreColor(_ s: Int) -> Color {
        s >= 80 ? .failRed : (s >= 20 ? .warnOrange : .passGreen)
    }

    /// 交叉验证摘要卡片(点击跳转明细)
    private var crossCheckCard: some View {
        let checks = model.result.crossValidations
        let pass = checks.filter { $0.status == .pass }.count
        let allOK = !checks.isEmpty && pass == checks.count
        return Button {
            model.selection = "crosscheck"
        } label: {
            HStack(spacing: 12) {
                Image(systemName: allOK ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(allOK ? .passGreen : .warnOrange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(allOK ? "数据交叉验证:全部一致" : "数据交叉验证:\(checks.count - pass) 项不一致")
                        .font(.headline)
                        .foregroundColor(allOK ? .passGreen : .warnOrange)
                    Text("已自动用双数据源比对「序列号/型号/芯片/内存/macOS/磁盘/UUID/电池」等 \(checks.count) 项,与系统信息 App 同源")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text("查看明细 →")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.infoBlue)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(NSColor.controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(allOK ? Color.passGreen.opacity(0.4) : Color.warnOrange.opacity(0.4), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .help("点击查看交叉验证明细")
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("设备信息")
                    .font(.headline)
                Text("与「系统信息」同源")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.infoBlue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.infoBlue.opacity(0.12)))
                Spacer()
                Button(action: { model.openSystemInformation() }) {
                    Label("打开系统信息", systemImage: "info.circle")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("打开「系统信息」App 逐项对照(硬件→硬件概述/电池/存储/摄像头/音频/蓝牙 等)")
            }
            .padding(.bottom, 8)

            let rows: [(String, String)] = [
                ("序列号", model.result.deviceSummary["serial"] ?? "—"),
                ("型号", model.result.deviceSummary["model"] ?? "—"),
                ("芯片", model.result.deviceSummary["chip"] ?? "—"),
                ("内存", model.result.deviceSummary["ram"] ?? "—"),
                ("启动磁盘", model.result.deviceSummary["disk"] ?? "—"),
                ("macOS", model.result.deviceSummary["os"] ?? "—"),
                ("架构", model.result.deviceSummary["arch"] ?? "—"),
                ("检测时间", dateString(model.result.scannedAt)),
            ]
            ForEach(rows.indices, id: \.self) { i in
                HStack {
                    Text(rows[i].0)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .frame(width: 90, alignment: .leading)
                    Text(rows[i].1)
                        .font(.subheadline.weight(.medium))
                    if rows[i].0 == "序列号" && !(rows[i].1.contains("未读取")) {
                        Button(action: { model.copySerial() }) {
                            Image(systemName: "doc.on.doc")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("复制序列号")
                    }
                    Spacer()
                }
                .padding(.vertical, 5)
                if i < rows.count - 1 { Divider() }
            }

            Divider().padding(.vertical, 8)
            Text("📌 系统信息 App 对照位置:序列号/型号/芯片/内存 → 硬件·硬件概述;启动磁盘 → 硬件·存储;电池循环/健康度 → 硬件·电源;摄像头/音频 → 硬件·摄像头 / 硬件·音频;蓝牙 → 硬件·蓝牙")
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(NSColor.controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.15), lineWidth: 1))
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("⚠️ 使用说明")
                .font(.headline)
                .padding(.bottom, 4)
            Text("· 本工具仅作辅助参考,不替代 Apple 官方检测与保修查询")
            Text("· 红色「高风险」项务必逐条核实后再做交易决定")
            Text("· 激活锁 / 保修等强依赖 Apple 服务器的项,请用序列号到 Apple 官网确认")
            Text("· 交易前请配合「人工检查清单」完成外观与交互测试")
        }
        .font(.subheadline)
        .foregroundColor(.secondary)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(NSColor.controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.15), lineWidth: 1))
    }

    private func dateString(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: d)
    }
}

struct StatMini: View {
    let count: Int
    let label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(count)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(color)
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minWidth: 74)
            .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color.opacity(0.35), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .help("点击查看全部\(label)项")
    }
}

// MARK: - 状态筛选列表(点击统计卡片跳转)
struct StatusListView: View {
    @ObservedObject var model: AppModel
    let status: CheckStatus

    var body: some View {
        let items = model.result.items.filter { $0.status == status }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(status.chinese)项 · 共 \(items.count) 条")
                    .font(.title2.bold())
                Spacer()
                Button("← 返回总览") { model.selection = "overview" }
                    .controlSize(.regular)
            }
            .padding(20)

            Divider()

            if model.isScanning {
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text("正在检测…")
                }
                .padding(20)
                Spacer()
            } else if items.isEmpty {
                Text("当前没有\(status.chinese)项")
                    .foregroundColor(.secondary)
                    .padding(20)
                Spacer()
            } else {
                List(items) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(Color.statusColor(item.status))
                            .frame(width: 8, height: 8)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(item.category) · \(item.name)")
                                .font(.body.weight(.medium))
                            Text(item.detail)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            if let advice = item.advice {
                                Text("💡 \(advice)")
                                    .font(.caption)
                                    .foregroundColor(.warnOrange)
                                    .padding(.top, 2)
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
}

// MARK: - 分类检查页
struct CategoryView: View {
    @ObservedObject var model: AppModel
    let category: String

    var body: some View {
        let items = model.result.items(in: category)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(category)
                    .font(.title2.bold())
                Spacer()
                HStack(spacing: 10) {
                    statChip(items.filter { $0.status == .pass }.count, "通过", .passGreen, .pass)
                    statChip(items.filter { $0.status == .warn }.count, "警告", .warnOrange, .warn)
                    statChip(items.filter { $0.status == .fail }.count, "高风险", .failRed, .fail)
                    statChip(items.filter { $0.status == .info }.count, "信息", .infoBlue, .info)
                }
            }
            .padding(20)

            Divider()

            if model.isScanning {
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text("正在检测…")
                }
                .padding(20)
                Spacer()
            } else if items.isEmpty {
                Text("暂无检测数据,请先运行检测")
                    .foregroundColor(.secondary)
                    .padding(20)
                Spacer()
            } else {
                List {
                    ForEach(items) { item in
                        CheckRow(item: item)
                    }
                }
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    /// 分类页可点击的统计徽章
    private func statChip(_ count: Int, _ label: String, _ color: Color, _ status: CheckStatus) -> some View {
        Button {
            model.openStatus(status)
        } label: {
            HStack(spacing: 4) {
                Text("\(count)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(color)
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("点击查看全部\(label)项")
    }
}

struct CheckRow: View {
    let item: CheckItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(Color.statusColor(item.status))
                .frame(width: 9, height: 9)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.body.weight(.medium))
                    Text(item.status.chinese)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Color.statusColor(item.status))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.statusColor(item.status).opacity(0.14)))
                }
                Text(item.detail)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if let advice = item.advice {
                    Text("💡 \(advice)")
                        .font(.caption)
                        .foregroundColor(.warnOrange)
                        .padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 数据交叉验证(自动比对,无需人工对照)
struct ComparisonView: View {
    @ObservedObject var model: AppModel

    private var allPass: Bool {
        !model.result.crossValidations.isEmpty &&
        model.result.crossValidations.allSatisfy { $0.status == .pass }
    }

    var body: some View {
        let checks = model.result.crossValidations
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("数据交叉验证")
                    .font(.title2.bold())
                Spacer()
                Text("自动比对 · 无需人工对照")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(20)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 结论横幅
                    if model.isScanning {
                        HStack(spacing: 12) {
                            ProgressView().controlSize(.small)
                            Text("正在检测…")
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 30)
                    } else if checks.isEmpty {
                        Text("暂无数据,请先运行检测")
                            .foregroundColor(.secondary)
                            .padding(.vertical, 30)
                    } else {
                        HStack(spacing: 10) {
                            Image(systemName: allPass ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(allPass ? .passGreen : .warnOrange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(allPass ? "全部一致 — 数据与「系统信息」App 同源可靠" : "存在不一致项,请查看下方明细")
                                    .font(.headline)
                                    .foregroundColor(allPass ? .passGreen : .warnOrange)
                                Text("每个字段都由两个独立数据源读取后自动比对")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Text("\(checks.filter { $0.status == .pass }.count)/\(checks.count) 一致")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(allPass ? .passGreen : .warnOrange)
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(NSColor.controlBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(allPass ? Color.passGreen.opacity(0.4) : Color.warnOrange.opacity(0.4), lineWidth: 1))

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(checks) { c in
                                HStack(alignment: .top, spacing: 12) {
                                    Circle()
                                        .fill(Color.statusColor(c.status))
                                        .frame(width: 9, height: 9)
                                        .padding(.top, 5)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 8) {
                                            Text(c.field)
                                                .font(.body.weight(.medium))
                                            Text(statusText(c.status))
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(Color.statusColor(c.status))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(Color.statusColor(c.status).opacity(0.14)))
                                        }
                                        Text("\(c.sourceA) → \(c.valueA)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Text("\(c.sourceB) → \(c.valueB)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color(NSColor.controlBackgroundColor)))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.gray.opacity(0.12), lineWidth: 1))
                            }
                        }

                        Text("说明:数据源 A 与 B 均为 macOS 系统底层读取接口(与「系统信息」App 同源)。全部一致即代表读数可靠。")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(20)
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func statusText(_ s: CheckStatus) -> String {
        switch s {
        case .pass: return "一致"
        case .fail: return "不一致"
        case .warn: return "一侧不可用"
        default: return s.chinese
        }
    }
}

// MARK: - 人工检查清单
struct ManualCheckView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("人工检查清单")
                    .font(.title2.bold())
                Spacer()
                Text("\(model.result.manualChecks.filter { $0.done }.count) / \(model.result.manualChecks.count) 已完成")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(20)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("软件无法自动确认的项目,请在交易前逐项人工验证:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 2)

                    let groups = Dictionary(grouping: model.result.manualChecks, by: { $0.category })
                    ForEach(groups.keys.sorted(), id: \.self) { cat in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(cat)
                                .font(.headline)
                                .foregroundColor(.infoBlue)
                            let indices = model.result.manualChecks.indices.filter { model.result.manualChecks[$0].category == cat }
                            ForEach(indices, id: \.self) { idx in
                                let check = model.result.manualChecks[idx]
                                HStack(alignment: .top, spacing: 10) {
                                    Toggle("", isOn: Binding(
                                        get: { model.result.manualChecks[idx].done },
                                        set: { _ in model.toggleManual(idx) }
                                    ))
                                    .toggleStyle(CheckboxToggleStyle())
                                    .labelsHidden()
                                    Text(check.text)
                                        .font(.subheadline)
                                        .strikethrough(check.done, color: .secondary)
                                        .foregroundColor(check.done ? .secondary : .primary)
                                    Spacer()
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(NSColor.controlBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.15), lineWidth: 1))
                    }
                }
                .padding(20)
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
}

// MARK: - 关于
struct AboutView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 72))
                .foregroundColor(.infoBlue)
            Text("MacInspect 验机助手")
                .font(.title.bold())
            Text("v1.0.12 · 最低支持 macOS 11 Big Sur")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Text("面向二手 Mac 交易、门店验机与个人自检的本地验机工具。\n自动检测硬件身份、企业锁 / MDM、安全态势、电池、存储、外设真实性等,并输出风险评分与报告。")
                .multilineTextAlignment(.center)
                .font(.body)
                .foregroundColor(.secondary)
                .padding(.horizontal, 60)

            Divider().frame(width: 320)

            Text("Copyright © 2026 banqiu. Released under the MIT License.")
                .font(.caption)
                .foregroundColor(.secondary)

            Text("全部检测均在本地完成,不上传序列号、检测结果或报告内容。")
                .font(.caption)
                .foregroundColor(.secondary)

            Text("如果仍看不到序列号/UUID,请确认 /Applications 中的 MacInspect.app 已被本次新版覆盖。")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
