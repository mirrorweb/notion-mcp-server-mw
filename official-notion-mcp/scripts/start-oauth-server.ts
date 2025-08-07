/**
 * OAuth-enabled entry point for Notion MCP Server
 * 
 * This script provides the same functionality as the original start-server.ts
 * but with additional OAuth 2.0 authentication support.
 * 
 * For backward compatibility, it falls back to the original authentication
 * methods (NOTION_TOKEN, OPENAPI_MCP_HEADERS) when OAuth is not configured.
 */

import { startOAuthServer } from '../src/oauth/oauth-server.js'

// Explicitly pass process.argv to ensure correct parsing
startOAuthServer(process.argv).catch(error => {
  console.error('Failed to start OAuth-enabled MCP server:', error)
  process.exit(1)
})