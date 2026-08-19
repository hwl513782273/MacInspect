import Foundation

/// 简单并发数据容器(配合异步读管道)
private final class DataBox {
    var data = Data()
}

/// 诊断日志:写入 ~/Library/Logs/MacInspect.log,便于定位 App 内采集问题
enum AppLog {
    static let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/MacInspect.log")

    static func write(_ msg: String) {
        let line = "[\(Date())] \(msg)\n"
        if FileManager.default.fileExists(atPath: logURL.path) {
            if let h = try? FileHandle(forWritingTo: logURL) {
                h.seekToEndOfFile()
                h.write(line.data(using: .utf8) ?? Data())
                try? h.close()
            }
        } else {
            try? line.data(using: .utf8)?.write(to: logURL)
        }
    }

    static func clear() {
        try? "".data(using: .utf8)?.write(to: logURL)
    }
}

/// 系统命令执行器:封装 /bin/bash 执行采集命令,支持超时
struct SystemRunner {

    /// 执行一段 bash 脚本(统一注入 PATH,保证 csrutil/fdesetup 等 /usr/sbin 命令可用)
    /// - Parameters:
    ///   - script: bash 脚本内容
    ///   - timeout: 超时秒数,默认 15 秒
    static func bash(_ script: String, timeout: TimeInterval = 15) -> String {
        let fullScript = "export PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:$PATH\n" + script
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", fullScript]

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            AppLog.write("CMD FAIL(启动失败): \(script.prefix(80)) error=\(error.localizedDescription)")
            return ""
        }

        // 异步读管道,避免 64KB 管道缓冲截断大输出(ioreg -l 等超过 64KB 会丢数据)
        let dataBox = DataBox()
        let readQueue = DispatchQueue(label: "macinspect.cmd.read")
        readQueue.async {
            dataBox.data = outPipe.fileHandleForReading.readDataToEndOfFile()
        }

        // 超时终止,避免 log show 等命令长时间卡住
        var timedOut = false
        let work = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
                timedOut = true
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: work)
        process.waitUntilExit()
        work.cancel()
        readQueue.sync {}

        let output = String(data: dataBox.data, encoding: .utf8) ?? ""
        if timedOut {
            AppLog.write("CMD TIMEOUT(>\(Int(timeout))s): \(script.prefix(80))")
        }
        // 记录关键系统信息命令的输出去向,便于诊断
        if script.contains("ioreg") || script.contains("sysctl") || script.contains("system_profiler") {
            AppLog.write("CMD[\(Int(timeout))s] \(script.prefix(70)) -> len=\(output.count) head=\(output.prefix(300).replacingOccurrences(of: "\n", with: " ⏎ "))")
        }
        return timedOut ? output + "\n[TIMEOUT]" : output
    }

    /// 执行单条命令 + 参数
    static func run(_ path: String, _ args: [String], timeout: TimeInterval = 15) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args

        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return ""
        }

        // 异步读管道,避免大输出被 64KB 缓冲截断
        let dataBox = DataBox()
        let readQueue = DispatchQueue(label: "macinspect.cmd.read2")
        readQueue.async {
            dataBox.data = outPipe.fileHandleForReading.readDataToEndOfFile()
        }

        var timedOut = false
        let work = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
                timedOut = true
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: work)
        process.waitUntilExit()
        work.cancel()
        readQueue.sync {}

        let output = String(data: dataBox.data, encoding: .utf8) ?? ""
        return timedOut ? output + "\n[TIMEOUT]" : output
    }
}
