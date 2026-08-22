import Foundation

/// 检查引擎:采集系统信息并生成逐项检查结果
/// 设计参考:二手 Mac 验机通用思路(硬件身份 / 企业锁 / 安全态势 / 电池 / 存储 / 外设真实性 / 日志取证 / 人工清单)
final class InspectionEngine {

    // MARK: - 电池容量对照表 (Model Identifier -> 设计容量 mAh)
    // 来源: Apple 官方技术规格 / EveryMac / iFixit 等公开资料
    private static let batteryDesignCapacityMap: [String: Int] = [
        // MacBook Air (2008-2026)
        "MacBookAir1,1": 4800,
        "MacBookAir2,1": 4800,
        "MacBookAir3,1": 3100,
        "MacBookAir3,2": 4400,
        "MacBookAir4,1": 3100,
        "MacBookAir4,2": 4400,
        "MacBookAir5,1": 3100,
        "MacBookAir5,2": 4400,
        "MacBookAir6,1": 3300,
        "MacBookAir6,2": 4700,
        "MacBookAir7,1": 3400,
        "MacBookAir7,2": 4700,
        "MacBookAir8,1": 4400,
        "MacBookAir8,2": 4380,
        "MacBookAir9,1": 4380,
        "MacBookAir10,1": 4380,
        "Mac14,2": 4614,
        "Mac14,15": 5833,
        "Mac15,12": 4614,
        "Mac15,13": 5833,
        "Mac16,12": 4700,
        "Mac16,13": 5833,
        "Mac17,3": 4700,
        "Mac17,4": 5833,
        
        // 12-inch MacBook (2015-2017)
        "MacBook8,1": 5260,
        "MacBook9,1": 5480,
        "MacBook10,1": 5480,
        
        // MacBook Pro 13-inch (Intel, 2009-2020)
        "MacBookPro5,5": 5200,
        "MacBookPro7,1": 5500,
        "MacBookPro8,1": 5500,
        "MacBookPro9,2": 5500,
        "MacBookPro10,2": 6400,
        "MacBookPro11,2": 6400,
        "MacBookPro11,1": 6230,
        "MacBookPro12,1": 6600,
        "MacBookPro13,1": 4800,
        "MacBookPro13,2": 4300,
        "MacBookPro14,1": 4800,
        "MacBookPro14,2": 4300,
        "MacBookPro15,2": 5100,
        "MacBookPro15,4": 5100,
        "MacBookPro16,2": 5100,
        "MacBookPro16,3": 5100,
        
        // MacBook Pro 15-inch (Intel, 2009-2019)
        "MacBookPro5,3": 6400,
        "MacBookPro6,1": 8400,
        "MacBookPro6,2": 6800,
        "MacBookPro8,2": 6800,
        "MacBookPro9,1": 6800,
        "MacBookPro10,1": 8400,
        "MacBookPro11,3": 8400,
        "MacBookPro11,4": 8750,
        "MacBookPro11,5": 8750,
        "MacBookPro13,3": 6670,
        "MacBookPro14,3": 6670,
        "MacBookPro15,1": 7336,
        "MacBookPro15,3": 7336,
        
        // MacBook Pro 16-inch (Intel, 2019)
        "MacBookPro16,1": 8800,
        
        // MacBook Pro 13-inch (Apple Silicon, 2020-2022)
        "MacBookPro17,1": 5152,
        "Mac14,7": 5152,
        
        // MacBook Pro 14-inch (Apple Silicon, 2021-2026)
        "MacBookPro18,3": 6068,
        "MacBookPro18,4": 6068,
        "MacBookPro18,5": 6068,
        "MacBookPro18,6": 6068,
        "Mac14,5": 6263,
        "Mac14,9": 6263,
        "Mac15,3": 6300,
        "Mac15,6": 6300,
        "Mac15,8": 6300,
        "Mac15,10": 6300,
        "Mac16,1": 6300,
        "Mac16,6": 6300,
        "Mac16,8": 6300,
        "Mac17,2": 6300,
        "Mac17,7": 6300,
        "Mac17,9": 6300,
        
        // MacBook Neo (2026, A18 Pro) - 13-inch
        "Mac17,5": 3200,
        
        // MacBook Pro 16-inch (Apple Silicon, 2021-2026)
        "MacBookPro18,1": 8652,
        "MacBookPro18,2": 8652,
        "Mac14,6": 8652,
        "Mac14,10": 8652,
        "Mac15,7": 8652,
        "Mac15,9": 8652,
        "Mac15,11": 8652,
        "Mac16,5": 8652,
        "Mac16,7": 8652,
        "Mac17,6": 8652,
        "Mac17,8": 8652,
    ]

    // MARK: - 原始数据
    private var spAll = ""          // system_profiler 组合输出
    private var ioregAll = ""       // ioreg -l 输出(序列号/UUID 等核心字段的快速来源)
    private var serial = ""
    private var modelID = ""
    private var isAppleSilicon = false
    private var processIsRosetta = false   // 硬件 arm64 但进程 x86_64(Rosetta)
    private let specsDB = MacSpecsDatabase()  // 内置 110 型号完整参数库(MacSpecs.json)

