# MirrorWeb Notion Configurator

A native Mac app for configuring Notion OAuth credentials in Claude Desktop automatically.

## Overview

This Mac app provides a user-friendly interface for:
- Authenticating with your Notion organization via OAuth
- Securely storing credentials in macOS Keychain
- Automatically updating Claude Desktop configuration
- Professional MirrorWeb and Notion branding

## Features

- **Native macOS Experience**: Built with Swift and SwiftUI
- **Secure OAuth Flow**: Uses ASWebAuthenticationSession for secure authentication
- **Keychain Integration**: Credentials stored securely in macOS Keychain
- **Auto-Configuration**: Automatically updates Claude Desktop config
- **Corporate Ready**: Code signing and notarization for corporate deployment
- **Professional UI**: MirrorWeb branding with clean, modern interface

## Prerequisites

### For Development
- macOS 12.0 or later
- Xcode 15.0 or later
- Apple Developer Account for code signing
- Notion Connected App configured

### For Users
- macOS 12.0 or later
- Claude Desktop installed
- Access to your Notion organization

## Setup

### 1. Notion Connected App Configuration

Create a new Connected App in your Notion org:

1. Go to Setup → App Manager → New Connected App
2. Configure basic information:
   - **Connected App Name**: `MirrorWeb Claude Desktop Configurator`
   - **API Name**: `MirrorWeb_Claude_Desktop_Configurator`
   - **Contact Email**: Your admin email

3. Configure OAuth Settings:
   - ✅ **Enable OAuth Settings**
   - **Callback URL**: `http://localhost:8080/oauth/callback`
   - **Selected OAuth Scopes**:
     - Full access (full)
     - Perform requests on your behalf at any time (refresh_token, offline_access)

4. Save and note the **Consumer Key** (Client ID) and **Consumer Secret**

### 2. Development Setup

1. Clone the repository
2. Open `NotionConfigurator.xcodeproj` in Xcode
3. Update the following in `OAuthManager.swift`:
   - Replace `YOUR_CLIENT_ID` with your Connected App's Consumer Key
   - Update `notionBaseURL` if needed

4. Configure code signing:
   - Set your Development Team in project settings
   - Configure signing certificates and provisioning profiles

### 3. GitHub Secrets Configuration

For automated builds and code signing, configure these secrets in your GitHub repository:

#### Code Signing
- `DEVELOPER_CERTIFICATE_BASE64`: Base64-encoded .p12 developer certificate
- `DEVELOPER_CERTIFICATE_PASSWORD`: Password for the .p12 certificate
- `PROVISIONING_PROFILE_BASE64`: Base64-encoded provisioning profile
- `DEVELOPMENT_TEAM`: Your Apple Developer Team ID
- `CODE_SIGN_IDENTITY`: Signing identity (e.g., "Developer ID Application: Your Name")
- `PROVISIONING_PROFILE_NAME`: Name of your provisioning profile

#### Notarization
- `NOTARIZATION_USERNAME`: Apple ID for notarization
- `NOTARIZATION_PASSWORD`: App-specific password for notarization
- `KEYCHAIN_PASSWORD`: Password for temporary build keychain

#### Notion Configuration
- `NOTION_CLIENT_ID`: Your Notion Connected App Consumer Key
- `NOTION_CLIENT_SECRET`: Your Notion Connected App Consumer Secret

## Building

### Local Development Build

```bash
# Build the Mac app locally
./scripts/build-mac-app.sh
```

### Production Build with PKG

```bash
# Build both the MCP server and Mac app as a PKG installer
./scripts/build-pkg-local.sh
```

### GitHub Actions Build

Push to the main branch or create a tag starting with `v` to trigger the automated build:

```bash
git tag v1.0.0
git push origin v1.0.0
```

## Distribution

### Via PKG Installer
The app is included in the main PKG installer and will be installed to `/Applications/MirrorWeb Notion Configurator.app`.

