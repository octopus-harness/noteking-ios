import SwiftUI

struct LaunchLoaderView: View {
    let host: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    var body: some View {
        ZStack {
            Color("LaunchBackground")
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color.accentColor.gradient)
                        .frame(width: 96, height: 96)
                        .shadow(color: Color.accentColor.opacity(0.32), radius: 18, y: 8)

                    Image(systemName: "note.text")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)

                VStack(spacing: 10) {
                    Text("NoteKing")
                        .font(.title2.weight(.bold))
                        .tracking(0.4)
                        .foregroundStyle(.primary)

                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Connecting to \(host)…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 24)
                }
            }
            .opacity(hasAppeared ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loading NoteKing. Connecting to \(host).")
        .onAppear {
            if reduceMotion {
                hasAppeared = true
            } else {
                withAnimation(.easeOut(duration: 0.22)) {
                    hasAppeared = true
                }
            }
        }
    }
}

#Preview("Light") {
    LaunchLoaderView(host: "localhost:3000")
        .preferredColorScheme(.light)
}

#Preview("Dark") {
    LaunchLoaderView(host: "localhost:3000")
        .preferredColorScheme(.dark)
}
