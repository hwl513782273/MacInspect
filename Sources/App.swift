import SwiftUI

@main
struct MacInspectApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(DefaultWindowStyle())
        .commands {
            // 自定义"关于"菜单项
            CommandGroup(replacing: .appInfo) {
                Button("关于 MacInspect") {
                    NSApp.sendAction(#selector(NSApplication.orderFrontStandardAboutPanel(_:)), to: nil, from: nil)
                }
            }
        }
    }
}
