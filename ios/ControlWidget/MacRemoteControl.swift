import WidgetKit
import SwiftUI
import AppIntents

@available(iOS 18.0, *)
struct MacRemoteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: "com.example.MacRemote.ControlWidget"
        ) {
            ControlWidgetButton(action: OpenMacRemoteIntent()) {
                Label("MacRemote", systemImage: "macbook.and.iphone")
            }
        }
        .displayName("MacRemote")
        .description("Быстрый доступ к управлению Mac")
    }
}

@available(iOS 18.0, *)
struct OpenMacRemoteIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть MacRemote"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        return .result()
    }
}