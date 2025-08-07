import Foundation
import AuthenticationServices
import Security
import Network

class OAuthManager: NSObject, ObservableObject {
    @Published var isAuthenticated = false
    @Published var errorMessage: String?
    
    // Notion OAuth configuration
    private let notionBaseURL = "https://api.notion.com"
    private let clientId = "YOUR_CLIENT_ID" // This will be configured during deployment
    private let clientSecret = "YOUR_CLIENT_SECRET" // This will be configured during deployment
    private let redirectURI = "http://localhost:8080/oauth/callback"
    
    // Local HTTP server for OAuth callback
    private var listener: NWListener?
    private var callbackReceived = false
    
    deinit {
        stopLocalServer()
    }
    
    // OAuth endpoints
    private var authorizationURL: URL {
        var components = URLComponents(string: "\(notionBaseURL)/v1/oauth/authorize")!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "owner", value: "user"),
            URLQueryItem(name: "scope", value: "read write"),
            URLQueryItem(name: "prompt", value: "login")
        ]
        return components.url!
    }
    
    private var tokenURL: URL {
        return URL(string: "\(notionBaseURL)/v1/oauth/token")!
    }
    
    // Stored tokens
    private var accessToken: String?
    private var refreshToken: String?
    private var instanceURL: String?
    
    func authenticate() {
        errorMessage = nil
        callbackReceived = false
        
        // Start local HTTP server to handle OAuth callback
        startLocalServer()
        
        // Use ASWebAuthenticationSession for dedicated auth window
        let session = ASWebAuthenticationSession(
            url: authorizationURL,
            callbackURLScheme: "http"
        ) { [weak self] callbackURL, error in
            // The callback is handled by our local server, so we don't need to process it here
            // This just ensures the dedicated browser window appears
            if let error = error {
                print("ASWebAuthenticationSession error: \(error)")
            }
        }
        
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        session.start()
    }
    
    private func handleAuthCallback(callbackURL: URL?, error: Error?) {
        if let error = error {
            self.errorMessage = "Authentication failed: \(error.localizedDescription)"
            return
        }
        
        guard let callbackURL = callbackURL,
              let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let codeItem = components.queryItems?.first(where: { $0.name == "code" }),
              let code = codeItem.value else {
            self.errorMessage = "Failed to extract authorization code"
            return
        }
        
        exchangeCodeForTokens(authorizationCode: code)
    }
    
    private func exchangeCodeForTokens(authorizationCode: String) {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        // Notion requires Basic Auth with client_id:client_secret
        let credentials = "\(clientId):\(clientSecret)"
        let credentialsData = credentials.data(using: .utf8)!
        let base64Credentials = credentialsData.base64EncodedString()
        request.setValue("Basic \(base64Credentials)", forHTTPHeaderField: "Authorization")
        
        let bodyString = [
            "grant_type=authorization_code",
            "code=\(authorizationCode)",
            "redirect_uri=\(redirectURI.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
        ].joined(separator: "&")
        
        // Debug logging for development (remove for production)
        #if DEBUG
        print("🔑 Token Exchange Request:")
        print("URL: \(tokenURL)")
        // Note: Don't log body as it contains sensitive client_secret
        print("Headers: application/x-www-form-urlencoded")
        #endif
        
        request.httpBody = bodyString.data(using: .utf8)
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.handleTokenResponse(data: data, response: response, error: error)
            }
        }.resume()
    }
    
    private func handleTokenResponse(data: Data?, response: URLResponse?, error: Error?) {
        // Log response details for debugging (production builds won't log sensitive data)
        #if DEBUG
        if let httpResponse = response as? HTTPURLResponse {
            print("📡 Response Status: \(httpResponse.statusCode)")
            print("📡 Response Headers: \(httpResponse.allHeaderFields)")
        }
        
        if let data = data {
            let responseString = String(data: data, encoding: .utf8) ?? "Unable to decode response"
            // Only log response body in debug builds as it contains OAuth tokens
            print("📄 Response Body: \(responseString)")
        }
        #endif
        
        if let error = error {
            print("❌ Network error: \(error.localizedDescription)")
            self.errorMessage = "Token exchange failed: \(error.localizedDescription)"
            return
        }
        
        guard let data = data else {
            print("❌ No data received")
            self.errorMessage = "No data received from token exchange"
            return
        }
        
        do {
            let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
            
            // Log the full response for debugging
            #if DEBUG
            print("📄 Full JSON Response: \(json ?? [:])")
            #endif
            
            if let error = json?["error"] as? String {
                let errorDescription = json?["error_description"] as? String ?? error
                self.errorMessage = "OAuth error: \(errorDescription)"
                return
            }
            
            guard let accessToken = json?["access_token"] as? String else {
                self.errorMessage = "Invalid token response format - missing access_token. Response: \(json ?? [:])"
                return
            }
            
            // Notion OAuth doesn't always return refresh_token, so it's optional
            let refreshToken = json?["refresh_token"] as? String
            
            // Notion doesn't return instance_url like Salesforce, so we use the base URL
            let instanceURL = notionBaseURL
            
            // Store tokens securely
            self.accessToken = accessToken
            self.refreshToken = refreshToken
            self.instanceURL = instanceURL
            
            self.storeTokensInKeychain()
            self.isAuthenticated = true
            
        } catch {
            self.errorMessage = "Failed to parse token response: \(error.localizedDescription)"
        }
    }
    
    private func storeTokensInKeychain() {
        // Store refresh token only if it exists (Notion may not always provide one)
        if let refreshToken = refreshToken {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.mirrorweb.notion.configurator",
                kSecAttrAccount as String: "notion_refresh_token",
                kSecValueData as String: refreshToken.data(using: .utf8)!,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
            ]
            
            // Delete any existing item
            SecItemDelete(query as CFDictionary)
        
            // Add new item
            let status = SecItemAdd(query as CFDictionary, nil)
            if status != errSecSuccess {
                print("Failed to store refresh token in keychain: \(status)")
            }
        }
        
        // Store instance URL
        if let instanceURL = instanceURL {
            let instanceQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.mirrorweb.notion.configurator",
                kSecAttrAccount as String: "notion_instance_url",
                kSecValueData as String: instanceURL.data(using: .utf8)!,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
            ]
            
            SecItemDelete(instanceQuery as CFDictionary)
            SecItemAdd(instanceQuery as CFDictionary, nil)
        }
    }
    
    // Public methods to get stored credentials for ConfigManager
    func getStoredRefreshToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.mirrorweb.notion.configurator",
            kSecAttrAccount as String: "notion_refresh_token",
            kSecReturnData as String: true
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecSuccess,
           let data = result as? Data,
           let token = String(data: data, encoding: .utf8) {
            return token
        }
        
        return nil
    }
    
    func getStoredInstanceURL() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.mirrorweb.notion.configurator",
            kSecAttrAccount as String: "notion_instance_url",
            kSecReturnData as String: true
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecSuccess,
           let data = result as? Data,
           let url = String(data: data, encoding: .utf8) {
            return url
        }
        
        return nil
    }
    
    func getClientId() -> String {
        return clientId
    }
    
    // MARK: - Local HTTP Server for OAuth Callback
    
    private func startLocalServer() {
        let port: UInt16 = 8080
        
        do {
            listener = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: port)!)
        } catch {
            errorMessage = "Failed to create listener: \(error.localizedDescription)"
            return
        }
        
        listener?.newConnectionHandler = { [weak self] connection in
            self?.handleConnection(connection)
        }
        
        listener?.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                print("OAuth callback server listening on port \(port)")
            case .failed(let error):
                DispatchQueue.main.async {
                    self?.errorMessage = "Server failed: \(error.localizedDescription)"
                }
            default:
                break
            }
        }
        
        listener?.start(queue: .global())
    }
    
    private func handleConnection(_ connection: NWConnection) {
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                self.receiveRequest(connection)
            case .failed(_):
                connection.cancel()
            default:
                break
            }
        }
        
        connection.start(queue: .global())
    }
    
    private func receiveRequest(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, _, error in
            if let data = data, let request = String(data: data, encoding: .utf8) {
                self?.processOAuthCallback(request: request, connection: connection)
            } else {
                connection.cancel()
            }
        }
    }
    
    private func processOAuthCallback(request: String, connection: NWConnection) {
        // Parse the HTTP request for the OAuth callback
        let lines = request.components(separatedBy: "\n")
        guard let firstLine = lines.first,
              firstLine.contains("/oauth/callback") else {
            sendResponse(connection: connection, statusCode: "404 Not Found", body: "Not Found")
            return
        }
        
        // Extract query parameters
        let parts = firstLine.components(separatedBy: " ")
        guard parts.count >= 2,
              let url = URL(string: "http://localhost" + parts[1]) else {
            sendResponse(connection: connection, statusCode: "400 Bad Request", body: "Invalid request")
            return
        }
        
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        
        if let error = queryItems?.first(where: { $0.name == "error" })?.value {
            DispatchQueue.main.async {
                self.errorMessage = "OAuth error: \(error)"
                self.stopLocalServer()
            }
            sendResponse(connection: connection, statusCode: "400 Bad Request", body: "OAuth Error: \(error)")
            return
        }
        
        guard let code = queryItems?.first(where: { $0.name == "code" })?.value else {
            DispatchQueue.main.async {
                self.errorMessage = "No authorization code received"
                self.stopLocalServer()
            }
            sendResponse(connection: connection, statusCode: "400 Bad Request", body: "No authorization code")
            return
        }
        
                            // Send success response to browser
                    sendResponse(connection: connection, statusCode: "200 OK", body: """
                        <!DOCTYPE html>
                        <html>
                        <head>
                            <title>Authentication Successful</title>
                            <meta charset="utf-8">
                            <meta name="viewport" content="width=device-width, initial-scale=1">
                            <style>
                                * {
                                    margin: 0;
                                    padding: 0;
                                    box-sizing: border-box;
                                }
                                body { 
                                    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', system-ui, sans-serif; 
                                    background: white;
                                    min-height: 100vh;
                                    display: flex;
                                    align-items: center;
                                    justify-content: center;
                                    color: #000;
                                }
                                .container { 
                                    max-width: 480px; 
                                    width: 90%;
                                    background: white; 
                                    padding: 48px 40px; 
                                    border: 1px solid #e0e0e0;
                                    border-radius: 8px; 
                                    text-align: center;
                                    position: relative;
                                }
                                .header {
                                    margin-bottom: 32px;
                                }
                                .logos {
                                    display: flex;
                                    align-items: center;
                                    justify-content: center;
                                    gap: 20px;
                                    margin-bottom: 24px;
                                }
                                .logo {
                                    width: 48px;
                                    height: 48px;
                                    border-radius: 8px;
                                }
                                .connector {
                                    color: #64748b;
                                    font-size: 20px;
                                    font-weight: 300;
                                }
                                .success-icon {
                                    width: 64px;
                                    height: 64px;
                                    background: #10b981;
                                    border-radius: 50%;
                                    display: flex;
                                    align-items: center;
                                    justify-content: center;
                                    margin: 0 auto 24px;
                                    color: white;
                                    font-size: 28px;
                                }
                                .title {
                                    color: #1f2937;
                                    font-size: 28px;
                                    font-weight: 600;
                                    margin-bottom: 12px;
                                    line-height: 1.3;
                                }
                                .subtitle {
                                    color: #6b7280;
                                    font-size: 16px;
                                    margin-bottom: 32px;
                                    line-height: 1.5;
                                }
                                .button {
                                    background: #000;
                                    color: white;
                                    border: none;
                                    padding: 14px 32px;
                                    border-radius: 8px;
                                    font-size: 16px;
                                    font-weight: 500;
                                    cursor: pointer;
                                    transition: all 0.2s ease;
                                    text-decoration: none;
                                    display: inline-block;
                                    margin: 8px;
                                }
                                .button:hover {
                                    background: #374151;
                                }
                                .button.secondary {
                                    background: transparent;
                                    color: #6b7280;
                                    border: 1px solid #d1d5db;
                                }
                                .button.secondary:hover {
                                    background: #f9fafb;
                                    color: #374151;
                                }
                                .footer {
                                    margin-top: 32px;
                                    padding-top: 24px;
                                    border-top: 1px solid #e5e7eb;
                                    color: #9ca3af;
                                    font-size: 14px;
                                }
                                .auto-close {
                                    color: #10b981;
                                    font-weight: 500;
                                }
                            </style>
                        </head>
                        <body>
                            <div class="container">
                                <div class="header">
                                                                    <div class="logos">
                                    <svg class="logo" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128"><defs><style>.cls-1{fill:#5abfc1;}.cls-2{fill:#ed6c17;}.cls-3{fill:#c5d31e;}.cls-4{fill:#d72f88;}</style></defs><polygon class="cls-2" points="25.17 77.5 26.21 79.87 45.35 36.36 56.33 61.4 63.13 45.88 49.39 12.74 40.89 12.74 18.95 63.32 25.17 77.5"/><polygon class="cls-4" points="59.13 67.87 64.35 79.51 83.37 36.44 93.93 61.18 100.62 45.3 100.87 44.71 87.59 12.74 79.07 12.74 57.45 64.12 59.13 67.87"/><polygon class="cls-1" points="102.01 47.22 83.38 91.57 72.16 66.55 66.94 78.19 65.26 81.94 79.07 115.26 87.59 115.26 109.05 63.72 102.01 47.22"/><polygon class="cls-3" points="56.33 66.6 45.34 91.65 34.28 66.44 28.18 80.19 26.92 83.03 40.89 115.26 49.39 115.26 63.13 82.12 56.33 66.6"/></svg>
                                    <div class="connector">×</div>
                                    <svg class="logo" viewBox="0 0 100 100" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M6.017 4.313l55.333 -4.087c6.797 -0.583 8.543 -0.19 12.817 2.917l17.663 12.443c2.913 2.14 3.883 2.723 3.883 5.053v68.243c0 4.277 -1.553 6.807 -6.99 7.193L24.467 99.967c-4.08 0.193 -6.023 -0.39 -8.16 -3.113L3.3 79.94c-2.333 -3.113 -3.3 -5.443 -3.3 -8.167V11.113c0 -3.497 1.553 -6.413 6.017 -6.8z" fill="#fff"/><path fill-rule="evenodd" clip-rule="evenodd" d="M61.35 0.227l-55.333 4.087C1.553 4.7 0 7.617 0 11.113v60.66c0 2.723 0.967 5.053 3.3 8.167l13.007 16.913c2.137 2.723 4.08 3.307 8.16 3.113l64.257 -3.89c5.433 -0.387 6.99 -2.917 6.99 -7.193V20.64c0 -2.21 -0.873 -2.847 -3.443 -4.733L74.167 3.143c-4.273 -3.107 -6.02 -3.5 -12.817 -2.917zM25.92 19.523c-5.247 0.353 -6.437 0.433 -9.417 -1.99L8.927 11.507c-0.77 -0.78 -0.383 -1.753 1.557 -1.947l53.193 -3.887c4.467 -0.39 6.793 1.167 8.54 2.527l9.123 6.61c0.39 0.197 1.36 1.36 0.193 1.36l-54.933 3.307 -0.68 0.047zM19.803 88.3V30.367c0 -2.53 0.777 -3.697 3.103 -3.893L86 22.78c2.14 -0.193 3.107 1.167 3.107 3.693v57.547c0 2.53 -0.39 4.67 -3.883 4.863l-60.377 3.5c-3.493 0.193 -5.043 -0.97 -5.043 -4.083zm59.6 -54.827c0.387 1.75 0 3.5 -1.75 3.7l-2.91 0.577v42.773c-2.527 1.36 -4.853 2.137 -6.797 2.137 -3.107 0 -3.883 -0.973 -6.21 -3.887l-19.03 -29.94v28.967l6.02 1.363s0 3.5 -4.857 3.5l-13.39 0.777c-0.39 -0.78 0 -2.723 1.357 -3.11l3.497 -0.97v-38.3L30.48 40.667c-0.39 -1.75 0.58 -4.277 3.3 -4.473l14.367 -0.967 19.8 30.327v-26.83l-5.047 -0.58c-0.39 -2.143 1.163 -3.7 3.103 -3.89l13.4 -0.78z" fill="#000"/></svg>
                                </div>
                                </div>
                                
                                <div class="success-icon">✓</div>
                                
                                <h1 class="title">Authentication Successful!</h1>
                                <p class="subtitle">Your Notion workspace is now connected to Claude Desktop via MirrorWeb's enterprise integration.</p>
                                
                                <div>
                                    <button class="button" onclick="requestClose()">Close Window</button>
                                    <button class="button secondary" onclick="requestClose()">Return to App</button>
                                </div>
                                
                                <div class="footer">
                                    <p>Window will <span class="auto-close">automatically close</span> in <span id="countdown">10</span> seconds</p>
                                </div>
                            </div>
                            
                            <script>
                                let countdown = 10;
                                const countdownElement = document.getElementById('countdown');
                                
                                const timer = setInterval(() => {
                                    countdown--;
                                    countdownElement.textContent = countdown;
                                    
                                    if (countdown <= 0) {
                                        clearInterval(timer);
                                        requestClose();
                                    }
                                }, 1000);
                                
                                function requestClose() {
                                    console.log('Close requested');
                                    
                                    // Update the UI to show completion
                                    document.body.innerHTML = `
                                        <div style="display: flex; align-items: center; justify-content: center; min-height: 100vh; font-family: system-ui;">
                                            <div style="text-align: center; padding: 50px;">
                                                <div style="width: 64px; height: 64px; background: #10b981; border-radius: 50%; display: flex; align-items: center; justify-content: center; margin: 0 auto 24px; color: white; font-size: 28px;">✓</div>
                                                <h2 style="color: #1f2937; margin-bottom: 12px;">Authentication Complete!</h2>
                                                <p style="color: #6b7280; margin-bottom: 24px;">You can safely close this window.</p>
                                            </div>
                                        </div>
                                    `;
                                    
                                    // Make a request to signal the app that user wants to close
                                    fetch('/oauth/close', { method: 'POST' }).catch(() => {
                                        // Ignore errors - the app might close the server
                                    });
                                    
                                    // Try to close after a short delay
                                    setTimeout(() => {
                                        try {
                                            window.close();
                                        } catch(e) {
                                            console.log('Close not permitted by browser security');
                                        }
                                    }, 1000);
                                }
                            </script>
                        </body>
                        </html>
                    """)
        
        // Process the authorization code
        DispatchQueue.main.async {
            self.callbackReceived = true
            self.stopLocalServer()
            self.exchangeCodeForTokens(authorizationCode: code)
        }
    }
    
    private func sendResponse(connection: NWConnection, statusCode: String, body: String) {
        let response = """
            HTTP/1.1 \(statusCode)\r
            Content-Type: text/html\r
            Content-Length: \(body.utf8.count)\r
            Connection: close\r
            \r
            \(body)
            """
        
        let data = response.data(using: .utf8)!
        connection.send(content: data, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
    
    private func stopLocalServer() {
        listener?.cancel()
        listener = nil
    }
}

// MARK: - ASWebAuthenticationPresentationContextProviding
extension OAuthManager: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        return NSApplication.shared.windows.first ?? ASPresentationAnchor()
    }
}