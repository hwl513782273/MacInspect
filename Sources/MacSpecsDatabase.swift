import Foundation

// 机型参数库条目(对应 MacSpecs.json 中单个型号)
struct MacSpecsEntry: Codable {
    var model: String = ""
    var intro: String = ""
    var os: String = ""
    var colors: String = ""
    var chip: String = ""
    var chip_process: String = ""
    var gpu: String = ""
    var ram_storage: String = ""
    var screen: String = ""
    var resolution: String = ""
    var brightness: String = ""
    var color: String = ""
    var ports: String = ""
    var wireless: String = ""
    var battery: String = ""
    var battery_mah: Int? = nil
    var charging: String = ""
    var battery_life: String = ""
    var camera: String = ""
    var touch_id: String = ""
    var keyboard: String = ""
    var dimensions_weight: String = ""
    var security_chip: String = ""
    var model_no: String = ""
}

// 完整参数库(从 bundle 内的 MacSpecs.json 加载)
struct MacSpecsDatabase {
    private(set) var models: [String: MacSpecsEntry] = [:]
    private(set) var byModelNo: [String: MacSpecsEntry] = [:]
    let loadError: String?

    init() {
        var err: String? = nil
        var dict: [String: MacSpecsEntry] = [:]
        if let url = Bundle.main.url(forResource: "MacSpecs", withExtension: "json") {
            do {
                let data = try Data(contentsOf: url)
                let root = try JSONDecoder().decode(Root.self, from: data)
                dict = root.models
            } catch {
                err = "参数库加载失败: \(error.localizedDescription)"
            }
        } else {
            err = "未找到内置参数库 MacSpecs.json"
        }
        loadError = err
        models = dict

        // 建立 A 型号 → 条目索引(供官方型号对照)
        for (_, v) in dict {
            let mn = v.model_no.trimmingCharacters(in: .whitespacesAndNewlines)
            if !mn.isEmpty && byModelNo[mn] == nil {
                byModelNo[mn] = v
            }
        }
    }

    // 按 Model Identifier 查
    func lookup(identifier: String) -> MacSpecsEntry? {
        models[identifier]
    }

    // 按 A 模具型号查(如 A1707)
    func lookup(modelNo: String) -> MacSpecsEntry? {
        byModelNo[modelNo]
    }

    // 设计容量 mAh:优先参数库精确值,兜底内置容量表
    func designCapacity(for identifier: String) -> Int? {
        if let e = models[identifier], let mah = e.battery_mah, mah > 0 {
            return mah
        }
        return nil
    }

    private struct Root: Codable {
        let models: [String: MacSpecsEntry]
    }
}
