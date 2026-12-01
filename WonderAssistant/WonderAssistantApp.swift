import SwiftUI

@main
struct WonderAssistantApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            WebContainerView()
                .ignoresSafeArea()
        }
    }
}

struct WebContainerView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebContainerViewController {
        WebContainerViewController()
    }

    func updateUIViewController(_ uiViewController: WebContainerViewController, context: Context) {}
}
