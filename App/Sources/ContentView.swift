import SwiftUI
import AppCore

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text(Greeting.message)
                .font(.title2)
                .fontWeight(.semibold)
            Text("macOS 13+ · XcodeGen starter · CI-built universal app")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(minWidth: 420, minHeight: 260)
    }
}
