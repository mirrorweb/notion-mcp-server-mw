import SwiftUI

struct ContentView: View {
    @StateObject private var oauthManager = OAuthManager()
    @StateObject private var configManager = ConfigManager()
    
    var body: some View {
        ZStack {
            // Clean white background following Notion's style
            Color.white
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                if oauthManager.isAuthenticated {
                    SuccessView(configManager: configManager)
                } else {
                    AuthenticationView(oauthManager: oauthManager)
                }
            }
        }
        .frame(width: 520, height: 640)
    }
}

#Preview {
    ContentView()
}