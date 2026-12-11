import SwiftUI

struct ContentView: View {
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var reloadID = UUID()

    private let accent = Color(red: 0.88, green: 0.12, blue: 0.22)

    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.035, blue: 0.045)
                .ignoresSafeArea()

            PanelWebView(
                isLoading: $isLoading,
                errorMessage: $errorMessage,
                reloadID: reloadID
            )
            .ignoresSafeArea(edges: .bottom)

            if isLoading && errorMessage == nil {
                VStack(spacing: 14) {
                    Spacer()
                    ProgressView()
                        .controlSize(.large)
                        .tint(accent)
                    Text("ПОДКЛЮЧЕНИЕ К MENNTALIST")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(2.0)
                        .foregroundStyle(.white.opacity(0.68))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.30))
                .allowsHitTesting(false)
            }

            if let errorMessage {
                connectionError(message: errorMessage)
                    .transition(.opacity)
            }
        }
        .tint(accent)
        .preferredColorScheme(.dark)
    }

    private func connectionError(message: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "network.slash")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(accent)

            VStack(spacing: 7) {
                Text("НЕТ ПОДКЛЮЧЕНИЯ")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(.white)

                Text(message)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                errorMessage = nil
                isLoading = true
                reloadID = UUID()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "arrow.clockwise")
                    Text("Повторить подключение")
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 13)
                .background(accent, in: Capsule())
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: 350)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.10), lineWidth: 1)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.78).ignoresSafeArea())
    }
}
