# OAuth 2.0 Authentication for Notion MCP Server

This document describes the OAuth 2.0 authentication implementation for the Notion MCP Server. This implementation provides enterprise-grade authentication while maintaining full backward compatibility with existing authentication methods.

## Overview

The OAuth implementation extends the official Notion MCP Server with OAuth 2.0 support through a **wrapper approach** that:

- ✅ **Minimal changes** to official codebase - easy to keep in sync with upstream
- ✅ **Backward compatible** - existing NOTION_TOKEN and OPENAPI_MCP_HEADERS still work
- ✅ **Automatic token refresh** - handles expired tokens seamlessly
- ✅ **Secure token storage** - tokens stored with proper file permissions
- ✅ **HTTP endpoints** for OAuth flow management
- ✅ **Enterprise ready** - designed for deployment via MDM systems

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    OAuth Layer (New)                        │
├─────────────────────────────────────────────────────────────┤
│  OAuthManager  │  OAuthMCPProxy  │  OAuth HTTP Endpoints   │
├─────────────────────────────────────────────────────────────┤
│               Official Notion MCP Server                    │
│                    (Unchanged)                              │
└─────────────────────────────────────────────────────────────┘
```

### Key Components

1. **OAuthManager** (`src/oauth/oauth-manager.ts`)
   - Handles OAuth 2.0 flow (authorization, token exchange, refresh)
   - Secure token storage and retrieval
   - Automatic token expiration handling

2. **OAuthMCPProxy** (`src/oauth/oauth-proxy.ts`)
   - Wraps the original MCPProxy with OAuth support
   - Falls back to existing authentication methods
   - Transparent to the rest of the codebase

3. **OAuth Server** (`src/oauth/oauth-server.ts`)
   - Enhanced server with OAuth HTTP endpoints
   - Maintains compatibility with original server

## Quick Start

### 1. Set up Notion OAuth Application

1. Go to [https://www.notion.so/profile/integrations](https://www.notion.so/profile/integrations)
2. Create a new **Public Integration** (not Internal)
3. Configure the integration:
   - **Name**: Your application name
   - **Logo**: Optional logo
   - **Redirect URIs**: Add your callback URL (e.g., `http://localhost:3000/oauth/callback`)
4. Note down your **Client ID** and **Client Secret**

### 2. Environment Variables

```bash
# OAuth Configuration (Required for OAuth)
NOTION_CLIENT_ID=your_client_id_here
NOTION_CLIENT_SECRET=your_client_secret_here
NOTION_REDIRECT_URI=http://localhost:3000/oauth/callback

# Optional OAuth Configuration
NOTION_SCOPES=read,write  # Comma-separated scopes
NOTION_TOKEN_STORE_PATH=~/.notion-mcp/tokens.json

# Custom OAuth Endpoints (for enterprise/custom Notion setups)
NOTION_AUTHORIZATION_URL=https://api.notion.com/v1/oauth/authorize  # Default
NOTION_TOKEN_URL=https://api.notion.com/v1/oauth/token              # Default

# Backward Compatibility (still supported)
NOTION_TOKEN=ntn_****  # Simple integration token
OPENAPI_MCP_HEADERS={"Authorization": "Bearer ntn_****", "Notion-Version": "2022-06-28"}
```

### 3. Configure Claude Desktop

Add the following to your `claude_desktop_config.json` (macOS: `~/Library/Application Support/Claude/claude_desktop_config.json`):

**Option 1: Using OAuth (recommended for this implementation)**
```json
{
  "mcpServers": {
    "notionApi": {
      "command": "node",
      "args": ["/usr/local/lib/notion-mcp-server/bin/oauth-cli.mjs", "--enable-oauth"],
      "env": {
        "NOTION_CLIENT_ID": "your_notion_client_id_here",
        "NOTION_CLIENT_SECRET": "your_notion_client_secret_here",
        "NOTION_REDIRECT_URI": "http://localhost:8080/oauth/callback",
        "NOTION_SCOPES": "read,write"
      }
    }
  }
}
```

**Option 2: Using local development path (for testing)**
```json
{
  "mcpServers": {
    "notionApi": {
      "command": "node",
      "args": ["/path/to/notion-mcp-server/bin/oauth-cli.mjs", "--enable-oauth"],
      "env": {
        "NOTION_CLIENT_ID": "your_notion_client_id_here",
        "NOTION_CLIENT_SECRET": "your_notion_client_secret_here",
        "NOTION_REDIRECT_URI": "http://localhost:8080/oauth/callback",
        "NOTION_SCOPES": "read,write"
      }
    }
  }
}
```

**Note**: 
- Replace the credentials with your actual Notion OAuth application details
- The server name `notionApi` matches the official Notion MCP server convention
- The OAuth server will handle token management automatically once authentication is completed

### 4. Build and Run

```bash
# Build with OAuth support
npm run build:oauth

# Run with OAuth enabled
./bin/oauth-cli.mjs --transport http --enable-oauth

# Or using the standard CLI (falls back to env vars)
./bin/cli.mjs --transport http
```

### 5. Complete OAuth Flow

1. **Start Authorization**:
   ```bash
   curl http://localhost:3000/oauth/authorize
   ```
   
2. **Visit Authorization URL**: Open the returned URL in a browser

3. **Complete Flow**: After authorization, you'll be redirected to the callback URL

4. **Check Status**:
   ```bash
   curl http://localhost:3000/oauth/status
   ```

