import Foundation

/// 检查状态
enum CheckStatus: String, Codable {
    case pass = "PASS"
    case warn = "WARN"
    case fail = "FAIL"
    case info = "INFO"
    case unknown = "UNKNOWN"

    var chinese: String {
        switch self {
        case .pass: return "通过"
        case .warn: return "警告"
        case .fail: return "高风险"
        case .info: return "信息"
        case .unknown: return "未知"
        }
    }

    /// 状态色名称(由视图层映射到颜色)
    var colorKey: String {
        switch self {
        case .pass: return "green"
        case .warn: return "orange"
        case .fail: return "red"
        case .info: return "blue"
        case .unknown: return "gray"
        }
    }

    var score: Int {
        switch self {
        case .fail: return 20
        case .warn: return 5
        default: return 0
        }
    }
}

/// 单项检查结果
struct CheckItem: Identifiable {
    let id = UUID()
    let category: String   // 所属分类
    let name: String       // 检查项名称
    var status: CheckStatus
    var detail: String     // 原始值 / 说明
    var advice: String?    // 建议
}

/// 人工检查清单项
struct ManualCheck: Identifiable {
    let id = UUID()
    let category: String
    let text: String
    var done: Bool = false
}

/// 交叉验证结果:同一字段用两个独立数据源读取并自动比对
struct FieldComparison: Identifiable {
    let id = UUID()
    let field: String       // 字段名
    let sourceA: String     // 数据源 A
    let sourceB: String     // 数据源 B
    let valueA: String      // A 读取值
    let valueB: String      // B 读取值
    let status: CheckStatus // pass=一致 fail=不一致 warn=一侧不可用
}

/// 风险等级
enum RiskLevel {
    case low, moderate, high, critical

    var text: String {
        switch self {
        case .low: return "可接受风险 —— 设备看起来正常,可以放心交易"
        case .moderate: return "谨慎对待 —— 发现少量问题,建议逐项确认"
        case .high: return "需要进一步调查 —— 存在明显疑点,务必核实后再决定"
        case .critical: return "不建议购买 —— 检测到高风险项,可能存在欺诈风险"
        }
    }

    var colorKey: String {
        switch self {
        case .low: return "green"
        case .moderate: return "orange"
        case .high: return "orange"
        case .critical: return "red"
        }
    }
}

/// 一次检测的完整结果
final class InspectionResult: ObservableObject {
    @Published var items: [CheckItem] = []
    @Published var manualChecks: [ManualCheck] = []
    @Published var deviceSummary: [String: String] = [:]
    @Published var crossValidations: [FieldComparison] = []
    @Published var scannedAt = Date()

    var passCount: Int { items.filter { $0.status == .pass }.count }
    var warnCount: Int { items.filter { $0.status == .warn }.count }
    var failCount: Int { items.filter { $0.status == .fail }.count }
    var infoCount: Int { items.filter { $0.status == .info }.count }

    var riskScore: Int {
        let raw = items.reduce(0) { $0 + $1.status.score }
        return min(raw, 100)
    }

    var riskLevel: RiskLevel {
        let s = riskScore
        if s >= 80 { return .critical }
        if s >= 50 { return .high }
        if s >= 20 { return .moderate }
        return .low
    }

    var categories: [String] {
        var seen: [String] = []
        for item in items where !seen.contains(item.category) {
            seen.append(item.category)
        }
        return seen
    }

    func items(in category: String) -> [CheckItem] {
        items.filter { $0.category == category }
    }
}