    // MARK: - 采集(关键硬件优先用 ioreg,快、稳、Rosetta 无关;system_profiler 作为补充)
    func collect() {
        // 1. ioreg 直接读核心字段(轻量子树,秒级,Rosetta 下立即生效,不依赖 system_profiler)
        ioregAll = SystemRunner.bash("ioreg -rd1 -c IOPlatformExpertDevice 2>/dev/null", timeout: 10)
        serial = extract(ioregAll, #"IOPlatformSerialNumber\" =\s*\"([A-Z0-9]{8,})\""#) ?? ""

        // 2. SPHardwareDataType 作为补充(用于 Model Name 友好名、Activation Lock 等)
        //    即使超时/失败,ioreg 已能保证序列号与 UUID 拿到
        spAll = SystemRunner.bash("system_profiler SPHardwareDataType", timeout: 30)
        if serial.isEmpty {
            serial = extract(spAll, #"Serial Number[^:]*:\s*([A-Z0-9]{8,})"#) ?? ""
        }

        modelID = SystemRunner.bash("sysctl -n hw.model", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        let procArch = SystemRunner.bash("uname -m", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        let hwArm64 = SystemRunner.bash("sysctl -in hw.optional.arm64 2>/dev/null", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        isAppleSilicon = hwArm64 == "1"
        processIsRosetta = isAppleSilicon && procArch == "x86_64"

        // 3. 其余 datatype 并行(电池/内存/显示/摄像头/音频/蓝牙)
        let group = DispatchGroup()
        var results = ["", ""]
        let lock = NSLock()
        let scripts: [(Int, String, TimeInterval)] = [
            (0, "system_profiler -detailLevel mini SPPowerDataType SPMemoryDataType SPDisplaysDataType SPCameraDataType", 20),
            (1, "system_profiler -detailLevel mini SPAudioDataType SPBluetoothDataType SPiBridgeDataType SPAirPortDataType", 20),
        ]
        for (idx, script, timeout) in scripts {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let out = SystemRunner.bash(script, timeout: timeout)
                lock.lock(); results[idx] = out; lock.unlock()
                group.leave()
            }
        }
        group.wait()
        spAll += "\n" + results[0] + "\n" + results[1]

        // 1.27 修复:-detailLevel mini 会省略电池健康度百分比,单独补跑一次完整 SPPowerDataType。
        let spPowerFull = SystemRunner.bash("system_profiler SPPowerDataType", timeout: 20)
        if !spPowerFull.isEmpty {
            spAll += "\n" + spPowerFull
        }

        // 诊断:记录采集到的关键字段
        AppLog.write("COLLECT: serial=\(serial.isEmpty ? "(空)" : serial)")
        AppLog.write("COLLECT: modelID=\(modelID.isEmpty ? "(空)" : modelID)")
        AppLog.write("COLLECT: isAppleSilicon=\(isAppleSilicon) processIsRosetta=\(processIsRosetta)")
        AppLog.write("COLLECT: spAll.len=\(spAll.count) ioregAll.len=\(ioregAll.count)")
    }

    // MARK: - 正则辅助
    private func extract(_ text: String, _ pattern: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = r.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        if m.numberOfRanges > 1 {
            return ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ns.substring(with: m.range(at: 0)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func contains(_ text: String, _ sub: String) -> Bool {
        text.range(of: sub, options: .caseInsensitive) != nil
    }

    /// 提取 system_profiler 文本中某个段标题之后的内容(标题顶格,内容缩进)
    private func section(of text: String, title: String) -> String {
        guard let r = text.range(of: title + ":", options: .caseInsensitive) else { return "" }
        let tail = text[r.lowerBound...]
        if let next = tail.range(of: "\n(?=[A-Za-z][A-Za-z ]*:)", options: .regularExpression) {
            return String(tail[..<next.lowerBound])
        }
        return String(tail)
    }

    /// 精确读取主板 board-id(用 sed 提取 ioreg 中 board-id" = <...> 内的全部内容)
    /// 兼容两种格式:Apple Silicon <22000000>、Intel <"Mac-CB7B23...">
    private func boardID() -> String {
        let raw = SystemRunner.bash(#"ioreg -p IODeviceTree -l 2>/dev/null | grep '"board-id"' | head -1 | sed -n 's/.*board-id" *= *<\([^>]*\)>.*/\1/p'"#, timeout: 5)
        let clean = raw.replacingOccurrences(of: "\"", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        // 兜底:全零占位符视为无效
        if clean.isEmpty || clean.allSatisfy({ $0 == "0" }) {
            return ""
        }
        return "board-id <\(clean)>"
    }

    // MARK: - 1. 硬件身份与真实性
    private func hardwareIdentity() -> [CheckItem] {
        var out: [CheckItem] = []

        if serial.count >= 10 {
            out.append(.init(category: "硬件身份", name: "序列号", status: .pass,
                             detail: "序列号有效:\(serial)", advice: "建议用序列号在 Apple 官网查询保修与配置"))
        } else {
            out.append(.init(category: "硬件身份", name: "序列号", status: .fail,
                             detail: "序列号缺失或异常(\(serial))", advice: "序列号异常可能意味着主板被更换"))
        }

        let uuid = extract(ioregAll, #"IOPlatformUUID\" =\s*\"([A-F0-9\-]{30,})\""#) ?? extract(spAll, #"Hardware UUID:\s*([A-F0-9\-]{30,})"#)
        if let uuid {
            out.append(.init(category: "硬件身份", name: "硬件 UUID", status: .pass, detail: uuid))
        } else {
            out.append(.init(category: "硬件身份", name: "硬件 UUID", status: .warn, detail: "未能读取硬件 UUID"))
        }

        let modelName = extract(spAll, #"Model Name:\s*(.+)"#)
        if !modelID.isEmpty {
            out.append(.init(category: "硬件身份", name: "型号标识", status: .pass,
                             detail: "\(modelName ?? "未知型号") (\(modelID))"))
        } else {
            out.append(.init(category: "硬件身份", name: "型号标识", status: .fail, detail: "无法读取型号标识"))
        }

        let boardID = boardID()
        if !boardID.isEmpty {
            out.append(.init(category: "硬件身份", name: "主板 ID (board-id)", status: .pass,
                             detail: boardID))
        } else {
            out.append(.init(category: "硬件身份", name: "主板 ID (board-id)", status: .warn,
                             detail: "未能提取 board-id", advice: "读不到主板标识时需留意主板更换可能"))
        }

        // 官方型号对照:A 开头 Model Number(如 A3448)匹配内置知识库,交叉验证芯片是否被换
        let modelNum = extract(spAll, #"Model Number:\s*(A\d{4,5})"#)
        if let mn = modelNum, let info = macDeviceDatabase[mn] {
            var detail = "官方资料: \(info.name)"
            var st: CheckStatus = .pass
            if !info.chip.isEmpty {
                let officialIsM = info.chip.hasPrefix("M")
                if isAppleSilicon == officialIsM {
                    detail += " · 芯片匹配(应配 \(info.chip))"
                } else {
                    st = .fail
                    detail += " · 芯片不符!当前 \(isAppleSilicon ? "Apple Silicon" : "Intel"),官方应配 \(info.chip)"
                }
            }
            out.append(.init(category: "硬件身份", name: "官方型号对照", status: st,
                             detail: detail,
                             advice: st == .fail ? "主板或芯片可能被更换/刷机,需警惕组装机" : nil))
        } else {
            out.append(.init(category: "硬件身份", name: "官方型号对照", status: .info,
                             detail: "未提取到 A 开头型号编号,跳过对照(部分机型 Model Number 非 A 格式属正常)"))
        }

        // 序列号前缀 → 产地/组装工厂(用户提供规则:3 位前缀优先,2 位兜底)
        if serial.count >= 3 {
            let origin = productionOrigin(forSerial: serial)
            if !origin.isEmpty {
                out.append(.init(category: "硬件身份", name: "产地区域", status: .info,
                                 detail: "\(origin) (序列号前缀 \(String(serial.prefix(3).uppercased())))"))
            } else {
                out.append(.init(category: "硬件身份", name: "产地区域", status: .info,
                                 detail: "序列号前缀 \(String(serial.prefix(3).uppercased())) 未收录,暂无法判定产地"))
            }
        }

        // 内置完整参数库对照(110 型号):展示模具型号/尺寸/芯片/电池等全字段
        if let spec = specsDB.lookup(identifier: modelID) {
            var detail = "模具 \(spec.model_no.isEmpty ? "?" : spec.model_no)"
            if !spec.chip.isEmpty { detail += " · \(spec.chip)" }
            if !spec.screen.isEmpty { detail += " · \(spec.screen)" }
            if !spec.battery.isEmpty { detail += " · \(spec.battery)" }
            if !spec.dimensions_weight.isEmpty { detail += " · \(spec.dimensions_weight)" }
            var advice = "发布 \(spec.intro.isEmpty ? "?" : spec.intro)"
            if !spec.ram_storage.isEmpty { advice += " · \(spec.ram_storage)" }
            if !spec.charging.isEmpty { advice += " · \(spec.charging)" }
            if !spec.battery_life.isEmpty { advice += " · \(spec.battery_life)" }
            if !spec.security_chip.isEmpty { advice += " · \(spec.security_chip)" }
            out.append(.init(category: "硬件身份", name: "机型参数(官方)", status: .pass,
                             detail: detail, advice: advice.isEmpty ? nil : advice))
        } else {
            out.append(.init(category: "硬件身份", name: "机型参数(官方)", status: .warn,
                             detail: "型号 \(modelID) 未收录于内置参数库",
                             advice: "可更新参数库或访问 support.apple.com/specs 查询"))
        }
        return out
    }

    /// 序列号前缀 → 产地/组装工厂(3 位优先,2 位兜底)
    /// 规则来源:用户提供
    private func productionOrigin(forSerial serial: String) -> String {
        let p3 = String(serial.prefix(3)).uppercased()
        let p2 = String(serial.prefix(2)).uppercased()
        // 3 位精确规则(C02 单独判定为上海广达,优先于 C0 的深圳富士康)
        if p3 == "C02" { return "中国上海 广达 (Quanta)" }
        // 2 位规则
        switch p2 {
        case "C0", "C3", "C7": return "中国深圳 富士康 (Foxconn)"
        case "FK", "F1", "F2": return "中国郑州 富士康 (Foxconn)"
        case "DN": return "中国成都 富士康 (Foxconn)"
        case "W8": return "中国上海"
        case "CK": return "爱尔兰科克 (Cork)"
        case "VM": return "捷克 富士康 (Foxconn)"
        case "FC", "XA", "XB": return "美国 (USA)"
        case "RN": return "墨西哥 (Mexico)"
        default: return ""
        }
    }

    // MARK: - 2. 企业锁与 MDM
    private func enterpriseLocks() -> [CheckItem] {
        var out: [CheckItem] = []
        let enroll = SystemRunner.bash("profiles status -type enrollment 2>/dev/null", timeout: 6)

        if contains(enroll, "Enrolled via DEP: Yes") || contains(enroll, "Enrolled via DEP:Yes") || contains(enroll, "DEP: Yes") {
            out.append(.init(category: "企业锁 / MDM", name: "DEP 自动注册", status: .fail,
                             detail: "设备已注册企业 DEP", advice: "企业锁设备,交易风险极高,建议放弃"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "DEP 自动注册", status: .pass, detail: "未检测到 DEP 注册"))
        }

        if contains(enroll, "MDM enrollment: Yes") || contains(enroll, "MDM: Yes") || contains(enroll, "MDM enrollment:Yes") {
            out.append(.init(category: "企业锁 / MDM", name: "MDM 管理", status: .fail,
                             detail: "设备处于 MDM 管理下", advice: "公司资产机,可能被远程锁定"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "MDM 管理", status: .pass, detail: "未检测到 MDM 管理"))
        }

        let configLock = SystemRunner.bash("ioreg -l | grep -i ConfigurationURL", timeout: 5)
        if !configLock.isEmpty {
            out.append(.init(category: "企业锁 / MDM", name: "配置锁", status: .fail,
                             detail: "检测到 Configuration Lock", advice: "设备被企业锁定,无法正常使用"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "配置锁", status: .pass, detail: "未检测到配置锁"))
        }

        let mdmProfiles = SystemRunner.bash("profiles list 2>/dev/null | grep -i com.apple.mdm", timeout: 6)
        if !mdmProfiles.isEmpty {
            out.append(.init(category: "企业锁 / MDM", name: "MDM 描述文件", status: .fail,
                             detail: "系统内存在 MDM 描述文件", advice: "存在 MDM 描述文件,务必查清来源"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "MDM 描述文件", status: .pass, detail: "未发现 MDM 描述文件"))
        }

        let jamf = SystemRunner.bash("ls /Library/LaunchDaemons/com.jamfsoftware.jamf.daemon.plist /usr/local/bin/jamf /Library/Preferences/com.jamfsoftware.jamf.plist 2>/dev/null", timeout: 5)
        if !jamf.isEmpty {
            out.append(.init(category: "企业锁 / MDM", name: "JAMF 管理端", status: .fail,
                             detail: "检测到 JAMF 组件:\(jamf.replacingOccurrences(of: "\n", with: " "))", advice: "企业资产管理软件,公司设备特征"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "JAMF 管理端", status: .pass, detail: "未安装 JAMF"))
        }

        let ard = SystemRunner.bash("pgrep -q ARDAgent && echo RUNNING || echo NONE", timeout: 5)
        if contains(ard, "RUNNING") {
            out.append(.init(category: "企业锁 / MDM", name: "远程管理代理", status: .warn,
                             detail: "ARDAgent(屏幕共享/远程桌面)正在运行", advice: "确认是否为原机主遗留配置"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "远程管理代理", status: .pass, detail: "未运行远程管理代理"))
        }

        let suspicious = SystemRunner.bash("ls /Library/LaunchDaemons 2>/dev/null | grep -iE 'bypass|mdm|activation|unlock'", timeout: 5)
        if !suspicious.isEmpty {
            out.append(.init(category: "企业锁 / MDM", name: "可疑启动守护", status: .fail,
                             detail: "发现可疑 LaunchDaemons:\(suspicious.replacingOccurrences(of: "\n", with: " "))",
                             advice: "存在绕过/解锁类守护进程,需高度警惕"))
        } else {
            out.append(.init(category: "企业锁 / MDM", name: "可疑启动守护", status: .pass, detail: "未发现可疑 LaunchDaemons"))
        }
        return out
    }

    // MARK: - 3. 固件与启动安全
    private func firmwareSecurity() -> [CheckItem] {
        var out: [CheckItem] = []

        if isAppleSilicon {
            out.append(.init(category: "固件与启动安全", name: "芯片架构", status: .pass, detail: "Apple Silicon (arm64)"))
        } else {
            out.append(.init(category: "固件与启动安全", name: "芯片架构", status: .info, detail: "Intel (x86_64)"))
        }

        let firmware = extract(spAll, #"System Firmware Version:\s*(.+)"#) ?? "未读取到"
        out.append(.init(category: "固件与启动安全", name: "系统固件版本", status: .info, detail: firmware))

        if isAppleSilicon {
            let secureBoot = SystemRunner.bash("nvram -p 2>/dev/null | grep -iE 'SecureBootModel|boot-model'", timeout: 5)
            let ioregSB = SystemRunner.bash("ioreg -l 2>/dev/null | grep -iE 'SecureBoot|secure-boot' | head -2", timeout: 8)
            if !secureBoot.isEmpty {
                out.append(.init(category: "固件与启动安全", name: "安全启动 (Secure Boot)", status: .pass,
                                 detail: "已配置 Secure Boot"))
            } else if !ioregSB.isEmpty {
                out.append(.init(category: "固件与启动安全", name: "安全启动 (Secure Boot)", status: .pass,
                                 detail: ioregSB.trimmingCharacters(in: .whitespacesAndNewlines)))
            } else {
                // SecureBootModel 是受保护 NVRAM 变量,普通用户读不到,属正常权限限制,不计为警告
                out.append(.init(category: "固件与启动安全", name: "安全启动 (Secure Boot)", status: .info,
                                 detail: "SecureBootModel 为受保护 NVRAM 变量,普通用户无法读取(非异常)",
                                 advice: "如需确认安全启动级别:系统设置 → 通用 → 关于本机 → 系统报告"))
            }
            let ibridge = extract(spAll, #"Model Name:\s*(.+)"#)
            out.append(.init(category: "固件与启动安全", name: "安全芯片", status: .pass,
                             detail: "Apple Silicon 内置 Secure Enclave"))
            _ = ibridge
        } else {
            // Apple T2 芯片检测:ioreg 里精确查找 T2/iBridge 节点(而非 spAll 全文 contains "T2",避免任何型号字符串里出现 "T2" 字样导致的误报)
            // 同时检查 system_profiler SPHardwareDataType 的 Secure Enclave/Chip 字段,只有真正有 T2 的机器才同时出现
            let t2Ioreg = !SystemRunner.bash("ioreg -l 2>/dev/null | grep -iE 'AppleT2Controller|AppleT2IO|AppleANS2' | head -1", timeout: 5).isEmpty
            let t2Sec = contains(spAll, "Secure Enclave") && contains(spAll, "T2")
            let t2 = t2Ioreg || t2Sec
            out.append(.init(category: "固件与启动安全", name: "安全芯片", status: t2 ? .pass : .info,
                             detail: t2 ? "检测到 Apple T2 芯片" : "未检测到 T2 芯片(2018 前 Intel Mac / M1 前 Apple Silicon 之前的机型属正常)"))
            let fwPass = SystemRunner.bash("firmwarepasswd -check 2>/dev/null", timeout: 5)
            if contains(fwPass, "Yes") {
                out.append(.init(category: "固件与启动安全", name: "固件密码", status: .fail,
                                 detail: "固件密码已设置", advice: "固件密码常见于企业设备,需卖家当场解锁"))
            } else {
                out.append(.init(category: "固件与启动安全", name: "固件密码", status: .pass, detail: "未设置固件密码"))
            }
        }
        return out
    }

    // MARK: - 4. 安全态势
    private func securityPosture() -> [CheckItem] {
        var out: [CheckItem] = []

        let sip = SystemRunner.bash("csrutil status 2>/dev/null", timeout: 6)
        if contains(sip, "enabled") && !contains(sip, "disabled") {
            out.append(.init(category: "安全态势", name: "SIP 系统完整性保护", status: .pass, detail: "SIP 已启用"))
        } else {
            out.append(.init(category: "安全态势", name: "SIP 系统完整性保护", status: .fail,
                             detail: sip.trimmingCharacters(in: .whitespacesAndNewlines),
                             advice: "SIP 被关闭说明系统可能被修改过(越狱/降级),需高度警惕"))
        }

        let fv = SystemRunner.bash("fdesetup status 2>/dev/null", timeout: 6)
        if contains(fv, "On") {
            out.append(.init(category: "安全态势", name: "FileVault 磁盘加密", status: .pass, detail: "FileVault 已开启"))
        } else {
            out.append(.init(category: "安全态势", name: "FileVault 磁盘加密", status: .info,
                             detail: "FileVault 未开启", advice: "非硬件问题,建议交易后开启以保护数据"))
        }

        let gk = SystemRunner.bash("spctl --status 2>/dev/null", timeout: 6)
        // 注意:macOS 12 用 "assessments enabled/disabled",macOS 13+ 用 "enabled/disabled",用含 "enabled" + 不含 "disabled" 兼容
        if contains(gk, "enabled") && !contains(gk, "disabled") {
            out.append(.init(category: "安全态势", name: "Gatekeeper", status: .pass, detail: "Gatekeeper 已启用"))
        } else {
            out.append(.init(category: "安全态势", name: "Gatekeeper", status: .warn,
                             detail: "Gatekeeper 已关闭", advice: "常被用于安装非签名软件,建议恢复默认"))
        }

        // XProtect：macOS 内置反恶意软件网关（自动更新，无需用户配置）
        //   macOS 13 及以下：/System/Library/CoreServices/XProtect.app
        //   macOS 14+        ：/Library/Apple/System/Library/CoreServices/XProtect.app
        //   规则 plist/yara  ：/Library/Apple/System/Library/CoreServices/XProtect.bundle/...
        //   注：macOS 11/12 上 defaults read /System/... 因 rootless 可能返回空,用 plutil -extract 兜底
        let xpPaths = [
            "/Library/Apple/System/Library/CoreServices/XProtect.app/Contents/Info.plist",
            "/System/Library/CoreServices/XProtect.app/Contents/Info.plist"
        ]
        var xpVer = ""
        for p in xpPaths {
            // 优先用 defaults;失败时改用 plutil -extract（直接读 plist XML,不受 rootless 影响）
            xpVer = SystemRunner.bash("defaults read \(p) CFBundleShortVersionString 2>/dev/null", timeout: 5)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if xpVer.isEmpty {
                xpVer = SystemRunner.bash("plutil -extract CFBundleShortVersionString raw \(p) 2>/dev/null", timeout: 5)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if !xpVer.isEmpty { break }
        }
        // 规则 plist 最后更新时间（Apple 每次更新恶意软件特征码就 mtime +1）
        // 兼容新老路径
        let xpBundlePaths = [
            "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Resources/XProtect.plist",
            "/System/Library/CoreServices/XProtect.bundle/Contents/Resources/XProtect.plist"
        ]
        var xpPlistMtime = ""
        for bp in xpBundlePaths {
            xpPlistMtime = SystemRunner.bash("stat -f '%Sm' \(bp) 2>/dev/null | xargs -I{} date -j -f '%Y-%m-%d %H:%M:%S' '{}' '+%Y-%m-%d' 2>/dev/null", timeout: 5)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !xpPlistMtime.isEmpty { break }
        }
        var yaraSize = ""
        let yaraPaths = [
            "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Resources/XProtect.yara",
            "/System/Library/CoreServices/XProtect.bundle/Contents/Resources/XProtect.yara"
        ]
        for yp in yaraPaths {
            yaraSize = SystemRunner.bash("stat -f '%z' \(yp) 2>/dev/null", timeout: 5)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !yaraSize.isEmpty { break }
        }

        if !xpVer.isEmpty {
            var detail = "XProtect 规则版本 \(xpVer)"
            if !xpPlistMtime.isEmpty { detail += " · 规则更新于 \(xpPlistMtime)" }
            if let kb = Int(yaraSize), kb > 0 { detail += " · yara \(kb/1024)KB" }
            out.append(.init(category: "安全态势", name: "XProtect 恶意软件防护", status: .pass, detail: detail))
        } else {
            out.append(.init(category: "安全态势", name: "XProtect 恶意软件防护", status: .warn,
                             detail: "未读取到 XProtect 版本",
                             advice: "常见于 SIP 关闭 / 旧版 macOS / 路径异常；正常 macOS 应为规则版本号(数字)"))
        }

        let fw = SystemRunner.bash("/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate 2>/dev/null", timeout: 5)
        if contains(fw, "enabled") {
            out.append(.init(category: "安全态势", name: "应用防火墙", status: .pass, detail: "防火墙已开启"))
        } else {
            out.append(.init(category: "安全态势", name: "应用防火墙", status: .info, detail: "防火墙未开启"))
        }

        let jailbreak = SystemRunner.bash("ls /usr/lib/libhook.dylib /usr/lib/substrate.dylib 2>/dev/null", timeout: 5)
        if !jailbreak.isEmpty {
            out.append(.init(category: "安全态势", name: "越狱指示", status: .fail,
                             detail: "发现越狱组件:\(jailbreak.replacingOccurrences(of: "\n", with: " "))",
                             advice: "系统已被越狱/篡改,风险极高"))
        } else {
            out.append(.init(category: "安全态势", name: "越狱指示", status: .pass, detail: "未发现越狱组件"))
        }

        let sandbox = SystemRunner.bash("test -d /System/Library/Sandbox/Profiles && echo OK || echo MISSING", timeout: 5)
        out.append(.init(category: "安全态势", name: "沙箱配置", status: contains(sandbox, "OK") ? .pass : .fail,
                         detail: contains(sandbox, "OK") ? "沙箱配置完整" : "沙箱目录缺失或异常"))
        return out
    }

    // MARK: - 5. 电池健康

    /// 读取 ioreg AppleSmartBattery 主电池节点的指定键值(Int)
    /// 1.26 重构:统一 Intel / Apple Silicon 芯片差异 + 防蓝牙外设干扰
    ///  - Intel 主电池节点名为 "InternalBattery",键为 CycleCount / MaxCapacity / DesignCapacity
    ///  - Apple Silicon 部分机型无 "InternalBattery" 节点,键为 AppleRawCycleCount / AppleRawMaxCapacity / AppleRawDesignCapacity
    ///  - 策略:先定位 InternalBattery 主电池节点(避免蓝牙外设 AppleSmartBattery 节点干扰),
    ///          定位失败再退回全文首条匹配(M 芯片兜底;AppleRaw* 键外设通常没有,天然避开干扰)
    ///  - keys 按序匹配第一个命中的键(如 ["AppleRawCycleCount", "CycleCount"] 先试 M 键再试 Intel 键)
    private func batteryIoregInt(_ keys: [String]) -> Int? {
        // 1.27 修复:直接解析 ioreg AppleSmartBattery 子树,按节点顺序匹配,不再依赖 InternalBattery 字符串(M 芯片无此节点)。
        // 兼容 "Key" = value 与 Key = value 两种输出格式;主电池节点通常第一个出现,天然避开蓝牙外设节点干扰。
        let raw = SystemRunner.bash("ioreg -rd1 -c AppleSmartBattery 2>/dev/null", timeout: 5)
        let nodes = raw.components(separatedBy: "+-o AppleSmartBattery")
        for node in nodes.dropFirst() {
            for key in keys {
                let patterns = [
                    #""\#(key)"\s*=\s*(\d+)"#,
                    #"\#(key)\s*=\s*(\d+)"#
                ]
                for pat in patterns {
                    if let v = extract(node, pat), let i = Int(v), i >= 0 { return i }
                }
            }
        }
        return nil
    }

    private func batteryHealth() -> [CheckItem] {
        var out: [CheckItem] = []
        let hasBattery = contains(spAll, "Battery Information")

        if !hasBattery {
            out.append(.init(category: "电池", name: "电池检测", status: .info, detail: "未检测到电池(台式机/无电池设备)"))
            return out
        }

        // 循环次数:system_profiler(英文 Cycle Count / 中文 循环次数)优先;
        // Apple Silicon 部分 macOS 版本 system_profiler 无此字段,改用 ioreg AppleRawCycleCount / CycleCount 兜底
        let cycles = extract(spAll, #"Cycle Count:\s*(\d+)"#)
            ?? extract(spAll, #"循环次数[^\n]*?(\d+)"#)
            ?? batteryIoregInt(["AppleRawCycleCount", "CycleCount"]).map(String.init)
        if let cStr = cycles, let c = Int(cStr) {
            let (status, advice): (CheckStatus, String?) = {
                if c < 300 { return (.pass, nil) }
                if c < 700 { return (.pass, "循环 \(c) 次,电池状态良好") }
                if c < 1000 { return (.warn, "循环 \(c) 次,电池已老化,建议关注") }
                return (.warn, "循环 \(c) 次,电池衰减明显,建议考虑更换成本")
            }()
            out.append(.init(category: "电池", name: "循环次数", status: status, detail: "\(c) 次", advice: advice))
        } else {
            out.append(.init(category: "电池", name: "循环次数", status: .unknown, detail: "未能读取"))
        }

        // 电池状况:英文 Condition / 中文 电池状况、电池状态 双正则兼容
        let condition = extract(spAll, #"Condition:\s*([A-Za-z]+)"#)
            ?? extract(spAll, #"电池状况[^\n]*?([\u4e00-\u9fa5]+)"#)
            ?? extract(spAll, #"电池状态[^\n]*?([\u4e00-\u9fa5]+)"#)
        if let cond = condition {
            if cond.caseInsensitiveCompare("Normal") == .orderedSame || cond.contains("正常") {
                out.append(.init(category: "电池", name: "电池状态", status: .pass, detail: cond))
            } else {
                out.append(.init(category: "电池", name: "电池状态", status: .fail,
                                 detail: cond, advice: "电池状态异常,可能存在硬件问题"))
            }
        } else {
            out.append(.init(category: "电池", name: "电池状态", status: .unknown, detail: "未能读取"))
        }

        // 电池健康度:
        //  1) 优先直接读取系统信息里已有的健康度百分比(英文 macOS: "Maximum Capacity: 98%";中文: "最大容量: 98%")
        //  2) 读不到则查内置完整参数库(MacSpecs.json, Model Identifier -> 设计容量 mAh)
        //  3) 参数库无 mAh 则用旧容量表(batteryDesignCapacityMap)
        //  4) 仍读不到则用 ioreg 的 AppleRawDesignCapacity / DesignCapacity 兜底
        //  健康度 = AppleRawMaxCapacity(当前实际最大可充容量) / 设计容量 × 100
        let healthPct = extract(spAll, #"Maximum Capacity:\s*(\d+)\s*%"#)
            ?? extract(spAll, #"最大容量[^\n]*?(\d+)\s*%"#)
        if let hStr = healthPct, let h = Int(hStr), h > 0, h <= 100 {
            let status: CheckStatus = h >= 80 ? .pass : .warn
            out.append(.init(category: "电池", name: "电池健康度", status: status,
                             detail: "\(h)% (系统信息直接读取)",
                             advice: h < 80 ? "健康度低于 80%,电池衰减明显,建议考虑更换" : nil))
        } else if let spec = specsDB.lookup(identifier: modelID), let designCapacity = spec.battery_mah, designCapacity > 0 {
            // 用完整参数库的精确设计容量
            let curRaw = batteryIoregInt(["AppleRawMaxCapacity", "MaxCapacity"]).map(String.init) ?? ""
            if let c = Int(curRaw), c > 0 {
                let health = Int((Double(c) / Double(designCapacity) * 100).rounded())
                let status: CheckStatus = health >= 80 ? .pass : .warn
                out.append(.init(category: "电池", name: "电池健康度", status: status,
                                 detail: "\(health)% (当前 \(c) mAh / 出厂设计 \(designCapacity) mAh,型号:\(modelID))",
                                 advice: health < 80 ? "健康度低于 80%,电池衰减明显,建议考虑更换" : nil))
            } else {
                out.append(.init(category: "电池", name: "电池健康度", status: .unknown,
                                 detail: "未能读取当前容量(型号:\(modelID),设计容量:\(designCapacity) mAh)"))
            }
        } else if let designCapacity = Self.batteryDesignCapacityMap[modelID] {
            // 用 Model Identifier 查表得到设计容量，再与当前实际容量对比
            let curRaw = batteryIoregInt(["AppleRawMaxCapacity", "MaxCapacity"]).map(String.init) ?? ""
            if let c = Int(curRaw), c > 0 {
                let health = Int((Double(c) / Double(designCapacity) * 100).rounded())
                let status: CheckStatus = health >= 80 ? .pass : .warn
                out.append(.init(category: "电池", name: "电池健康度", status: status,
                                 detail: "\(health)% (当前 \(c) mAh / 出厂设计 \(designCapacity) mAh,型号:\(modelID))",
                                 advice: health < 80 ? "健康度低于 80%,电池衰减明显,建议考虑更换" : nil))
            } else {
                out.append(.init(category: "电池", name: "电池健康度", status: .unknown,
                                 detail: "未能读取当前容量(型号:\(modelID),设计容量:\(designCapacity) mAh)"))
            }
        } else {
            // 兜底：用 ioreg 的 AppleRawDesignCapacity / DesignCapacity
            let curRaw = batteryIoregInt(["AppleRawMaxCapacity", "MaxCapacity"]).map(String.init) ?? ""
            let desRaw = batteryIoregInt(["AppleRawDesignCapacity", "DesignCapacity"]).map(String.init) ?? ""
            if let c = Int(curRaw), let d = Int(desRaw), d > 0 {
                let health = Int((Double(c) / Double(d) * 100).rounded())
                let status: CheckStatus = health >= 80 ? .pass : .warn
                out.append(.init(category: "电池", name: "电池健康度", status: status,
                                 detail: "\(health)% (当前 \(c) mAh / 出厂设计 \(d) mAh,未匹配型号表)",
                                 advice: health < 80 ? "健康度低于 80%,电池衰减明显,建议考虑更换" : nil))
            } else {
                out.append(.init(category: "电池", name: "电池健康度", status: .unknown, detail: "未能读取容量数据"))
            }
        }

        let temp = extract(spAll, #"Temperature:\s*([\d.]+)"#)
            ?? extract(spAll, #"电池温度[^\n]*?([\d.]+)"#)
        if let t = temp {
            out.append(.init(category: "电池", name: "电池温度", status: .info, detail: "\(t) ℃"))
        }

        let mfg = SystemRunner.bash("ioreg -l | grep -i BatteryManufacturer | head -1", timeout: 5)
        if !mfg.isEmpty {
            let v = mfg.replacingOccurrences(of: "\n", with: "").trimmingCharacters(in: .whitespaces)
            out.append(.init(category: "电池", name: "电池制造商", status: .info, detail: v))
        }

        let battSerial = SystemRunner.bash("ioreg -l | grep -i BatterySerialNumber | head -1", timeout: 5)
        if !battSerial.isEmpty {
            let v = battSerial.replacingOccurrences(of: "\n", with: "").trimmingCharacters(in: .whitespaces)
            out.append(.init(category: "电池", name: "电池序列号", status: .info, detail: v))
        }
        return out
    }

    // MARK: - 6. CPU 与内存
    private func cpuMemory() -> [CheckItem] {
        var out: [CheckItem] = []

        let chip = extract(spAll, #"Chip:\s*(.+)"#) ?? extract(spAll, #"Processor Name:\s*(.+)"#)
        if let chip {
            out.append(.init(category: "CPU 与内存", name: "芯片 / 处理器", status: .pass, detail: chip))
        } else {
            out.append(.init(category: "CPU 与内存", name: "芯片 / 处理器", status: .unknown, detail: "未能读取"))
        }

        let cores = SystemRunner.bash("sysctl -n hw.ncpu 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        if !cores.isEmpty {
            out.append(.init(category: "CPU 与内存", name: "核心数", status: .info, detail: "\(cores) 核"))
        }

        let brand = SystemRunner.bash("sysctl -n machdep.cpu.brand_string 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        if !brand.isEmpty {
            out.append(.init(category: "CPU 与内存", name: "CPU 标识", status: .info, detail: brand))
        }

        let ram = extract(spAll, #"Memory:\s*(.+)"#)
        if let ram {
            out.append(.init(category: "CPU 与内存", name: "内存容量", status: .pass, detail: ram))
        } else {
            out.append(.init(category: "CPU 与内存", name: "内存容量", status: .unknown, detail: "未能读取"))
        }

        let memType = extract(spAll, #"Type:\s*(LPDDR\w*|DDR\w*)"#) ?? ""
        let memSpeed = extract(spAll, #"Speed:\s*([\w\s]+)"#) ?? ""
        if !memType.isEmpty || !memSpeed.isEmpty {
            out.append(.init(category: "CPU 与内存", name: "内存规格", status: .info,
                             detail: "\(memType) \(memSpeed)".trimmingCharacters(in: .whitespaces)))
        }
        return out
    }

    // MARK: - 7. 存储与磁盘
    private func storage() -> [CheckItem] {
        var out: [CheckItem] = []

        let diskInfo = SystemRunner.bash("diskutil info / 2>/dev/null", timeout: 6)
        let volume = extract(diskInfo, #"Volume Name:\s*(.+)"#)
        let diskSize = extract(diskInfo, #"Disk Size:\s*(.+?)(?:\s+\()"#) ?? extract(diskInfo, #"Disk Size:\s*(.+)"#)
        let smart = extract(diskInfo, #"SMART Status:\s*(\w+)"#)

        let df = SystemRunner.bash("df -h / 2>/dev/null | tail -1 | awk '{print $4, $5}'", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dfParts = df.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        let freeSpace = dfParts.first ?? "未知"
        let usedPct = dfParts.count > 1 ? dfParts[1].replacingOccurrences(of: "%", with: "") : ""

        out.append(.init(category: "存储", name: "启动磁盘", status: .info,
                         detail: "\(volume ?? "未知") · 总容量 \(diskSize ?? "未知") · 可用 \(freeSpace ?? "未知")"))

        if !usedPct.isEmpty, let pct = Int(usedPct) {
            out.append(.init(category: "存储", name: "磁盘使用率", status: pct > 90 ? .warn : .pass,
                             detail: "\(pct)%",
                             advice: pct > 90 ? "磁盘接近写满,交易后需清理" : nil))
        }

        if let s = smart {
            if s.caseInsensitiveCompare("Verified") == .orderedSame {
                out.append(.init(category: "存储", name: "SMART 健康状态", status: .pass, detail: s))
            } else if s.caseInsensitiveCompare("Not Supported") == .orderedSame || s.caseInsensitiveCompare("Unknown") == .orderedSame {
                out.append(.init(category: "存储", name: "SMART 健康状态", status: .info, detail: s))
            } else {
                out.append(.init(category: "存储", name: "SMART 健康状态", status: .fail,
                                 detail: s, advice: "硬盘健康异常,存在数据丢失风险"))
            }
        } else {
            out.append(.init(category: "存储", name: "SMART 健康状态", status: .unknown, detail: "未能读取"))
        }

        let snapshots = SystemRunner.bash("tmutil listlocalsnapshots / 2>/dev/null | wc -l", timeout: 6).trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = Int(snapshots), n > 20 {
            out.append(.init(category: "存储", name: "APFS 本地快照", status: .warn, detail: "\(n) 个快照,数量偏高"))
        } else if !snapshots.isEmpty {
            out.append(.init(category: "存储", name: "APFS 本地快照", status: .info, detail: "\(snapshots) 个"))
        }
        return out
    }

    // MARK: - 8. 显示与显卡
    private func display() -> [CheckItem] {
        var out: [CheckItem] = []

        let resolution = extract(spAll, #"Resolution:\s*(.+)"#)
        if let res = resolution {
            out.append(.init(category: "显示", name: "屏幕分辨率", status: .info, detail: res))
        }

        let retina = contains(spAll, "Retina")
        out.append(.init(category: "显示", name: "Retina 显示屏", status: retina ? .pass : .info,
                         detail: retina ? "是" : "未检测到 Retina(部分机型/外接屏属正常)"))

        let gpu = extract(spAll, #"Chipset Model:\s*(.+)"#)
        if let gpu {
            out.append(.init(category: "显示", name: "显卡", status: .info, detail: gpu))
        }

        out.append(.init(category: "显示", name: "坏点/漏光", status: .info,
                         detail: "需要人工确认", advice: "建议后续用纯色/灰阶画面检查坏点与漏光"))
        return out
    }

    // MARK: - 9. 摄像头与音频真实性
    private func cameraAudio() -> [CheckItem] {
        var out: [CheckItem] = []

        // 复用 collect() 已采集的 spAll,避免重复跑 system_profiler
        let cameraInfo = spAll
        let hasBattery = contains(spAll, "Battery Information")
        if cameraInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if hasBattery {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .fail,
                                 detail: "未检测到摄像头", advice: "笔记本机型无摄像头可能意味着硬件被拆换或故障"))
            } else {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .info,
                                 detail: "未检测到内置摄像头(台式机无摄像头属正常)", advice: "如有外接摄像头可另行确认"))
            }
        } else {
            // Camera 段落通常无 Manufacturer 字段,改用 Model ID + ioreg vendor ID 双重验证
            let cameraSection = section(of: cameraInfo, title: "Camera")
            let camSection = cameraSection.isEmpty ? cameraInfo : cameraSection
            let camModel = extract(camSection, #"Model ID:\s*(.+)"#)
            let camMfg = extract(camSection, #"Manufacturer:\s*(.+)"#)

            // ioreg 读取 AppleCameraInterface vendor ID（比 system_profiler 更可靠）
            // macOS 12 上节点可能是 AppleCameraInterface / Built-in iSight / IOUSBHostDevice 多形态
            let vid = SystemRunner.bash("ioreg -l 2>/dev/null | grep -iE 'AppleCameraInterface|Built-in iSight|Internal iSight' -A 15 | grep -i 'idVendor' | head -1", timeout: 5)
            // Apple 有多个 USB vendor ID: 0x05AC (主)、0x106B (辅助 hub/桥)、1452 (0x05AC 十进制)
            let isAppleVendor = !vid.isEmpty && (
                contains(vid, "1452") ||
                contains(vid, "0x05ac") || contains(vid, "0x05AC") ||
                contains(vid, "0x106b") || contains(vid, "0x106B")
            )
            let hasExternalVendor = !vid.isEmpty && !isAppleVendor

            if let model = camModel, isAppleVendor {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .pass,
                                 detail: "\(model) · Apple vendor ID 验证通过"))
            } else if let model = camModel, hasExternalVendor {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .fail,
                                 detail: "Model ID: \(model) · vendor ID 非 Apple",
                                 advice: "摄像头可能被更换"))
            } else if let model = camModel {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .info,
                                 detail: "Model ID: \(model) · 需人工确认",
                                 advice: "建议用 Photo Booth 打开摄像头确认画面"))
            } else if let m = camMfg, contains(m, "Apple") {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .pass,
                                 detail: "\(camModel ?? "内置摄像头") · 制造商 \(m)"))
            } else if let m = camMfg, !hasBattery {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .info,
                                 detail: "检测到 USB 外接摄像头:\(m)(\(camModel ?? ""))·台式机无内置摄像头属正常",
                                 advice: "如需验证外接摄像头功能,可用 Photo Booth 打开查看"))
            } else if let m = camMfg {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .fail,
                                 detail: "制造商:\(m)(应为 Apple Inc.)",
                                 advice: "非 Apple 摄像头,可能被更换过"))
            } else {
                out.append(.init(category: "摄像头与音频", name: "摄像头", status: .warn,
                                 detail: "未读取到摄像头型号或制造商",
                                 advice: "建议用 Photo Booth 人工确认画面"))
            }

            // vendor ID 单独展示(如有)
            if !vid.isEmpty {
                if isAppleVendor {
                    out.append(.init(category: "摄像头与音频", name: "摄像头厂商 ID", status: .pass,
                                     detail: vid.trimmingCharacters(in: .whitespaces) + " (Apple 0x05AC)"))
                } else if hasExternalVendor && !hasBattery {
                    out.append(.init(category: "摄像头与音频", name: "摄像头厂商 ID", status: .info,
                                     detail: vid.trimmingCharacters(in: .whitespaces) + "(外接摄像头)"))
                } else if hasExternalVendor {
                    out.append(.init(category: "摄像头与音频", name: "摄像头厂商 ID", status: .fail,
                                     detail: vid.trimmingCharacters(in: .whitespaces),
                                     advice: "厂商 ID 不是 Apple,摄像头可能被更换"))
                }
            }
        }

        // 解析 Audio 内建设备制造商(直接解析 spAll,避免 section() 截断 Devices: 子标题)
        let hasBuiltin = contains(spAll, "Transport: Built-in")
        let hasBatteryAudio = contains(spAll, "Battery Information")
        if hasBuiltin {
            if let builtinMfg = extractBuiltinAudioManufacturer(from: spAll) {
                if contains(builtinMfg, "Apple") {
                    out.append(.init(category: "摄像头与音频", name: "内建音频", status: .pass,
                                     detail: "\(builtinMfg) · 传输 Built-in"))
                } else {
                    out.append(.init(category: "摄像头与音频", name: "内建音频", status: .fail,
                                     detail: "制造商:\(builtinMfg)(应为 Apple Inc.)",
                                     advice: "非 Apple 音频设备,可能被更换"))
                }
            } else {
                out.append(.init(category: "摄像头与音频", name: "内建音频", status: .warn,
                                 detail: "检测到 Built-in 但未读取到制造商",
                                 advice: "建议用系统音频设置确认扬声器/麦克风"))
            }
        } else if hasBatteryAudio {
            out.append(.init(category: "摄像头与音频", name: "内建音频", status: .warn,
                             detail: "未检测到内建输出设备", advice: "扬声器可能损坏或被更换,需人工确认"))
        } else {
            out.append(.init(category: "摄像头与音频", name: "内建音频", status: .info,
                             detail: "未检测到内建扬声器(台式机无内置音箱属正常)", advice: "外接音响/耳机可另行确认"))
        }

        out.append(.init(category: "摄像头与音频", name: "扬声器/麦克风", status: .info,
                         detail: "需要人工确认", advice: "播放音频检查破音、单侧无声;录音回放确认麦克风"))
        return out
    }

    /// 从 system_profiler Audio 输出中提取 Transport 为 Built-in 的设备的 Manufacturer
    private func extractBuiltinAudioManufacturer(from text: String) -> String? {
        let lines = text.components(separatedBy: .newlines)
        var currentMfg: String?
        var currentTransport: String?

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            // 新设备块以 ":" 结尾且不是已知键值对行
            if trimmed.hasSuffix(":") && !trimmingKnownKeys(line) {
                currentMfg = nil
                currentTransport = nil
                continue
            }

            if let m = extract(line, #"Manufacturer:\s*(.+)"#) {
                currentMfg = m
            }
            if let t = extract(line, #"Transport:\s*(.+)"#) {
                currentTransport = t
            }

            if let mfg = currentMfg, let trans = currentTransport, trans.contains("Built-in") {
                return mfg
            }
        }
        return nil
    }

    private func trimmingKnownKeys(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("manufacturer") || lower.contains("transport") ||
               lower.contains("output channels") || lower.contains("input channels") ||
               lower.contains("current samplerate") || lower.contains("output source") ||
               lower.contains("input source") || lower.contains("default output device") ||
               lower.contains("default input device") || lower.contains("default system output device")
    }

    // MARK: - 10. 组件配对
    private func componentPairing() -> [CheckItem] {
        var out: [CheckItem] = []

        let board = boardID()
        if !board.isEmpty && serial.count >= 10 {
            out.append(.init(category: "组件配对", name: "主板与序列号关联", status: .pass,
                             detail: "主板 ID 与系统序列号均可读取"))
        } else {
            out.append(.init(category: "组件配对", name: "主板与序列号关联", status: .warn,
                             detail: "无法完整核对组件配对", advice: "主板/序列号不匹配时需警惕组装机"))
        }

        // 显示屏序列号:仅 Apple 内建屏(笔记本/一体机)存在;ioreg 值可能是十进制或 0x 十六进制
        // 来源1:ioreg(支持 hex + dec)
        var dispSerial = SystemRunner.bash(#"ioreg -l 2>/dev/null | grep -i '"DisplaySerialNumber"' | head -1 | sed -n 's/.*=\s*\(0x[0-9a-fA-F][0-9a-fA-F]*\|[0-9][0-9]*\).*/\1/p'"#, timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // 来源2:system_profiler SPDisplaysDataType(人读格式,Apple 内置屏有时在此)
        if dispSerial.isEmpty || dispSerial == "0" {
            let spSerial = SystemRunner.bash("system_profiler SPDisplaysDataType 2>/dev/null | grep -i 'Display Serial' | head -1 | awk -F: '{print $2}' | xargs", timeout: 8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !spSerial.isEmpty { dispSerial = spSerial }
        }
        if !dispSerial.isEmpty && dispSerial != "0" {
            out.append(.init(category: "组件配对", name: "显示屏序列号", status: .info,
                             detail: dispSerial))
        } else {
            out.append(.init(category: "组件配对", name: "显示屏序列号", status: .info,
                             detail: "未提取到(外接显示器/部分机型无此字段属正常)"))
        }
        return out
    }

    // MARK: - 11. 网络
    private func network() -> [CheckItem] {
        var out: [CheckItem] = []

        let mac = SystemRunner.bash("ifconfig en0 2>/dev/null | grep ether | awk '{print $2}'", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !mac.isEmpty {
            out.append(.init(category: "网络", name: "en0 MAC 地址", status: .pass, detail: mac))
        } else {
            out.append(.init(category: "网络", name: "en0 MAC 地址", status: .warn, detail: "未能读取(可能是台式机/有线环境)"))
        }

        // Wi-Fi：动态找 Wi-Fi 接口（Mac mini 是 en1、笔记本是 en0），networksetup 秒级
        let wifiIface = SystemRunner.bash("networksetup -listallhardwareports 2>/dev/null | awk '/Wi-Fi/{getline; print $2}'", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !wifiIface.isEmpty {
            let ssid = SystemRunner.bash("networksetup -getairportnetwork \(wifiIface) 2>/dev/null", timeout: 5)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if ssid.contains("Current Wi-Fi Network:") {
                let name = ssid.replacingOccurrences(of: "Current Wi-Fi Network:", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                // 已连上 Wi-Fi:显示 SSID 名(用户明确要求"如果链接请显示连接的名字")
                out.append(.init(category: "网络", name: "当前 Wi-Fi", status: .pass, detail: name))
            } else if ssid.contains("not associated") || ssid.contains("is not a Wi-Fi") || ssid.isEmpty {
                // 兼容 macOS 12: "You are not associated with an AirPort network." 或 "en0 is not a Wi-Fi interface." 或空
                out.append(.init(category: "网络", name: "当前 Wi-Fi", status: .info,
                                 detail: "接口 \(wifiIface) 存在,但当前未连接 Wi-Fi 网络"))
            } else {
                // 其他异常输出(如 macOS 12 上某些接口被禁用)
                out.append(.init(category: "网络", name: "当前 Wi-Fi", status: .info,
                                 detail: "接口 \(wifiIface): \(ssid)"))
            }
        } else {
            out.append(.init(category: "网络", name: "当前 Wi-Fi", status: .info, detail: "未检测到 Wi-Fi 硬件"))
        }

        // 蓝牙：mini 级别无 LMP Version，改读 Chipset + Firmware Version
        //   限定在 Bluetooth 段内提取，避免全文匹配到"系统固件 mBoot-..."等无关 Firmware Version
        let btSection = section(of: spAll, title: "Bluetooth")
        let btChip = extract(btSection, #"Chipset:\s*(.+)"#)
        let btFw = extract(btSection, #"Firmware Version:\s*([^\n]+)"#)
        if let chip = btChip {
            let fw = btFw ?? "未知"
            out.append(.init(category: "网络", name: "蓝牙", status: .info, detail: "\(chip) · 固件 \(fw)"))
        } else {
            // 备用：单独跑完整 SPBluetoothDataType（不限 detailLevel,宽 grep 找任何可用字段）
            let btAll = SystemRunner.bash("system_profiler SPBluetoothDataType 2>/dev/null | grep -iE 'Chipset|LMP Version|Bluetooth Low Energy|Bluetooth Power|HCI Version' | head -5", timeout: 20)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !btAll.isEmpty {
                out.append(.init(category: "网络", name: "蓝牙", status: .info, detail: btAll.replacingOccurrences(of: "\n", with: " · ")))
            } else {
                out.append(.init(category: "网络", name: "蓝牙", status: .info, detail: "未读取到蓝牙信息"))
            }
        }
        return out
    }

    // MARK: - 12. 系统信息
    private func osInfo() -> [CheckItem] {
        var out: [CheckItem] = []

        let ver = SystemRunner.bash("sw_vers -productVersion", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        let build = SystemRunner.bash("sw_vers -buildVersion", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        if !ver.isEmpty {
            out.append(.init(category: "系统信息", name: "macOS 版本", status: .pass, detail: "\(ver) (Build \(build))"))
        }

        if processIsRosetta {
            out.append(.init(category: "系统信息", name: "运行模式", status: .info,
                             detail: "App 正以 Rosetta (x86_64) 模式运行,已按真实硬件(Apple Silicon)判定",
                             advice: "不影响检测结果;如需原生运行可在 App 信息处取消勾选「使用 Rosetta 打开」"))
        }

        let kernel = SystemRunner.bash("uname -r", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        if !kernel.isEmpty {
            out.append(.init(category: "系统信息", name: "Darwin 内核", status: .info, detail: kernel))
        }

        let uptime = SystemRunner.bash("uptime | sed 's/.*up //; s/,[[:space:]]*[0-9]* user.*//'", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !uptime.isEmpty {
            out.append(.init(category: "系统信息", name: "运行时间", status: .info, detail: uptime))
        }

        let lastBoot = SystemRunner.bash("sysctl -n kern.boottime | awk '{print $4}' | tr -d ','", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let secs = Double(lastBoot) {
            let date = Date(timeIntervalSince1970: secs)
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
            out.append(.init(category: "系统信息", name: "上次启动", status: .info, detail: fmt.string(from: date)))
        }
        return out
    }

    // MARK: - 13. 用户账户与命名
    private func userAccounts() -> [CheckItem] {
        var out: [CheckItem] = []

        let user = SystemRunner.bash("whoami", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        if !user.isEmpty {
            out.append(.init(category: "用户账户", name: "当前用户", status: .info, detail: user))
        }

        let userCount = SystemRunner.bash("dscl . list /Users UniqueID 2>/dev/null | awk '$2 > 500 {print $1}' | wc -l", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !userCount.isEmpty {
            out.append(.init(category: "用户账户", name: "本地账户数", status: .info, detail: "\(userCount) 个 (UID > 500)"))
        }

        let admins = SystemRunner.bash("dscl . read /groups/admin 2>/dev/null | grep GroupMembership | sed 's/GroupMembership: //'", timeout: 5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !admins.isEmpty {
            out.append(.init(category: "用户账户", name: "管理员账户", status: .info, detail: admins))
        }

        let cn = SystemRunner.bash("scutil --get ComputerName 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        let hn = SystemRunner.bash("scutil --get HostName 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        let lhn = SystemRunner.bash("scutil --get LocalHostName 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        if !cn.isEmpty {
            if !hn.isEmpty && cn != hn {
                out.append(.init(category: "用户账户", name: "计算机命名", status: .warn,
                                 detail: "ComputerName=\(cn) HostName=\(hn) 不一致"))
            } else {
                out.append(.init(category: "用户账户", name: "计算机命名", status: .pass, detail: cn))
            }
            _ = lhn
        }
        return out
    }

    // MARK: - 14. 激活锁与账户
    private func activationLock() -> [CheckItem] {
        var out: [CheckItem] = []

        // 来源1：spAll（SPHardwareDataType）
        var lock = extract(spAll, #"Activation Lock Status:\s*(\w+)"#)
        // 来源2：备用——直接跑一次 SPHardwareDataType grep（collect 超时/被污染时兜底）
        if lock == nil {
            let alt = SystemRunner.bash("system_profiler SPHardwareDataType 2>/dev/null | grep -i 'Activation Lock Status' | awk -F: '{print $2}' | tr -d ' '", timeout: 25)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !alt.isEmpty { lock = alt }
        }

        // 判断该机器是否支持激活锁（仅 Apple Silicon 或带 T2 芯片的 Intel Mac 支持）
        // Intel Mac 无 T2 芯片时 system_profiler 不会输出 Activation Lock Status 字段,属正常
        let isAppleSiliconMachine = !isAppleSilicon ? false : true   // 复用 collect() 算好的
        let hasT2 = !SystemRunner.bash("ioreg -l 2>/dev/null | grep -i 'BridgeOS' | head -1", timeout: 5).isEmpty
        let supportsActivationLock = isAppleSiliconMachine || hasT2

        if let l = lock {
            let normalized = l.caseInsensitiveCompare("Disabled") == .orderedSame
                || l.caseInsensitiveCompare("Off") == .orderedSame
                || l.caseInsensitiveCompare("No") == .orderedSame
            if normalized {
                out.append(.init(category: "激活锁", name: "激活锁 (查找我的 Mac)", status: .pass,
                                 detail: "已关闭 (\(l))", advice: "确认 iCloud 退出登录、查找关闭"))
            } else {
                out.append(.init(category: "激活锁", name: "激活锁 (查找我的 Mac)", status: .fail,
                                 detail: "状态:\(l)", advice: "激活锁未关闭,设备可能无法使用,务必当场关闭"))
            }
        } else if !supportsActivationLock {
            // Intel Mac 无 T2,本来就没有这个字段
            out.append(.init(category: "激活锁", name: "激活锁 (查找我的 Mac)", status: .info,
                             detail: "该机器为 Intel Mac(无 T2 芯片),本机无激活锁机制",
                             advice: "请用序列号 \(serial.isEmpty ? "(读取失败)" : serial) 到 checkcoverage.apple.com 查询保修与激活状态"))
        } else {
            out.append(.init(category: "激活锁", name: "激活锁 (查找我的 Mac)", status: .unknown,
                             detail: "未能从本机读取",
                             advice: "请用序列号 \(serial.isEmpty ? "(读取失败)" : serial) 到 Apple 官网 / 检查「查找我的 Mac」是否已退出"))
        }

        let icloud = SystemRunner.bash("defaults read MobileMeAccounts 2>/dev/null | grep -c AccountID", timeout: 5)
        if let n = Int(icloud.trimmingCharacters(in: .whitespacesAndNewlines)), n > 0 {
            out.append(.init(category: "激活锁", name: "iCloud 登录状态", status: .warn,
                             detail: "检测到 iCloud 账户已登录",
                             advice: "交易前必须让卖家在「系统设置 → 用户」中退出 Apple ID"))
        } else {
            out.append(.init(category: "激活锁", name: "iCloud 登录状态", status: .info,
                             detail: "未检测到 iCloud 登录(或读取受限)"))
        }

        out.append(.init(category: "激活锁", name: "保修状态", status: .info,
                         detail: "需要在线查询", advice: "用序列号 \(serial.isEmpty ? "(读取失败)" : serial) 到 checkcoverage.apple.com 查询保修与激活状态"))
        return out
    }

    // MARK: - 15. 日志取证(并行化,单批最长 12s)
    private func logs() -> [CheckItem] {
        var out: [CheckItem] = []

        let group = DispatchGroup()
        var results = ["", "", ""]
        let lock = NSLock()
        let scripts: [(Int, String)] = [
            (0, "log show --predicate 'eventMessage CONTAINS \"camera\" OR eventMessage CONTAINS \"AppleCamera\"' --last 24h 2>/dev/null | grep -ic 'error\\|fail'"),
            (1, "log show --predicate 'eventMessage CONTAINS \"audio\" OR eventMessage CONTAINS \"AppleHDA\"' --last 24h 2>/dev/null | grep -ic 'error\\|fail'"),
            (2, "log show --last 7d 2>/dev/null | grep -ci 'panic\\|Previous shutdown cause'"),
        ]
        for (idx, script) in scripts {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let out = SystemRunner.bash(script, timeout: 12)
                lock.lock()
                results[idx] = out
                lock.unlock()
                group.leave()
            }
        }
        group.wait()

        let camErr = results[0].trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = Int(camErr), n > 0 {
            out.append(.init(category: "日志取证", name: "摄像头错误日志 (24h)", status: .warn,
                             detail: "\(n) 条", advice: "摄像头相关报错较多,需人工确认摄像头功能"))
        } else {
            out.append(.init(category: "日志取证", name: "摄像头错误日志 (24h)", status: .pass, detail: "无明显报错"))
        }

        let audErr = results[1].trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = Int(audErr), n > 0 {
            out.append(.init(category: "日志取证", name: "音频错误日志 (24h)", status: .warn,
                             detail: "\(n) 条", advice: "音频相关报错较多,需人工确认扬声器/麦克风"))
        } else {
            out.append(.init(category: "日志取证", name: "音频错误日志 (24h)", status: .pass, detail: "无明显报错"))
        }

        let panic = results[2].trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = Int(panic), n > 0 {
            out.append(.init(category: "日志取证", name: "内核崩溃记录 (7d)", status: .warn,
                             detail: "\(n) 条", advice: "存在 panic 记录,可能暗示主板/内存/系统问题,需重点排查"))
        } else {
            out.append(.init(category: "日志取证", name: "内核崩溃记录 (7d)", status: .pass, detail: "无明显 panic 记录"))
        }
        return out
    }

    // MARK: - 16. 备份
    private func backup() -> [CheckItem] {
        var out: [CheckItem] = []
        let dest = SystemRunner.bash("tmutil destinationinfo 2>/dev/null | grep '^Name' | awk -F': ' '{print $2}'", timeout: 6)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !dest.isEmpty {
            let latest = SystemRunner.bash("tmutil latestbackup 2>/dev/null | awk -F'/' '{print $NF}'", timeout: 6)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            out.append(.init(category: "备份", name: "Time Machine", status: .info,
                             detail: "目的地:\(dest) · 最近备份:\(latest.isEmpty ? "从未" : latest)"))
        } else {
            out.append(.init(category: "备份", name: "Time Machine", status: .info, detail: "未配置 Time Machine"))
        }
        return out
    }

    // MARK: - 人工检查清单
    private func manualChecks() -> [ManualCheck] {
        var list: [ManualCheck] = []
        list.append(.init(category: "物理检查", text: "检查底部螺丝是否滑丝或类型不符(被拆过迹象)"))
        list.append(.init(category: "物理检查", text: "检查屏幕与机身缝隙是否均匀、有无开盖痕迹"))
        list.append(.init(category: "物理检查", text: "检查屏幕边缘有无胶水残留、铰链是否松垮"))
        list.append(.init(category: "物理检查", text: "检查扬声器网孔/接口有无灰尘异物或损伤"))
        list.append(.init(category: "行为测试", text: "打开 Photo Booth 检查摄像头画面清晰度与自动曝光"))
        list.append(.init(category: "行为测试", text: "用语音备忘录录音回放,确认麦克风与立体声"))
        list.append(.init(category: "行为测试", text: "播放音乐到 75% 音量,听有无破音或单侧无声"))
        list.append(.init(category: "行为测试", text: "切换「原彩显示」,确认屏幕色温变化"))
        list.append(.init(category: "行为测试", text: "测试键盘背光是否均匀点亮"))
        list.append(.init(category: "行为测试", text: "测试触控板各区域点击与多指手势"))
        list.append(.init(category: "深度检测", text: "重启按住 D 键运行 Apple Diagnostics,记录参考码"))
        list.append(.init(category: "深度检测", text: "用序列号在 Apple 官网查询保修与配置是否一致"))
        list.append(.init(category: "深度检测", text: "要求卖家当场退出 Apple ID 与「查找我的 Mac」"))
        return list
    }

    // MARK: - 汇总
    func runAll() -> InspectionResult {
        let result = InspectionResult()
        var all: [CheckItem] = []
        all.append(contentsOf: hardwareIdentity())
        all.append(contentsOf: enterpriseLocks())
        all.append(contentsOf: firmwareSecurity())
        all.append(contentsOf: securityPosture())
        all.append(contentsOf: batteryHealth())
        all.append(contentsOf: cpuMemory())
        all.append(contentsOf: storage())
        all.append(contentsOf: display())
        all.append(contentsOf: cameraAudio())
        all.append(contentsOf: componentPairing())
        all.append(contentsOf: network())
        all.append(contentsOf: osInfo())
        all.append(contentsOf: userAccounts())
        all.append(contentsOf: activationLock())
        all.append(contentsOf: logs())
        all.append(contentsOf: backup())
        result.items = all
        result.manualChecks = manualChecks()
        result.crossValidations = crossValidate()

        // 设备摘要(优先从 spAll 提取,失败时用 sysctl 降级)
        let chip = extract(spAll, #"Chip:\s*(.+)"#) ?? extract(spAll, #"Processor Name:\s*(.+)"#)
            ?? SystemRunner.bash("sysctl -n machdep.cpu.brand_string 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
            ?? "未知"
        let ramFromSP = extract(spAll, #"Memory:\s*(.+)"#)
        let ram: String = {
            if let r = ramFromSP, !r.isEmpty { return r }
            // 降级:hw.memsize 字节转 GB
            let bytes = SystemRunner.bash("sysctl -n hw.memsize 2>/dev/null", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
            if let b = Int64(bytes), b > 0 {
                let gb = Double(b) / 1024.0 / 1024.0 / 1024.0
                if gb >= 1 { return String(format: "%.0f GB", gb.rounded()) }
            }
            return "未知"
        }()
        // 型号名称优先 spAll,失败时降级用 sysctl hw.model(如 "Macmini9,1")
        let modelName = extract(spAll, #"Model Name:\s*(.+)"#) ?? (!modelID.isEmpty ? modelID : "未知")
        let osVer = SystemRunner.bash("sw_vers -productVersion", timeout: 5).trimmingCharacters(in: .whitespacesAndNewlines)
        // 启动磁盘名(与「关于本机 → 存储」对照)
        let disk = SystemRunner.bash("diskutil info / 2>/dev/null | awk -F': ' '/Volume Name/{print $2; exit}'", timeout: 6)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        result.deviceSummary = [
            "serial": serial.isEmpty ? "未读取" : serial,
            "model": modelName,
            "chip": chip,
            "ram": ram,
            "os": osVer,
            "arch": isAppleSilicon ? "Apple Silicon" : "Intel",
            "disk": disk.isEmpty ? "—" : disk,
        ]
        result.scannedAt = Date()
        return result
    }

    // MARK: - 交叉验证:同一字段用两个独立数据源读取并自动比对(无需人工对照)
    func crossValidate() -> [FieldComparison] {
        var out: [FieldComparison] = []

        // 参考数据源 B:system_profiler(与「系统信息」App 同源)
        let spHw = SystemRunner.bash("system_profiler SPHardwareDataType", timeout: 30)
        let spPower = SystemRunner.bash("system_profiler SPPowerDataType", timeout: 20)
        let spSoftware = SystemRunner.bash("system_profiler SPSoftwareDataType", timeout: 20)
        let spStorage = SystemRunner.bash("system_profiler SPStorageDataType", timeout: 20)

        // 1. 序列号:ioreg vs system_profiler
        let ioregCore = SystemRunner.bash("ioreg -rd1 -c IOPlatformExpertDevice 2>/dev/null", timeout: 8)
        let aSerial = extract(ioregCore, #"IOPlatformSerialNumber\" =\s*\"([A-Z0-9]{8,})\""#) ?? ""
        let bSerial = extract(spHw, #"Serial Number[^:]*:\s*([A-Z0-9]{8,})"#) ?? ""
        out.append(compare(field: "序列号", srcA: "ioreg", srcB: "system_profiler", a: aSerial, b: bSerial))

        // 2. 型号标识:sysctl hw.model vs system_profiler Model Identifier
        let aModel = SystemRunner.bash("sysctl -n hw.model 2>/dev/null", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        let bModel = extract(spHw, #"Model Identifier:\s*(.+)"#) ?? ""
        out.append(compare(field: "型号标识", srcA: "sysctl", srcB: "system_profiler", a: aModel, b: bModel))

        // 3. 芯片:sysctl brand_string vs system_profiler Chip
        let aChip = SystemRunner.bash("sysctl -n machdep.cpu.brand_string 2>/dev/null", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        let bChip = extract(spHw, #"Chip:\s*(.+)"#) ?? extract(spHw, #"Processor Name:\s*(.+)"#) ?? ""
        out.append(compare(field: "芯片", srcA: "sysctl", srcB: "system_profiler", a: aChip, b: bChip))

        // 4. 内存:sysctl hw.memsize(转GB)vs system_profiler Memory
        let memBytes = SystemRunner.bash("sysctl -n hw.memsize 2>/dev/null", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        let aMem: String = {
            if let b = Int64(memBytes), b > 0 {
                let gb = Double(b) / 1024.0 / 1024.0 / 1024.0
                if gb >= 1 { return String(format: "%.0f GB", gb.rounded()) }
            }
            return ""
        }()
        let bMem = extract(spHw, #"Memory:\s*(.+)"#) ?? ""
        out.append(compare(field: "内存", srcA: "sysctl hw.memsize", srcB: "system_profiler", a: aMem, b: bMem))

        // 5. macOS 版本:sw_vers vs system_profiler SPSoftwareDataType
        let aOS = SystemRunner.bash("sw_vers -productVersion", timeout: 3).trimmingCharacters(in: .whitespacesAndNewlines)
        let bOS = extract(spSoftware, #"System Version:\s*macOS ([\d.]+)"#) ?? ""
        out.append(compare(field: "macOS 版本", srcA: "sw_vers", srcB: "system_profiler", a: aOS, b: bOS))

        // 6. 硬盘 SMART 状态:diskutil vs system_profiler SPStorageDataType(健康关键指标)
        let aSmart = SystemRunner.bash("diskutil info / 2>/dev/null | awk -F': ' '/SMART Status/{print $2; exit}'", timeout: 6)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let bSmart = extract(spStorage, #"S\.M\.A\.R\.T\. Status:\s*(\w+)"#) ?? ""
        out.append(compare(field: "硬盘 SMART 状态", srcA: "diskutil", srcB: "system_profiler", a: aSmart, b: bSmart))

        // 7. 硬件 UUID:ioreg vs system_profiler
        let aUUID = extract(ioregCore, #"IOPlatformUUID\" =\s*\"([A-F0-9\-]{30,})\""#) ?? ""
        let bUUID = extract(spHw, #"Hardware UUID:\s*([A-F0-9\-]{30,})"#) ?? ""
        out.append(compare(field: "硬件 UUID", srcA: "ioreg", srcB: "system_profiler", a: aUUID, b: bUUID))

        // 8/9. 电池交叉验证(无电池机型跳过,避免噪音)
        if contains(spPower, "Battery Information") {
            // 1.26 重构:按芯片差异读取主电池键,避免两处 Intel 假设:
            //   a) Intel: InternalBattery 节点定位 + CycleCount/MaxCapacity 键(同时防蓝牙外设 AppleSmartBattery 节点干扰)
            //   b) Apple Silicon: 无 InternalBattery 节点时兜底 AppleRawCycleCount/AppleRawMaxCapacity(Raw 键外设通常没有)
            // 由 batteryIoregInt 统一处理:先 InternalBattery 定位,失败再全文首条匹配。
            let aCycles = batteryIoregInt(["AppleRawCycleCount", "CycleCount"]).map(String.init) ?? ""
            let bCycles = extract(spPower, #"Cycle Count:\s*(\d+)"#) ?? extract(spPower, #"循环次数[^\n]*?(\d+)"#) ?? ""
            out.append(compare(field: "电池循环次数", srcA: "ioreg", srcB: "system_profiler", a: aCycles, b: bCycles))

            // 1.28 修复:system_profiler 已直接给出电池健康度百分比时,按用户要求直接采用系统值,
            // 不再把 ioreg 的 mAh 换算成百分比与之比较,避免误报“不一致”。
            let aMaxMah = batteryIoregInt(["AppleRawMaxCapacity", "MaxCapacity"])
            let aDesignMah = batteryIoregInt(["AppleRawDesignCapacity", "DesignCapacity"])
            let bHealthPct = extract(spPower, #"Maximum Capacity:\s*(\d+)\s*%"#)
                        ?? extract(spPower, #"最大容量[^\n]*?(\d+)\s*%"#)
            let bMaxMah = extract(spPower, #"Full Charge Capacity[^\n]*?\(mAh\)[^\n]*?(\d+)"#)
                        ?? extract(spPower, #"全负荷容量[^\n]*?(\d+)"#)

            if let bp = bHealthPct, let bpInt = Int(bp), bpInt > 0 {
                let ioregHealth: Int? = (aMaxMah != nil && aDesignMah != nil && aDesignMah! > 0)
                    ? Int((Double(aMaxMah!) / Double(aDesignMah!) * 100).rounded())
                    : nil
                let valueA = ioregHealth != nil
                    ? "\(bpInt)% (采用系统值；ioreg 估算 \(ioregHealth!)%)"
                    : "\(bpInt)% (采用系统值)"
                out.append(FieldComparison(field: "电池最大容量", sourceA: "ioreg", sourceB: "system_profiler",
                                           valueA: valueA, valueB: "\(bpInt)%", status: .pass))
            } else {
                let aMax = aMaxMah.map(String.init) ?? ""
                let bMax = bMaxMah ?? ""
                out.append(compare(field: "电池最大容量", srcA: "ioreg", srcB: "system_profiler", a: aMax, b: bMax))
            }
        } else {
            out.append(FieldComparison(field: "电池循环次数", sourceA: "—", sourceB: "—",
                                       valueA: "无电池设备", valueB: "无电池设备", status: .info))
        }

        return out
    }

    /// 构造一条交叉验证结果(值规范化后比对)
    ///  - 完全相同 → PASS
    ///  - 芯片字段(token 级软匹配):Intel 家族 vs Apple Silicon 家族通过共同特征词判定
    ///  - 一侧为空 → WARN(数据不可用)
    ///  - 其他 → FAIL
    private func compare(field: String, srcA: String, srcB: String, a: String, b: String) -> FieldComparison {
        let na = a.trimmingCharacters(in: .whitespacesAndNewlines)
        let nb = b.trimmingCharacters(in: .whitespacesAndNewlines)
        if na.isEmpty || nb.isEmpty {
            return FieldComparison(field: field, sourceA: srcA, sourceB: srcB,
                                   valueA: na.isEmpty ? "(空)" : na, valueB: nb.isEmpty ? "(空)" : nb,
                                   status: .warn)
        }
        // 完全相同
        if na.caseInsensitiveCompare(nb) == .orderedSame
            || na.replacingOccurrences(of: " ", with: "") == nb.replacingOccurrences(of: " ", with: "") {
            return FieldComparison(field: field, sourceA: srcA, sourceB: srcB,
                                   valueA: na, valueB: nb, status: .pass)
        }
        // 芯片字段:token 级软匹配(去注册符/版权/@ 后频率/核心数等冗余)
        if field == "芯片" {
            if isSameChipFamily(na, nb) {
                return FieldComparison(field: field, sourceA: srcA, sourceB: srcB,
                                       valueA: na, valueB: nb, status: .pass)
            }
        }
        return FieldComparison(field: field, sourceA: srcA, sourceB: srcB,
                               valueA: na, valueB: nb, status: .fail)
    }

    /// 判断两个芯片描述是否同一家族/型号
    ///   sysctl: "Intel(R) Core(TM) i5-5257U CPU @ 2.70GHz"
    ///   sp   : "Dual-Core Intel Core i5"
    ///   → 两者都有 "i5" 家族词,判定一致(同一颗芯片的两种描述)
    private func isSameChipFamily(_ a: String, _ b: String) -> Bool {
        let a2 = a.lowercased()
        let b2 = b.lowercased()
        // 抓共同特征词:Apple M1/M2/M3、Intel i3/i5/i7/i9、Apple 家族
        let patterns = ["m1[\\s\\-]?(pro|max|ultra)?", "m2[\\s\\-]?(pro|max|ultra)?", "m3[\\s\\-]?(pro|max|ultra)?",
                        "i3\\b", "i5\\b", "i7\\b", "i9\\b",
                        "xeon", "ryzen [3579]"]
        for p in patterns {
            let rx = try? NSRegularExpression(pattern: p, options: [.caseInsensitive])
            let hitA = rx?.firstMatch(in: a2, range: NSRange(location: 0, length: (a2 as NSString).length)) != nil
            let hitB = rx?.firstMatch(in: b2, range: NSRange(location: 0, length: (b2 as NSString).length)) != nil
            if hitA && hitB { return true }
        }
        return false
    }
}
