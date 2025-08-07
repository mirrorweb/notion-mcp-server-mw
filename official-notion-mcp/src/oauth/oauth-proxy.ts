import { MCPProxy } from '../openapi-mcp-server/mcp/proxy'
import { OAuthManager, OAuthConfig } from './oauth-manager'
import { OpenAPIV3 } from 'openapi-types'

/**
 * OAuth-enabled wrapper for MCPProxy that automatically handles token refresh
 * and provides backward compatibility with existing authentication methods.
 */
export class OAuthMCPProxy extends MCPProxy {
  private oauthManager: OAuthManager | null = null

  constructor(name: string, openApiSpec: OpenAPIV3.Document, oauthConfig?: OAuthConfig) {
    // Initialize the parent class first
    super(name, openApiSpec)

    if (oauthConfig) {
      this.oauthManager = new OAuthManager(oauthConfig)
    }

    // Override the parseHeadersFromEnv method to include OAuth support
    this.overrideParseHeadersFromEnv()
  }

  /**
   * Override the parseHeadersFromEnv method to support OAuth
   * Since the original method is private, we'll override it using any casting
   */
  private overrideParseHeadersFromEnv(): void {
    // Store reference to original implementation
    const originalParseHeaders = () => {
      // Fallback to environment variable parsing
      const headersJson = process.env.OPENAPI_MCP_HEADERS
      if (headersJson) {
        try {
          const headers = JSON.parse(headersJson)
          if (typeof headers === 'object' && headers !== null && Object.keys(headers).length > 0) {
            return headers
          }
        } catch (error) {
          console.warn('Failed to parse OPENAPI_MCP_HEADERS environment variable:', error)
        }
      }

      // Try NOTION_TOKEN
      const notionToken = process.env.NOTION_TOKEN
      if (notionToken) {
        return {
          'Authorization': `Bearer ${notionToken}`,
          'Notion-Version': '2022-06-28'
        }
      }

      return {}
    }
    
    // Override the private method using any casting
    ;(this as any).parseHeadersFromEnv = async (): Promise<Record<string, string>> => {
      // First try OAuth if configured and we have tokens
      if (this.oauthManager) {
        try {
          const hasTokens = await this.oauthManager.hasValidTokens()
          if (hasTokens) {
            console.log('Using OAuth authentication')
            return await this.oauthManager.getAuthHeaders()
          }
        } catch (error) {
          console.warn('OAuth authentication failed, falling back to environment variables:', error)
        }
      }

      // Fall back to original behavior
      return originalParseHeaders()
    }
  }

  /**
   * Initialize OAuth flow
   */
  generateOAuthUrl(state?: string): { url: string; state: string } | null {
    if (!this.oauthManager) {
      return null
    }
    return this.oauthManager.generateAuthUrl(state)
  }

  /**
   * Complete OAuth flow with authorization code
   */
  async completeOAuthFlow(code: string, state?: string): Promise<boolean> {
    if (!this.oauthManager) {
      throw new Error('OAuth not configured')
    }

    try {
      await this.oauthManager.exchangeCodeForTokens(code, state)
      console.log('OAuth flow completed successfully')
      return true
    } catch (error) {
      console.error('OAuth flow failed:', error)
      return false
    }
  }

  /**
   * Check if OAuth is configured and tokens are available
   */
  async isOAuthAuthenticated(): Promise<boolean> {
    if (!this.oauthManager) {
      return false
    }
    return await this.oauthManager.hasValidTokens()
  }

  /**
   * Clear OAuth tokens
   */
  async clearOAuthTokens(): Promise<void> {
    if (this.oauthManager) {
      await this.oauthManager.clearTokens()
    }
  }

  /**
   * Get OAuth manager instance (for advanced usage)
   */
  getOAuthManager(): OAuthManager | null {
    return this.oauthManager
  }

  /**
   * Check what authentication method is currently being used
   */
  async getAuthenticationMethod(): Promise<'oauth' | 'notion_token' | 'openapi_headers' | 'none'> {
    // Check OAuth first
    if (this.oauthManager && await this.oauthManager.hasValidTokens()) {
      return 'oauth'
    }

    // Check environment variables
    if (process.env.OPENAPI_MCP_HEADERS) {
      try {
        const headers = JSON.parse(process.env.OPENAPI_MCP_HEADERS)
        if (typeof headers === 'object' && headers !== null && Object.keys(headers).length > 0) {
          return 'openapi_headers'
        }
      } catch {
        // Continue to next check
      }
    }

    if (process.env.NOTION_TOKEN) {
      return 'notion_token'
    }

    return 'none'
  }
}

/**
 * Factory function to create OAuth-enabled MCP proxy based on environment
 */
export function createOAuthMCPProxy(
  name: string, 
  openApiSpec: OpenAPIV3.Document,
  oauthConfig?: OAuthConfig
): OAuthMCPProxy {
  return new OAuthMCPProxy(name, openApiSpec, oauthConfig)
}

/**
 * Helper function to get OAuth config from environment variables
 */
export function getOAuthConfigFromEnv(): OAuthConfig | null {
  const clientId = process.env.NOTION_CLIENT_ID
  const clientSecret = process.env.NOTION_CLIENT_SECRET
  const redirectUri = process.env.NOTION_REDIRECT_URI || 'http://localhost:3000/oauth/callback'

  if (!clientId || !clientSecret) {
    return null
  }

  const config: OAuthConfig = {
    clientId,
    clientSecret,
    redirectUri,
    scopes: process.env.NOTION_SCOPES?.split(',').map(s => s.trim()) || [],
  }

  if (process.env.NOTION_TOKEN_STORE_PATH) {
    config.tokenStorePath = process.env.NOTION_TOKEN_STORE_PATH
  }

  if (process.env.NOTION_AUTHORIZATION_URL) {
    config.authorizationUrl = process.env.NOTION_AUTHORIZATION_URL
  }

  if (process.env.NOTION_TOKEN_URL) {
    config.tokenUrl = process.env.NOTION_TOKEN_URL
  }

  return config
}