### Manual Installation
1. Download the signed `.app` from GitHub releases
2. Move to `/Applications/`
3. Run the app to configure Notion credentials

## Usage

### For End Users

1. **Install**: The app is installed automatically with the PKG installer
2. **Launch**: Double-click the app in Applications folder
3. **Authenticate**: Click "Connect to Notion" and log in
4. **Configure**: The app automatically updates Claude Desktop configuration
5. **Complete**: Restart Claude Desktop and start using Notion commands

### User Experience Flow

1. **Welcome Screen**: Professional branded interface
2. **OAuth Authentication**: Secure browser-based login
3. **Token Exchange**: Automatic credential handling
4. **Configuration**: Updates Claude Desktop config automatically
5. **Success**: Confirmation and next steps

## Security

- **OAuth 2.0**: Industry-standard authentication flow
- **Keychain Storage**: Credentials stored in macOS Keychain
- **Code Signing**: App is signed with Apple Developer certificate
- **Notarization**: App is notarized by Apple for Gatekeeper
- **Sandboxing**: App runs in macOS sandbox for security
- **No Root Required**: Runs with standard user permissions

## Troubleshooting

### Common Issues

**"App can't be opened because it's from an unidentified developer"**
- Ensure the app is properly code signed and notarized
- In System Preferences → Security & Privacy, allow the app

**OAuth authentication fails**
- Check Notion Connected App configuration
- Verify callback URL matches exactly
- Ensure user has appropriate permissions

**Claude Desktop config not updating**
- Check file permissions on `~/Library/Application Support/Claude/`
- Verify Claude Desktop is not running during configuration
- Manual config path: `~/Library/Application Support/Claude/claude_desktop_config.json`

### Debug Mode

Set environment variable for detailed logging:
```bash
NOTION_DEBUG=true /Applications/MirrorWeb\ Notion\ Configurator.app/Contents/MacOS/NotionConfigurator
```

## Architecture

### Components

- **NotionConfiguratorApp**: Main app entry point
- **ContentView**: Main view controller
- **AuthenticationView**: OAuth login interface  
- **SuccessView**: Configuration completion interface
- **OAuthManager**: Handles Notion OAuth flow
- **ConfigManager**: Updates Claude Desktop configuration

### OAuth Flow

1. App generates authorization URL with PKCE
2. ASWebAuthenticationSession opens Notion login
3. User authenticates and grants permissions
4. Notion redirects with authorization code
5. App exchanges code for access and refresh tokens
6. Tokens stored securely in Keychain
7. Claude Desktop config updated with credentials

### File Structure

```
NotionConfigurator/
├── NotionConfigurator.xcodeproj/     # Xcode project
├── NotionConfigurator/               # Source code
│   ├── NotionConfiguratorApp.swift  # App entry point
│   ├── ContentView.swift                # Main view
│   ├── AuthenticationView.swift         # OAuth interface
│   ├── SuccessView.swift                # Success screen
│   ├── OAuthManager.swift               # OAuth handling
│   ├── ConfigManager.swift              # Config management
│   ├── Assets.xcassets/                 # App icons and assets
│   ├── Info.plist                       # App configuration
│   └── NotionConfigurator.entitlements # Security entitlements
└── README.md                            # This file
```

## Development Notes

### Adding Brand Assets

1. Add MirrorWeb logo assets to `Assets.xcassets/`
2. Download Notion logos from: https://www.notion.com/news/media-collection/company-logos-and-video/
3. Update `AuthenticationView.swift` to use actual logo assets
4. Follow MirrorWeb brand guidelines for colors and styling

### Customization

- **Branding**: Update colors, logos, and text in SwiftUI views
- **OAuth Config**: Modify `OAuthManager.swift` for different Notion orgs
- **UI Flow**: Customize user experience in view files
- **Configuration**: Extend `ConfigManager.swift` for additional settings

## License

Copyright © 2024 MirrorWeb. All rights reserved.