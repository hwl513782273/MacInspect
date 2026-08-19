# MacInspect / Mac 验机

> 一款 macOS 原生的二手 Mac 验机工具：离线可用，自动检测硬件身份、企业锁 / MDM、安全态势、电池健康、存储、外设真实性等 15 大项并输出风险评分与 HTML 报告，适合二手 Mac 交易、门店验机与个人自检。/ A native macOS inspection tool for used Macs. Works offline, auto-checks hardware identity, enterprise locks / MDM, security posture, battery health, storage, peripheral authenticity and more, then outputs a risk score and an HTML report. Built for used-Mac deals, store inspections and personal self-checks.

> **作者 Author：banqiu**
> **许可证 License：MIT**（详见 LICENSE）。可自由使用、修改与再分发，须保留版权与许可声明。

<p align="center"><img src="AppIcon.png" width="96" height="96" alt="MacInspect"></p>

[下载最新版 / Download](https://github.com/hwl513782273/MacInspect/releases/latest) · [问题反馈 / Issues](https://github.com/hwl513782273/MacInspect/issues)

---

## 中文

### 主要功能
- 一键扫描 **15 大检查模块**：硬件身份（序列号 / UUID / 型号标识 / 主板 ID / 产地）、企业锁与 MDM、固件安全（T2 / 启动安全）、安全态势（SIP / 防火墙 / 越狱 / 沙箱）、电池（循环 / 状态 / 健康度 / 温度）、CPU 与内存、存储（SMART / 磁盘）、显示屏、摄像头与音频、组件配对、网络、系统信息、用户账户、激活锁、日志取证、备份建议。
- **完整参数库（110 型号）**：内置 MacBook / MacBook Air / MacBook Pro / MacBook Neo 全系列公开参数（模具型号 A 编号、芯片、屏幕、电池容量、尺寸重量、安全芯片等）。读到本机 Model Identifier 即展示官方参数，一眼核对模具 / 芯片是否被换。
- **电池健康度智能计算**：系统信息直接读取 → 参数库精确 mAh → ioreg 兜底，四层优先级确保读数不落空。
- **交叉验证**：同一字段用两个独立数据源（ioreg / system_profiler / sysctl / diskutil）自动比对，不一致直接标红。
- **风险评分与风险等级**：所有检查项加权汇总，输出 0–100 风险分与「可接受 / 谨慎 / 高 / 不建议购买」四级结论。
- **HTML 验机报告**：一键导出完整报告（含每项结论与建议），适合发给卖家核对或留档。
- **企业锁检测**：DEP / MDM 自动注册检测，锁定设备当场标红——二手交易最高风险项。
- **激活锁 / iCloud 状态**：检测 iCloud 登录状态与保修查询指引，防止买到无法解锁的机器。
- 原生 Swift / SwiftUI 应用，拖入「应用程序」即用，**全部检测本地完成，不上传序列号与结果**。

### 快速开始
1. 在 Releases 下载 DMG。
2. 打开 DMG，把 `MacInspect.app` 拖入「应用程序」。
3. 首次打开：右键 → 打开（或终端执行 `xattr -dr com.apple.quarantine /Applications/MacInspect.app`）。
4. 点击「开始检测」，等待结果；查看风险评分、逐项结论，需要时导出 HTML 报告。

从源码构建（需 macOS 11+ 与 Swift 工具链）：
```bash
./build.sh
```
构建脚本自动完成：双架构编译（arm64 + x86_64）→ lipo 合并 universal 二进制 → 组装 .app → 嵌入图标 → 嵌入 110 型号参数库（MacSpecs.json）→ ad-hoc 签名 → 打包标准 DMG（拖拽即装，含 /Applications 软链接）。

### 支持的检查项

| 类别 | 检查项 | 说明 |
|---|---|---|
| 硬件身份 | 序列号 / UUID / 型号标识 | 序列号有效性、硬件 UUID、Model Identifier 识别 |
| 硬件身份 | 主板 ID (board-id) | 读不到时需留意主板更换可能 |
| 硬件身份 | 官方型号对照 | A 模具型号（如 A1707）匹配内置知识库，交叉验证芯片是否被换 |
| 硬件身份 | 机型参数(官方) | 110 型号完整参数库：模具 / 芯片 / 屏幕 / 电池 / 尺寸 / 安全芯片 |
| 硬件身份 | 产地区域 | 序列号前缀 → 组装工厂（广达 / 富士康等） |
| 企业锁 | DEP 自动注册 | 企业锁设备当场标红，交易风险极高 |
| 企业锁 | MDM 配置描述文件 | 检测是否被企业远程管理 |
| 固件安全 | T2 芯片 / 启动安全 | 检测 T2 与安全启动配置 |
| 安全态势 | SIP / 防火墙 / 越狱 / 沙箱 | 系统完整性保护、应用防火墙、越狱组件、沙箱配置 |
| 电池 | 循环次数 / 状态 / 健康度 / 温度 | 健康度四层计算，含精确 mAh |
| CPU 与内存 | 芯片 / 内存 | sysctl 与 system_profiler 双源 |
| 存储 | 启动磁盘 / SMART 状态 | diskutil 读取 SMART 健康 |
| 显示屏 | 面板信息 | 内建屏序列号与型号识别 |
| 摄像头与音频 | 内建摄像头 / 音频 | 真实外设识别（防组装机） |
| 组件配对 | 序列号配对 | 关键组件是否与主板配对 |
| 网络 | 硬件 / IP / DNS | 基本联网状态 |
| 激活锁 | iCloud 登录状态 | 防购买后无法解锁 |
| 日志 | 睡眠 / 唤醒日志 | 检查异常日志记录 |

### 为什么选择它
- 🧰 **一键全检，无需逐个命令**：15 大模块一次跑完，二手验机不再依赖繁琐终端命令。
- 📦 **110 型号官方参数库**：模具型号、芯片、电池容量全部内置，读 ID 即得官方参数——当场识别换壳 / 换板机器。
- 🔍 **交叉验证双数据源**：同一字段 ioreg 与 system_profiler 自动比对，数据不一致直接标红，杜绝误读。
- 🏷 **风险评分四级结论**：0–100 分 + 可接受 / 谨慎 / 高风险 / 不建议购买，不懂硬件的买家也能看懂。
- 🔒 **纯本地零上传**：所有检测在你的 Mac 上完成，序列号与结果不离开设备。
- 📄 **HTML 报告可导出**：完整报告一键导出，发给卖家核对或自留凭证。

### 已知限制
- 部分老机型（2006–2015 Intel）未收录于参数库模具型号字段，会提示「未收录」并可访问 Apple 官方规格页补全。
- 无电池的台式机（iMac / Mac mini / Mac Studio / Mac Pro）电池模块显示「未检测到电池」，属正常提示。
- 应用 ad-hoc 签名、未公证（notarized），首次打开请右键「打开」放行 Gatekeeper。

---

## English

### Highlights
- One-click scan across **15 check modules**: hardware identity (serial / UUID / model ID / board ID / origin), enterprise locks & MDM, firmware security (T2 / Secure Boot), security posture (SIP / firewall / jailbreak / sandbox), battery (cycles / condition / health / temperature), CPU & memory, storage (SMART / disks), display, camera & audio, component pairing, network, system info, user accounts, activation lock, logs and backup advice.
- **Full spec database (110 models)**: built-in public specs for every MacBook / MacBook Air / MacBook Pro / MacBook Neo — model number (A-code), chip, display, battery capacity, dimensions & weight, security chip. Reads your Model Identifier and instantly shows official specs to verify the chassis / chip hasn't been swapped.
- **Smart battery health calculation**: system info direct read → exact mAh from the spec DB → ioreg fallback — four-tier priority so the reading never comes up empty.
- **Cross-validation**: same field is read from two independent sources (ioreg / system_profiler / sysctl / diskutil) and auto-compared; mismatches are flagged red.
- **Risk score & level**: all checks weighted into a 0–100 score with a four-level verdict: Acceptable / Caution / High risk / Not recommended.
- **HTML inspection report**: one-click export of the full report (every item with its conclusion & advice) — perfect for sharing with the seller or keeping for records.
- **Enterprise lock detection**: DEP / MDM auto-enrollment detection — locked devices are flagged red on the spot, the #1 risk in used-Mac deals.
- **Activation lock / iCloud status**: checks iCloud sign-in state and warranty lookup guidance to avoid buying a machine you can't unlock.
- Native Swift / SwiftUI app — drag into Applications and it just works; **all checks run locally, serials and results never leave your machine**.

### Quick start
1. Download the DMG from Releases.
2. Open the DMG and drag `MacInspect.app` into Applications.
3. First launch: right-click → Open (or run `xattr -dr com.apple.quarantine /Applications/MacInspect.app` in Terminal).
4. Click "开始检测 / Start", wait for results; review the risk score and per-item conclusions, export the HTML report if needed.

Build from source (requires macOS 11+ and the Swift toolchain):
```bash
./build.sh
```
The build script handles everything: dual-arch compile (arm64 + x86_64) → lipo universal binary → assemble .app → embed icon → embed the 110-model spec database (MacSpecs.json) → ad-hoc sign → package a standard DMG (drag-to-install, includes an /Applications symlink).

### Supported checks

| Category | Check | Description |
|---|---|---|
| Hardware identity | Serial / UUID / Model ID | Serial validity, hardware UUID, Model Identifier recognition |
| Hardware identity | Board ID | Missing board-id may indicate a replaced logic board |
| Hardware identity | Official model lookup | A-code model (e.g. A1707) matched against the built-in DB to cross-verify the chip wasn't swapped |
| Hardware identity | Official specs | Full 110-model database: model number / chip / screen / battery / dimensions / security chip |
| Hardware identity | Production origin | Serial prefix → assembly factory (Quanta / Foxconn etc.) |
| Enterprise lock | DEP auto-enrollment | Locked devices flagged red — high deal risk |
| Enterprise lock | MDM profiles | Detects remote management by an organization |
| Firmware | T2 chip / Secure Boot | Detects T2 and secure boot configuration |
| Security posture | SIP / firewall / jailbreak / sandbox | System Integrity Protection, app firewall, jailbreak components, sandbox config |
| Battery | Cycles / condition / health / temperature | Four-tier health calculation with exact mAh |
| CPU & memory | Chip / RAM | Dual-source via sysctl and system_profiler |
| Storage | Boot disk / SMART | SMART health via diskutil |
| Display | Panel info | Built-in panel serial & model identification |
| Camera & audio | Built-in camera / audio | Real peripheral recognition (anti-refurb) |
| Component pairing | Serial pairing | Whether key components pair with the logic board |
| Network | Hardware / IP / DNS | Basic connectivity state |
| Activation lock | iCloud sign-in | Avoids buying a machine you can't unlock |
| Logs | Sleep / wake logs | Checks for abnormal log records |

### Why this tool
- 🧰 **One-click full scan, no terminal needed**: 15 modules in one run — used-Mac inspection without memorizing terminal commands.
- 📦 **110-model official spec database**: model numbers, chips, battery capacities all built in — read the ID, get the official specs, spot shell-swapped / board-swapped machines on the spot.
- 🔍 **Dual-source cross-validation**: same field auto-compared between ioreg and system_profiler; mismatches flagged red, no misreads.
- 🏷 **Risk score with four-level verdict**: 0–100 + Acceptable / Caution / High risk / Not recommended — readable even without hardware knowledge.
- 🔒 **Fully local, zero upload**: all checks run on your Mac; serials and results never leave the device.
- 📄 **Exportable HTML report**: full report exported in one click — share with the seller or keep for records.

### Known limitations
- Some older models (2006–2015 Intel) lack the model-number field in the spec DB; they show "not in database" and can be completed via the Apple official specs page.
- Desktop Macs without a battery (iMac / Mac mini / Mac Studio / Mac Pro) show "no battery detected" in the battery module — expected behavior.
- The app is ad-hoc signed and **not notarized**; right-click "Open" on first launch to bypass Gatekeeper.

---

## 隐私与安全 / Privacy and security
- 纯本地运行，不上传序列号、检测结果或报告内容；所有检测均在你的 Mac 上完成。
- 全部检测均为只读系统查询（ioreg / system_profiler / sysctl / diskutil），不修改任何系统设置。
- 应用未公证（notarized），请仅从你信任的来源获取，并在首次打开时右键放行。

---

## 许可证 / License
**MIT License** — 版权归 **banqiu** 所有（2026）。
- 允许个人与商业免费使用、修改、再分发，须保留版权与许可声明。
- 完整条款见 [LICENSE](LICENSE)。

---

## 支持 / Support
MacInspect 是一款免费开源工具，基于 MIT 许可发布，离线、无广告。如果你觉得好用，欢迎在 GitHub 上点个 Star，或反馈问题 / 提交 PR 帮它变得更好 —— 纯自愿。 This tool is free, open-source, and ad-free. If it helps you, a GitHub Star or an issue/PR is warmly welcome — entirely optional.
