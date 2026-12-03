import SwiftUI

struct SheetContainerView: View {
    @EnvironmentObject var vm: AppViewModel
    @Environment(\.dismiss) private var dismiss
    let sheet: ModalSheet

    @State private var inputText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)

            TextField(placeholder, text: $inputText)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    submit()
                }

            HStack {
                Spacer()
                Button("ยกเลิก") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("ตกลง") {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear {
            switch sheet {
            case .newFolder:
                inputText = ""
            case .renameLocal(let item):
                inputText = item.name
            case .renameAndroid(let item):
                inputText = item.name
            }
        }
    }

    private var title: String {
        switch sheet {
        case .newFolder(let pane):
            return pane == .mac ? "สร้างโฟลเดอร์ใหม่บน Mac" : "สร้างโฟลเดอร์ใหม่บน Android"
        case .renameLocal:
            return "เปลี่ยนชื่อไฟล์/โฟลเดอร์บน Mac"
        case .renameAndroid:
            return "เปลี่ยนชื่อไฟล์/โฟลเดอร์บน Android"
        }
    }

    private var placeholder: String {
        switch sheet {
        case .newFolder:
            return "ชื่อโฟลเดอร์ใหม่"
        case .renameLocal, .renameAndroid:
            return "ชื่อใหม่"
        }
    }

    private func submit() {
        let name = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        switch sheet {
        case .newFolder(let pane):
            Task { await vm.createFolder(name: name, in: pane) }
        case .renameLocal(let item):
            vm.renameLocal(item: item, newName: name)
        case .renameAndroid(let item):
            Task { await vm.renameAndroid(item: item, newName: name) }
        }
        dismiss()
    }
}
