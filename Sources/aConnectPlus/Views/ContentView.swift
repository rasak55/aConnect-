import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            topDeviceToolbar
            Divider()

            // Dual-Pane Workspace
            HStack(spacing: 0) {
                LocalPaneView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                centerActionBar

                AndroidPaneView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if vm.transferState.isActive {
                Divider()
                TransferOverlayView(state: vm.transferState) {
                    vm.cancelTransfer()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Divider()
            bottomStatusBar
        }
        .animation(.easeInOut(duration: 0.2), value: vm.transferState.isActive)
        .sheet(item: $vm.activeSheet) { sheet in
            SheetContainerView(sheet: sheet)
                .environmentObject(vm)
        }
        .alert(item: $vm.pendingDelete) { confirmation in
            let targetLabel = confirmation.pane == .mac ? "ย้ายลงถังขยะ (Mac)" : "ลบถาวรบน Android"
            let preview = confirmation.itemNames.prefix(3).joined(separator: ", ")
            let more = confirmation.count > 3 ? " และอีก \(confirmation.count - 3) รายการ" : ""
            return Alert(
                title: Text("ยืนยันการลบ \(confirmation.count) รายการ?"),
                message: Text("\(targetLabel): \(preview)\(more)"),
                primaryButton: .destructive(Text("ลบ")) {
                    Task { await vm.confirmDelete() }
                },
                secondaryButton: .cancel(Text("ยกเลิก"))
            )
        }
        .alert("เกิดข้อผิดพลาด", isPresented: Binding(
            get: { vm.errorAlertMessage != nil },
            set: { if !$0 { vm.errorAlertMessage = nil } }
        )) {
            Button("ตกลง", role: .cancel) { vm.errorAlertMessage = nil }
        } message: {
            Text(vm.errorAlertMessage ?? "")
        }
    }

    // MARK: - Top Toolbar

    private var topDeviceToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "cable.connector.horizontal")
                    .font(.title3)
                    .foregroundStyle(.tint)
                Text("aConnect+")
                    .font(.headline)
            }

            Divider().frame(height: 20)

            // Device status / selector
            if let device = vm.connectedDevice {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)

                    if vm.detectedDevices.count > 1 {
                        Menu {
                            ForEach(vm.detectedDevices) { raw in
                                Button(raw.displayName) {
                                    Task { await vm.connectToDevice(raw) }
                                }
                            }
                        } label: {
                            Text(device.title)
                                .fontWeight(.medium)
                        }
                    } else {
                        Text(device.title)
                            .fontWeight(.medium)
                    }

                    if let battery = device.batteryLevel {
                        Label("\(battery)%", systemImage: batteryIcon(level: battery))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 8, height: 8)
                    Text(vm.isScanningDevices ? "กำลังค้นหาอุปกรณ์ Android..." : "ยังไม่ได้เชื่อมต่ออุปกรณ์ Android")
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if vm.isScanningDevices {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                Task { await vm.scanAndAutoConnect() }
            } label: {
                Label("ค้นหา USB", systemImage: "arrow.clockwise")
            }
            .disabled(vm.transferState.isActive)

            Button {
                Task { await vm.releaseUSBAndReconnect() }
            } label: {
                Label("ปลดล็อก USB", systemImage: "bolt.horizontal.circle")
            }
            .help("ปิดโปรเซส macOS (เช่น ptpcamera) ที่อาจแย่งพอร์ต USB แล้วเชื่อมต่อใหม่")
            .disabled(vm.transferState.isActive)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - Center Transfer Action Strip

    private var centerActionBar: some View {
        VStack(spacing: 10) {
            Spacer()

            Group {
                Button {
                    vm.copyMacToAndroid(isMove: false)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.title3)
                        Text("Copy")
                            .font(.caption2)
                    }
                    .frame(width: 52, height: 42)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!vm.canTransferMacToAndroid)
                .help("คัดลอกไฟล์ที่เลือกจาก Mac → Android")

                Button {
                    vm.copyMacToAndroid(isMove: true)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.right.to.line.compact")
                            .font(.body)
                        Text("Move")
                            .font(.caption2)
                    }
                    .frame(width: 52, height: 40)
                }
                .buttonStyle(.bordered)
                .disabled(!vm.canTransferMacToAndroid)
                .help("ย้ายไฟล์ที่เลือกจาก Mac → Android (ลบต้นฉบับบน Mac หลังเสร็จ)")
            }

            Divider().frame(width: 36).padding(.vertical, 4)

            Group {
                Button {
                    vm.copyAndroidToMac(isMove: false)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.left.circle.fill")
                            .font(.title3)
                        Text("Copy")
                            .font(.caption2)
                    }
                    .frame(width: 52, height: 42)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!vm.canTransferAndroidToMac)
                .help("คัดลอกไฟล์ที่เลือกจาก Android → Mac")

                Button {
                    vm.copyAndroidToMac(isMove: true)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.left.to.line.compact")
                            .font(.body)
                        Text("Move")
                            .font(.caption2)
                    }
                    .frame(width: 52, height: 40)
                }
                .buttonStyle(.bordered)
                .disabled(!vm.canTransferAndroidToMac)
                .help("ย้ายไฟล์ที่เลือกจาก Android → Mac (ลบต้นฉบับบน Android หลังเสร็จ)")
            }

            Spacer()
        }
        .padding(.horizontal, 6)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(
            HStack {
                Divider()
                Spacer()
                Divider()
            }
        )
    }

    // MARK: - Bottom Status Bar

    private var bottomStatusBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Text("Mac: \(vm.displayedLocalItems.count) รายการ (เลือก \(vm.selectedLocalIDs.count))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !vm.selectedLocalIDs.isEmpty {
                    Button("ล้าง") {
                        vm.clearLocalSelection()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            if let banner = vm.statusBanner {
                Spacer()
                Text(banner)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.tint)
            }

            Spacer()

            if vm.connectedDevice != nil {
                HStack(spacing: 6) {
                    Text("Android: \(vm.displayedAndroidItems.count) รายการ (เลือก \(vm.selectedAndroidIDs.count))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !vm.selectedAndroidIDs.isEmpty {
                        Button("ล้าง") {
                            vm.clearAndroidSelection()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }
            } else {
                Text("รองรับลากวางไฟล์จาก Finder ได้โดยตรง")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func batteryIcon(level: Int) -> String {
        switch level {
        case 80...100: return "battery.100"
        case 55..<80: return "battery.75"
        case 30..<55: return "battery.50"
        case 10..<30: return "battery.25"
        default: return "battery.0"
        }
    }
}
