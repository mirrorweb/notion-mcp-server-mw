import Foundation

class ConfigManager: ObservableObject {
    private let claudeConfigPath = "~/Library/Application Support/Claude/claude_desktop_config.json"
    
    @Published var configurationStatus: String = "Ready to configure"
    
    func updateClaudeConfig() async throws {
        await MainActor.run {
            self.configurationStatus = "Reading current configuration..."
        }
        
        // Verify OAuth authentication was completed
        let oauthManager = OAuthManager()
        // We don't need the tokens since OAuth server handles token management
        // Just verify that authentication was completed
        guard oauthManager.getStoredRefreshToken() != nil else {
            throw ConfigError.missingCredentials
        }
        
        await MainActor.run {
            self.configurationStatus = "Updating Claude Desktop configuration..."
        }
        
        // Expand tilde in path
        let expandedPath = NSString(string: claudeConfigPath).expandingTildeInPath
        let configURL = URL(fileURLWithPath: expandedPath)
        
        // Ensure directory exists
        let configDir = configURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
        
        // Read existing config or create new one
        var config: [String: Any] = [:]
        if FileManager.default.fileExists(atPath: expandedPath) {
            let data = try Data(contentsOf: configURL)
            config = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        }
        
        // Ensure mcpServers section exists
        var mcpServers = config["mcpServers"] as? [String: Any] ?? [:]
        
        // Configure Notion MCP server with OAuth
        let notionConfig: [String: Any] = [
            "command": "node",
            "args": ["/usr/local/lib/notion-mcp-server/bin/oauth-cli.mjs", "--enable-oauth"],
            "env": [
                "NOTION_CLIENT_ID": "YOUR_CLIENT_ID",
                "NOTION_CLIENT_SECRET": "YOUR_CLIENT_SECRET", // This will be configured during deployment
                "NOTION_REDIRECT_URI": "http://localhost:8080/oauth/callback",
                "NOTION_SCOPES": "read,write"
            ]
        ]
        
        mcpServers["notionApi"] = notionConfig
        config["mcpServers"] = mcpServers
        
        await MainActor.run {
            self.configurationStatus = "Writing configuration file..."
        }
        
        // Write updated config
        let updatedData = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted])
        try updatedData.write(to: configURL)
        
        await MainActor.run {
            self.configurationStatus = "Configuration complete!"
        }
    }
}

enum ConfigError: LocalizedError {
    case missingCredentials
    case configurationFailed
    
    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "OAuth authentication not completed. Please authenticate with Notion first."
        case .configurationFailed:
            return "Failed to update Claude Desktop configuration."
        }
    }
}