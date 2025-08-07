import SwiftUI

struct SuccessView: View {
    @ObservedObject var configManager: ConfigManager
    @State private var isConfiguring = false
    @State private var configurationComplete = false
    @State private var showingDetails = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header with clean success design
            VStack(spacing: 24) {
                // Success icon
                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.1))
                        .frame(width: 80, height: 80)
                    
                    Image(systemName: "checkmark")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.green)
                }
                
                VStack(spacing: 8) {
                    Text("Successfully Connected!")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.black)
                    
                    Text("Your Notion workspace is now ready to use with Claude")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.top, 50)
            
            Spacer()
            
            // Main content with clean card design
            VStack(spacing: 32) {
                if configurationComplete {
                    VStack(spacing: 24) {
                        Text("Configuration Complete")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.black)
                        
                        Text("Claude Desktop is now configured to access your Notion workspace. You can start using Notion commands in your conversations.")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                        
                        // Next steps in clean card
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Next Steps")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.black)
                            
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(alignment: .top, spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(Color.black)
                                            .frame(width: 20, height: 20)
                                        
                                        Text("1")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                    
                                    Text("Restart Claude Desktop if it's currently running")
                                        .font(.system(size: 14, weight: .regular))
                                        .foregroundColor(.black)
                                }
                                
                                HStack(alignment: .top, spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(Color.black)
                                            .frame(width: 20, height: 20)
                                        
                                        Text("2")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                    
                                    Text("Start a new conversation and try Notion commands")
                                        .font(.system(size: 14, weight: .regular))
                                        .foregroundColor(.black)
                                }
                            }
                        }
                        .padding(20)
                        .background(Color.gray.opacity(0.05))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                        )
                        .padding(.horizontal, 30)
                    }
                } else {
                    VStack(spacing: 24) {
                        Text("Configuring Claude Desktop")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.black)
                        
                        if isConfiguring {
                            VStack(spacing: 16) {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
                                    .scaleEffect(1.2)
                                
                                Text("Updating configuration...")
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundColor(.gray)
                            }
                        } else {
                            Button(action: {
                                configureClaudeDesktop()
                            }) {
                                HStack(spacing: 12) {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white)
                                    
                                    Text("Update Claude Desktop Config")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white)
                                }
                                .frame(maxWidth: 280)
                                .padding(.vertical, 14)
                                .background(Color.black)
                                .cornerRadius(8)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
                
                // Show configuration details
                Button(action: {
                    showingDetails.toggle()
                }) {
                    HStack(spacing: 8) {
                        Text("Configuration Details")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(.gray)
                        Image(systemName: showingDetails ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.gray)
                    }
                }
                .buttonStyle(PlainButtonStyle())
                
                if showingDetails {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Configuration Location")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black)
                        
                        Text("~/Library/Application Support/Claude/claude_desktop_config.json")
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundColor(.gray)
                            .padding(12)
                            .background(Color.gray.opacity(0.05))
                            .cornerRadius(6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                            )
                        
                        Text("Your Notion credentials are securely stored in your Mac's Keychain.")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundColor(.gray)
                            .italic()
                    }
                    .padding(16)
                    .background(Color.gray.opacity(0.02))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                    )
                    .padding(.horizontal, 30)
                }
            }
            
            Spacer()
            
            // Footer actions with clean design
            VStack(spacing: 16) {
                // Thin separator line
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 1)
                    .padding(.horizontal, 60)
                
                HStack(spacing: 16) {
                    Button(action: {
                        NSApplication.shared.terminate(nil)
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .medium))
                            Text("Close")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.gray)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.gray.opacity(0.05))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .help("Close the application")
                    
                    if configurationComplete {
                        Button(action: {
                            openClaudeDesktop()
                        }) {
                            HStack(spacing: 10) {
                                Image("ClaudeIcon")
                                    .resizable()
                                    .frame(width: 16, height: 16)
                                Text("Open Claude Desktop")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Color.black)
                            .cornerRadius(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("Launch Claude Desktop to start using your Notion connection")
                    }
                }
                
                // Subtle branding
                HStack(spacing: 8) {
                    Image("MirrorWebLogo")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 16, height: 16)
                        .opacity(0.5)
                    
                    Text("Powered by MirrorWeb")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(.gray)
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear {
            // Auto-configure if not already done
            if !configurationComplete && !isConfiguring {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    configureClaudeDesktop()
                }
            }
        }
    }
    
    private func configureClaudeDesktop() {
        isConfiguring = true
        
        Task {
            do {
                try await configManager.updateClaudeConfig()
                
                await MainActor.run {
                    isConfiguring = false
                    configurationComplete = true
                }
            } catch {
                await MainActor.run {
                    isConfiguring = false
                    // Handle error - could show alert
                    print("Configuration error: \(error)")
                }
            }
        }
    }
    
    private func openClaudeDesktop() {
        let workspace = NSWorkspace.shared
        if let claudeURL = workspace.urlForApplication(withBundleIdentifier: "com.anthropic.claude") {
            workspace.open(claudeURL)
        } else {
            // Try to open Claude Desktop by name using the non-deprecated API
            if #available(macOS 11.0, *) {
                workspace.openApplication(at: URL(fileURLWithPath: "/Applications/Claude.app"), 
                                        configuration: NSWorkspace.OpenConfiguration(),
                                        completionHandler: nil)
            } else {
                // Fallback for older macOS versions
                workspace.launchApplication("Claude")
            }
        }
    }
}

#Preview {
    SuccessView(configManager: ConfigManager())
        .frame(width: 520, height: 640)
        .background(Color.white)
}