import Foundation

/// 报告导出:生成 HTML 验机报告
struct ReportGenerator {

    static func html(from result: InspectionResult) -> String {
        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let time = dateFmt.string(from: result.scannedAt)

        let summary = result.deviceSummary
        let summaryRows = [
            ("序列号", summary["serial"] ?? "—"),
            ("型号", summary["model"] ?? "—"),
            ("芯片", summary["chip"] ?? "—"),
            ("内存", summary["ram"] ?? "—"),
            ("macOS", summary["os"] ?? "—"),
            ("架构", summary["arch"] ?? "—"),
        ]

        var body = ""
        for (k, v) in summaryRows {
            body += "<tr><td class='k'>\(esc(k))</td><td class='v'>\(esc(v))</td></tr>"
        }

        var sections = ""
        for cat in result.categories {
            var rows = ""
            for item in result.items(in: cat) {
                let color = statusColor(item.status)
                let advice = item.advice.map { "<div class='advice'>💡 \(esc($0))</div>" } ?? ""
                rows += """
                <tr>
                  <td class='name'>\(esc(item.name))</td>
                  <td class='detail'>\(esc(item.detail))\(advice)</td>
                  <td class='status'><span class='badge \(color)'>\(item.status.chinese)</span></td>
                </tr>
                """
            }
            sections += """
            <h2>\(esc(cat))</h2>
            <table><thead><tr><th style="width:22%">检查项</th><th>详情</th><th style="width:90px">结论</th></tr></thead><tbody>\(rows)</tbody></table>
            """
        }

        var manual = ""
        for (i, m) in result.manualChecks.enumerated() {
            manual += "<li><span class='mc-cat'>[\(esc(m.category))]</span> \(esc(m.text))</li>"
        }

        let score = result.riskScore
        let level = result.riskLevel
        let borderColor = score >= 80 ? "#dc2626" : (score >= 20 ? "#d97706" : "#16a34a")
        let scoreClass = score >= 80 ? "red" : (score >= 20 ? "orange" : "green")

        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <title>MacInspect 验机报告</title>
        <style>
          body { font-family: -apple-system, "PingFang SC", "Helvetica Neue", sans-serif; background: #f5f6f8; color: #1d2129; margin: 0; padding: 32px 16px; }
          .wrap { max-width: 860px; margin: 0 auto; }
          h1 { font-size: 26px; margin: 0 0 4px; }
          .meta { color: #6b7280; font-size: 13px; margin-bottom: 24px; }
          .banner { display: flex; gap: 12px; flex-wrap: wrap; margin-bottom: 24px; }
          .stat { background: #fff; border-radius: 12px; padding: 16px 20px; flex: 1; min-width: 110px; box-shadow: 0 1px 3px rgba(0,0,0,.06); }
          .stat .num { font-size: 28px; font-weight: 700; }
          .stat .lbl { font-size: 12px; color: #6b7280; margin-top: 2px; }
          .green { color: #16a34a; } .orange { color: #d97706; } .red { color: #dc2626; } .blue { color: #2563eb; }
          .risk { background: #fff; border-radius: 12px; padding: 18px 22px; margin-bottom: 24px; box-shadow: 0 1px 3px rgba(0,0,0,.06); border-left: 5px solid #16a34a; }
          .risk-score { font-size: 40px; font-weight: 800; }
          .risk-text { font-size: 15px; margin-top: 6px; }
          h2 { font-size: 17px; margin: 28px 0 10px; padding-bottom: 6px; border-bottom: 1px solid #e5e7eb; }
          table { width: 100%; border-collapse: collapse; background: #fff; border-radius: 10px; overflow: hidden; box-shadow: 0 1px 3px rgba(0,0,0,.06); }
          th { background: #fafafa; text-align: left; font-size: 12px; color: #6b7280; padding: 10px 12px; border-bottom: 1px solid #e5e7eb; }
          td { padding: 10px 12px; border-bottom: 1px solid #f0f1f3; font-size: 13px; vertical-align: top; }
          tr:last-child td { border-bottom: none; }
          .k { color: #6b7280; width: 110px; }
          .v { font-weight: 500; }
          .name { font-weight: 600; }
          .detail { color: #4b5563; }
          .advice { margin-top: 4px; color: #b45309; font-size: 12px; }
          .badge { display: inline-block; padding: 3px 10px; border-radius: 999px; font-size: 12px; font-weight: 600; }
          .badge.pass { background: #dcfce7; color: #16a34a; }
          .badge.warn { background: #fef3c7; color: #b45309; }
          .badge.fail { background: #fee2e2; color: #dc2626; }
          .badge.info, .badge.unknown { background: #eff6ff; color: #2563eb; }
          ul.manual { background: #fff; border-radius: 10px; padding: 16px 16px 16px 36px; box-shadow: 0 1px 3px rgba(0,0,0,.06); }
          ul.manual li { font-size: 13px; line-height: 2; color: #374151; }
          .mc-cat { color: #2563eb; font-size: 12px; }
          .footer { color: #9ca3af; font-size: 12px; text-align: center; margin-top: 32px; }
        </style>
        </head>
        <body>
        <div class="wrap">
          <h1>🛡️ MacInspect 验机报告</h1>
          <div class="meta">生成时间:\(time) · 本报告由 MacInspect 在本地生成,不上传任何数据</div>

          <div class="banner">
            <div class="stat"><div class="num">\(result.passCount)</div><div class="lbl">✅ 通过</div></div>
            <div class="stat"><div class="num orange">\(result.warnCount)</div><div class="lbl">⚠️ 警告</div></div>
            <div class="stat"><div class="num red">\(result.failCount)</div><div class="lbl">❌ 高风险</div></div>
            <div class="stat"><div class="num blue">\(result.infoCount)</div><div class="lbl">ℹ️ 信息</div></div>
          </div>

          <div class="risk" style="border-left-color: \(borderColor)">
            <div>风险评分</div>
            <div class="risk-score \(scoreClass)">\(score) / 100</div>
            <div class="risk-text \(scoreClass)">\(level.text)</div>
          </div>

          <h2>设备信息</h2>
          <table><tbody>\(body)</tbody></table>

          \(sections)

          <h2>📋 人工检查清单</h2>
          <ul class="manual">\(manual)</ul>

          <div class="footer">MacInspect 验机助手 · 本工具仅作辅助参考,不替代 Apple 官方检测<br>Copyright © 2026 banqiu. Released under the MIT License.</div>
        </div>
        </body>
        </html>
        """
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func statusColor(_ s: CheckStatus) -> String {
        switch s {
        case .pass: return "pass"
        case .warn: return "warn"
        case .fail: return "fail"
        case .info: return "info"
        case .unknown: return "unknown"
        }
    }
}
