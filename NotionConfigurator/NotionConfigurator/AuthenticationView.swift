import SwiftUI
import AuthenticationServices

struct AuthenticationView: View {
    @ObservedObject var oauthManager: OAuthManager
    @State private var isLoading = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header with clean design
            VStack(spacing: 24) {
                // Notion logo centered
                Image("NotionLogo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 48)
                
                VStack(spacing: 8) {
                    Text("Connect to Notion")
                        .font(.system(size: 28, weight: .bold, design: .default))
                        .foregroundColor(.black)
                    
                    Text("Configure Claude Desktop to access your Notion workspace")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.top, 60)
            
            Spacer()
            
            // Main content with clean card design
            VStack(spacing: 32) {
                VStack(spacing: 16) {
                    // Clean description
                    Text("Secure your workspace connection")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.black)
                    
                    Text("We'll open a secure browser window to authenticate with your Notion account. Your credentials are stored safely in your Mac's Keychain.")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .lineLimit(nil)
                        .padding(.horizontal, 40)
                }
                
                // Authentication button with Notion-style design
                Button(action: {
                    authenticateWithNotion()
                }) {
                    HStack(spacing: 12) {
                        if isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.9)
                        } else {
                            Image(systemName: "lock.shield")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                        }
                        
                        Text(isLoading ? "Connecting..." : "Connect to Notion")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: 280)
                    .padding(.vertical, 14)
                    .background(Color.black)
                    .cornerRadius(8)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isLoading)
                
                if let error = oauthManager.errorMessage {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 16))
                            .foregroundColor(.red)
                        
                        Text(error)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                    .padding(.vertical, 16)
                    .background(Color.red.opacity(0.05))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.red.opacity(0.2), lineWidth: 1)
                    )
                    .padding(.horizontal, 40)
                }
            }
            
            Spacer()
            
            // Footer with subtle branding
            VStack(spacing: 12) {
                // Thin separator line
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 1)
                    .padding(.horizontal, 60)
                
                HStack(spacing: 12) {
                    Image("MirrorWebLogo")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 20, height: 20)
                        .opacity(0.6)
                    
                    Text("Powered by MirrorWeb")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.gray)
                }
            }
            .padding(.bottom, 40)
        }
    }
    
    private func authenticateWithNotion() {
        isLoading = true
        oauthManager.authenticate()
        
        // Reset loading state after a timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            isLoading = false
        }
    }
}

#Preview {
    AuthenticationView(oauthManager: OAuthManager())
        .frame(width: 520, height: 640)
        .background(Color.white)
}