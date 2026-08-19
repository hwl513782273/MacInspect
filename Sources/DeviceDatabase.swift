// 自动生成:Mac 全系列设备知识库(源自 mac_all_devices.json,仅保留有效 A 型号标识)
// 用途:硬件身份 → 官方型号对照,交叉验证芯片/型号是否被更换
import Foundation

struct DeviceInfo {
    let name: String      // 官方名称
    let chip: String      // 应配芯片(M5/M4/M1 或空=Intel)
    let category: String  // 分类
    let year: String      // 发布年份
}

/// A 型号标识 → 设备信息(过滤无效占位如 R2032)
let macDeviceDatabase: [String: DeviceInfo] = [
    "A1481": DeviceInfo(name: "Mac Pro(2013 年末)", chip: "", category: "Mac Pro", year: "2013"),
    "A1862": DeviceInfo(name: "iMac Pro(2017 年)", chip: "", category: "iMac", year: "2017"),
    "A1991": DeviceInfo(name: "Mac Pro(2019 年)", chip: "", category: "Mac Pro", year: "2019"),
    "A2115": DeviceInfo(name: "iMac(Retina 5K, 27 英寸, 2020 年)", chip: "", category: "iMac", year: "2020"),
    "A2116": DeviceInfo(name: "iMac(Retina 4K, 21.5 英寸, 2019 年)", chip: "", category: "iMac", year: "2019"),
    "A2179": DeviceInfo(name: "MacBook Air(13 英寸, 2020 年)", chip: "", category: "MacBook Air", year: "2020"),
    "A2304": DeviceInfo(name: "Mac Pro(机架式, 2019 年)", chip: "", category: "Mac Pro", year: "2019"),
    "A2337": DeviceInfo(name: "MacBook Air(M1, 2020 年)", chip: "M1", category: "MacBook Air", year: "2020"),
    "A2438": DeviceInfo(name: "iMac(24 英寸, M1, 2021 年, 端口×4)", chip: "M1", category: "iMac", year: "2021"),
    "A2439": DeviceInfo(name: "iMac(24 英寸, M1, 2021 年, 端口×2)", chip: "M1", category: "iMac", year: "2021"),
    "A2681": DeviceInfo(name: "MacBook Air(M2, 2022 年)", chip: "M2", category: "MacBook Air", year: "2022"),
    "A2780": DeviceInfo(name: "MacBook Pro(16 英寸, 2023 年)", chip: "M2 Pro", category: "MacBook Pro", year: "2023"),
    "A2873": DeviceInfo(name: "iMac(24 英寸, 2023 年, 端口×4)", chip: "M3", category: "iMac", year: "2023"),
    "A2874": DeviceInfo(name: "iMac(24 英寸, 2023 年, 端口×2)", chip: "M3", category: "iMac", year: "2023"),
    "A2918": DeviceInfo(name: "MacBook Pro(14 英寸, M3, 2023 年 11 月)", chip: "M3", category: "MacBook Pro", year: "2023"),
    "A2941": DeviceInfo(name: "MacBook Air(15 英寸, M2, 2023 年)", chip: "M2", category: "MacBook Air", year: "2023"),
    "A2991": DeviceInfo(name: "MacBook Pro(16 英寸, 2023 年 11 月)", chip: "M3 Pro", category: "MacBook Pro", year: "2023"),
    "A2992": DeviceInfo(name: "MacBook Pro(14 英寸, M3 Pro/Max, 2023 年 11 月)", chip: "M3 Pro", category: "MacBook Pro", year: "2023"),
    "A3112": DeviceInfo(name: "MacBook Pro(14 英寸, M4, 2024 年)", chip: "M4", category: "MacBook Pro", year: "2024"),
    "A3113": DeviceInfo(name: "MacBook Air(13 英寸, M3, 2024 年)", chip: "M3", category: "MacBook Air", year: "2024"),
    "A3114": DeviceInfo(name: "MacBook Air(15 英寸, M3, 2024 年)", chip: "M3", category: "MacBook Air", year: "2024"),
    "A3137": DeviceInfo(name: "iMac(24 英寸, 2024 年, 端口×4)", chip: "M4", category: "iMac", year: "2024"),
    "A3240": DeviceInfo(name: "MacBook Air(13 英寸, M4, 2025 年)", chip: "M4", category: "MacBook Air", year: "2025"),
    "A3241": DeviceInfo(name: "MacBook Air(15 英寸, M4, 2025 年)", chip: "M4", category: "MacBook Air", year: "2025"),
    "A3247": DeviceInfo(name: "iMac(24 英寸, 2024 年, 端口×2)", chip: "M4", category: "iMac", year: "2024"),
    "A3401": DeviceInfo(name: "MacBook Pro(14 英寸, M4 Pro/Max, 2024 年)", chip: "M4 Pro", category: "MacBook Pro", year: "2024"),
    "A3403": DeviceInfo(name: "MacBook Pro(16 英寸, 2024 年)", chip: "M4 Pro", category: "MacBook Pro", year: "2024"),
    "A3404": DeviceInfo(name: "MacBook Neo(13 英寸，A18 Pro)", chip: "", category: "MacBook Neo", year: "2026"),
    "A3426": DeviceInfo(name: "MacBook Pro(14 英寸, M5 Pro/Max, 2026 年)", chip: "M5 Pro", category: "MacBook Pro", year: "2026"),
    "A3428": DeviceInfo(name: "MacBook Pro(16 英寸, 2026 年)", chip: "M5 Pro", category: "MacBook Pro", year: "2026"),
    "A3434": DeviceInfo(name: "MacBook Pro(14 英寸, M5)", chip: "M5", category: "MacBook Pro", year: "2025"),
    "A3448": DeviceInfo(name: "MacBook Air(15 英寸, M5, 2026 年)", chip: "M5", category: "MacBook Air", year: "2026"),
    "A3449": DeviceInfo(name: "MacBook Air(13 英寸, M5, 2026 年)", chip: "M5", category: "MacBook Air", year: "2026"),
]
