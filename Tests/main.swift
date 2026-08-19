// 无头验证:直接运行检查引擎,打印各分类检查项与风险评分
import Foundation

let engine = InspectionEngine()
print("==> 开始采集(引擎使用真实系统命令)...")
engine.collect()
let result = engine.runAll()

print("\n==> 设备摘要:")
for (k, v) in result.deviceSummary {
    print("   \(k): \(v)")
}

print("\n==> 检查项统计:")
print("   PASS: \(result.passCount)  WARN: \(result.warnCount)  FAIL: \(result.failCount)  INFO: \(result.infoCount)")
print("   风险评分: \(result.riskScore)/100  等级: \(result.riskLevel.text)")

print("\n==> 按分类输出:")
for cat in result.categories {
    print("\n[\(cat)]")
    for item in result.items(in: cat) {
        let badge = item.status.chinese
        print("   \(badge) | \(item.name) | \(item.detail.prefix(90))")
        if let advice = item.advice {
            print("        💡 \(advice.prefix(80))")
        }
    }
}

print("\n==> 人工检查清单: \(result.manualChecks.count) 项")
for m in result.manualChecks {
    print("   [\(m.category)] \(m.text)")
}

print("\n==> 交叉验证(双数据源自动比对):")
for c in result.crossValidations {
    print("   \(c.field) [\(c.status.chinese)] \(c.sourceA)=\(c.valueA) | \(c.sourceB)=\(c.valueB)")
}

// 验证报告生成
let html = ReportGenerator.html(from: result)
print("\n==> HTML 报告长度: \(html.count) 字符")
print("==> 无头验证完成 ✅")