## Usage Examples

### Command Line Usage

```bash
# Standard server (supports all auth methods)
notion-mcp-server

# OAuth-enabled server with HTTP transport
notion-mcp-server-oauth --transport http --enable-oauth --port 3000

# OAuth with custom callback
NOTION_REDIRECT_URI=https://myapp.com/callback notion-mcp-server-oauth --enable-oauth
```

### Programmatic Usage

```typescript
import { createOAuthMCPProxy, getOAuthConfigFromEnv } from './src/oauth'

// Create OAuth-enabled proxy
const oauthConfig = getOAuthConfigFromEnv()
const proxy = createOAuthMCPProxy('Notion API', openApiSpec, oauthConfig)

// Check authentication status
const authMethod = await proxy.getAuthenticationMethod()
console.log('Using authentication:', authMethod) // 'oauth', 'notion_token', 'openapi_headers', or 'none'

// Manually trigger OAuth flow
const { url, state } = proxy.generateOAuthUrl()
console.log('Visit:', url)

// Complete OAuth flow
await proxy.completeOAuthFlow(authCode, state)
```

## HTTP API Endpoints

When running with `--transport http --enable-oauth`:

### OAuth Endpoints

- `GET /oauth/authorize` - Get authorization URL
- `GET /oauth/callback?code=...&state=...` - OAuth callback
- `GET /oauth/status` - Check authentication status
- `POST /oauth/logout` - Clear OAuth tokens

### Standard Endpoints

- `GET /health` - Health check with auth status
- `POST /mcp` - MCP protocol endpoint (requires bearer token)
- `GET /mcp` - MCP notifications
- `DELETE /mcp` - Session termination

### Example API Usage

```bash
# Get authorization URL
curl http://localhost:3000/oauth/authorize

# Check status
curl http://localhost:3000/oauth/status

# Use MCP endpoint (requires bearer token)
curl -H "Authorization: Bearer your-server-token" \
     -H "Content-Type: application/json" \
     -d '{"jsonrpc": "2.0", "method": "tools/list", "id": 1}' \
     http://localhost:3000/mcp
```

## Authentication Priority

The OAuth implementation follows this priority order:

1. **OAuth tokens** (if configured and valid)
2. **OPENAPI_MCP_HEADERS** environment variable
3. **NOTION_TOKEN** environment variable
4. **No authentication** (will fail API calls)

## Security Features

- **Secure Token Storage**: Tokens stored with 600 permissions (owner read/write only)
- **Automatic Token Refresh**: Handles token expiration transparently
- **Bearer Token Authentication**: HTTP endpoints require authentication
- **State Parameter**: CSRF protection for OAuth flow
- **Error Handling**: Graceful fallback to environment-based auth

## Enterprise Deployment

### PKG Installer Integration

The OAuth implementation is designed to work with the existing PKG installer:

1. **Pre-configure OAuth**: Set environment variables via MDM
2. **Deploy PKG**: Standard installation process
3. **Launch Configurator**: macOS app handles OAuth flow
4. **Automatic Configuration**: Claude Desktop config updated

### Environment Variables for MDM

```bash
# Set these via your MDM system
NOTION_CLIENT_ID=your_enterprise_client_id
NOTION_CLIENT_SECRET=your_enterprise_client_secret
NOTION_REDIRECT_URI=https://your-enterprise-callback.com/oauth/callback
```

## Troubleshooting

### Common Issues

1. **"OAuth not configured" error**
   - Ensure `NOTION_CLIENT_ID` and `NOTION_CLIENT_SECRET` are set
   - Check that you created a **Public Integration** in Notion

2. **"No refresh token available" error**
   - Complete the OAuth flow again
   - Ensure your integration has proper scopes

3. **Token refresh failures**
   - Check that your client secret is correct
   - Verify the stored tokens haven't been corrupted

### Debug Information

```bash
# Check authentication method being used
curl http://localhost:3000/health

# Check OAuth status
curl http://localhost:3000/oauth/status

# Clear tokens and start over
curl -X POST http://localhost:3000/oauth/logout
```

### Log Output

The server provides detailed logging:

```
Using OAuth authentication
OAuth flow completed successfully
Access token expired, refreshing...
OAuth authentication failed, falling back to environment variables
```

## Files Created

The OAuth implementation adds these files without modifying the original codebase:

```
src/oauth/
├── index.ts              # Main exports
├── oauth-manager.ts      # OAuth flow management
├── oauth-proxy.ts        # OAuth-aware MCP proxy
└── oauth-server.ts       # OAuth-enabled server

scripts/
├── start-oauth-server.ts # OAuth CLI entry point
└── build-oauth-cli.js    # OAuth build script

bin/
└── oauth-cli.mjs         # OAuth-enabled CLI (built)

OAUTH.md                  # This documentation
```

## Backward Compatibility

The OAuth implementation is **100% backward compatible**:

- Existing `NOTION_TOKEN` usage continues to work
- Original `bin/cli.mjs` unchanged
- All existing environment variables supported
- No changes to core MCP functionality

## Contributing

When contributing to the OAuth implementation:

1. **Keep changes minimal** - the goal is easy sync with upstream
2. **Maintain backward compatibility** - existing auth methods must work
3. **Add tests** for OAuth-specific functionality
4. **Update documentation** for any API changes

## License

Same as the original Notion MCP Server - MIT License.