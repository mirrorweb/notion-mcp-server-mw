/**
 * OAuth 2.0 Authentication Module for Notion MCP Server
 * 
 * This module provides OAuth 2.0 authentication capabilities for the Notion MCP Server
 * while maintaining backward compatibility with existing authentication methods.
 * 
 * Key Features:
 * - Complete OAuth 2.0 flow implementation
 * - Automatic token refresh
 * - Secure token storage
 * - Fallback to existing authentication methods
 * - Minimal changes to official codebase
 * 
 * Usage:
 * ```typescript
 * import { OAuthManager, createOAuthMCPProxy } from './oauth'
 * 
 * // Create OAuth-enabled proxy
 * const proxy = createOAuthMCPProxy('Notion API', openApiSpec, {
 *   clientId: 'your_client_id',
 *   clientSecret: 'your_client_secret',
 *   redirectUri: 'http://localhost:3000/oauth/callback'
 * })
 * ```
 */

export { OAuthManager } from './oauth-manager'
export type { OAuthConfig, OAuthTokens, OAuthState } from './oauth-manager'

export { OAuthMCPProxy, createOAuthMCPProxy, getOAuthConfigFromEnv } from './oauth-proxy'

export { startOAuthServer } from './oauth-server'