import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let iconImage = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = iconImage
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct aConnectPlusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .frame(minWidth: 960, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1220, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("สร้างโฟลเดอร์ใหม่บน Mac...") {
                    viewModel.activeSheet = .newFolder(pane: .mac)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("สร้างโฟลเดอร์ใหม่บน Android...") {
                    viewModel.activeSheet = .newFolder(pane: .android)
                }
                .disabled(viewModel.connectedDevice == nil)
                .keyboardShortcut("n", modifiers: [.command, .option])
            }

            CommandMenu("อุปกรณ์ Android") {
                Button("ค้นหาอุปกรณ์ USB ใหม่") {
                    Task { await viewModel.scanAndAutoConnect() }
                }
                .keyboardShortcut("r", modifiers: [.command])

                Button("เคลียร์ USB Lock และเชื่อมต่อใหม่") {
                    Task { await viewModel.releaseUSBAndReconnect() }
                }

                Divider()

                Button("คัดลอก Mac → Android") {
                    viewModel.copyMacToAndroid(isMove: false)
                }
                .disabled(!viewModel.canTransferMacToAndroid)

                Button("ย้าย Mac → Android") {
                    viewModel.copyMacToAndroid(isMove: true)
                }
                .disabled(!viewModel.canTransferMacToAndroid)

                Divider()

                Button("คัดลอก Android → Mac") {
                    viewModel.copyAndroidToMac(isMove: false)
                }
                .disabled(!viewModel.canTransferAndroidToMac)

                Button("ย้าย Android → Mac") {
                    viewModel.copyAndroidToMac(isMove: true)
                }
                .disabled(!viewModel.canTransferAndroidToMac)
            }
        }
    }
}
