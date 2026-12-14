import SwiftUI

/// The static launch screen hands off to this short, accessible transition.
struct StartupView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingLaunch = true

    var body: some View {
        ZStack {
            MainTabView()
                .accessibilityHidden(showingLaunch)
                .allowsHitTesting(!showingLaunch)
            if showingLaunch {
                LaunchAnimationView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .task {
            if reduceMotion {
                showingLaunch = false
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(800))
                withAnimation(.easeOut(duration: 0.2)) { showingLaunch = false }
            } catch {
                // Cancellation must not leave the startup overlay covering the app.
                showingLaunch = false
            }
        }
    }
}

struct LaunchAnimationView: View {
    @State private var animateLogo = false

    var body: some View {
        ZStack {
            Color(red: 0.192, green: 0.2, blue: 0.22)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                // Match the storyboard exactly so the logo doesn't disappear or jump
                // while iOS hands off to the interactive app.
                Image("GarageLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200, height: 200)
                    .scaleEffect(animateLogo ? 1.035 : 1)
                Text("GarageIQ")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Color(red: 0.949, green: 0.953, blue: 0.961))
                Text("Adding intelligence to your drive")
                    .font(.system(size: 16))
                    .foregroundStyle(Color(red: 0.71, green: 0.729, blue: 0.757))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("GarageIQ")
        .task {
            withAnimation(.easeInOut(duration: 0.7)) { animateLogo = true }
        }
    }
}

#Preview {
    LaunchAnimationView()
}
