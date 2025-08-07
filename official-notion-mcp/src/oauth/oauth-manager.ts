import { randomBytes } from 'node:crypto'
import fs from 'node:fs/promises'
import path from 'node:path'
import { URLSearchParams } from 'node:url'

export interface OAuthConfig {
  clientId: string
  clientSecret: string
  redirectUri: string
  scopes?: string[]
  tokenStorePath?: string
  authorizationUrl?: string  // Custom authorization URL
  tokenUrl?: string          // Custom token URL
}

export interface OAuthTokens {
  access_token: string
  token_type: string
  expires_in?: number
  refresh_token?: string
  scope?: string
  expires_at?: number // computed field
}

export interface OAuthState {
  state: string
  verifier?: string
  redirectUri: string
  timestamp: number
}

export class OAuthManager {
  private config: OAuthConfig
  private tokens: OAuthTokens | null = null
  private tokenStorePath: string

  constructor(config: OAuthConfig) {
    this.config = {
      scopes: [],
      tokenStorePath: path.join(process.env.HOME || '/tmp', '.notion-mcp', 'tokens.json'),
      authorizationUrl: 'https://api.notion.com/v1/oauth/authorize',
      tokenUrl: 'https://api.notion.com/v1/oauth/token',
      ...config
    }
    this.tokenStorePath = this.config.tokenStorePath!
  }

  /**
   * Generate authorization URL for OAuth flow
   */
  generateAuthUrl(state?: string): { url: string; state: string } {
    const authState = state || randomBytes(32).toString('hex')
    
    const params = new URLSearchParams({
      client_id: this.config.clientId,
      redirect_uri: this.config.redirectUri,
      response_type: 'code',
      owner: 'user',
      state: authState,
    })

    if (this.config.scopes && this.config.scopes.length > 0) {
      params.append('scope', this.config.scopes.join(' '))
    }

    const url = `${this.config.authorizationUrl}?${params.toString()}`
    
    return { url, state: authState }
  }

  /**
   * Exchange authorization code for tokens
   */
  async exchangeCodeForTokens(code: string, state?: string): Promise<OAuthTokens> {
    const tokenUrl = this.config.tokenUrl!
    
    const body = new URLSearchParams({
      grant_type: 'authorization_code',
      client_id: this.config.clientId,
      client_secret: this.config.clientSecret,
      code,
      redirect_uri: this.config.redirectUri,
    })

    const response = await fetch(tokenUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept': 'application/json',
      },
      body: body.toString(),
    })

    if (!response.ok) {
      const errorText = await response.text()
      throw new Error(`Token exchange failed: ${response.status} ${errorText}`)
    }

    const tokens = await response.json() as OAuthTokens
    
    // Add computed expiration timestamp
    if (tokens.expires_in) {
      tokens.expires_at = Date.now() + (tokens.expires_in * 1000)
    }

    this.tokens = tokens
    await this.saveTokens()
    
    return tokens
  }

  /**
   * Refresh access token using refresh token
   */
  async refreshAccessToken(): Promise<OAuthTokens> {
    if (!this.tokens?.refresh_token) {
      throw new Error('No refresh token available')
    }

    const tokenUrl = this.config.tokenUrl!
    
    const body = new URLSearchParams({
      grant_type: 'refresh_token',
      client_id: this.config.clientId,
      client_secret: this.config.clientSecret,
      refresh_token: this.tokens.refresh_token,
    })

    const response = await fetch(tokenUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept': 'application/json',
      },
      body: body.toString(),
    })

    if (!response.ok) {
      const errorText = await response.text()
      throw new Error(`Token refresh failed: ${response.status} ${errorText}`)
    }

    const newTokens = await response.json() as OAuthTokens
    
    // Add computed expiration timestamp
    if (newTokens.expires_in) {
      newTokens.expires_at = Date.now() + (newTokens.expires_in * 1000)
    }

    // Preserve refresh token if not returned (some OAuth implementations do this)
    if (!newTokens.refresh_token && this.tokens.refresh_token) {
      newTokens.refresh_token = this.tokens.refresh_token
    }

    this.tokens = newTokens
    await this.saveTokens()
    
    return newTokens
  }

  /**
   * Get current valid access token (refreshing if necessary)
   */
  async getValidAccessToken(): Promise<string> {
    if (!this.tokens) {
      await this.loadTokens()
    }

    if (!this.tokens) {
      throw new Error('No tokens available. Please complete OAuth flow first.')
    }

    // Check if token is expired (with 5 minute buffer)
    const expirationBuffer = 5 * 60 * 1000 // 5 minutes
    if (this.tokens.expires_at && (this.tokens.expires_at - expirationBuffer) <= Date.now()) {
      console.log('Access token expired, refreshing...')
      await this.refreshAccessToken()
    }

    return this.tokens!.access_token
  }

  /**
   * Get OAuth headers for API requests
   */
  async getAuthHeaders(): Promise<Record<string, string>> {
    const accessToken = await this.getValidAccessToken()
    
    return {
      'Authorization': `Bearer ${accessToken}`,
      'Notion-Version': '2022-06-28',
    }
  }

  /**
   * Check if we have valid tokens
   */
  async hasValidTokens(): Promise<boolean> {
    try {
      await this.getValidAccessToken()
      return true
    } catch {
      return false
    }
  }

  /**
   * Clear stored tokens
   */
  async clearTokens(): Promise<void> {
    this.tokens = null
    try {
      await fs.unlink(this.tokenStorePath)
    } catch (error) {
      // Ignore if file doesn't exist
      if ((error as any).code !== 'ENOENT') {
        throw error
      }
    }
  }

  /**
   * Save tokens to storage
   */
  private async saveTokens(): Promise<void> {
    if (!this.tokens) return

    try {
      await fs.mkdir(path.dirname(this.tokenStorePath), { recursive: true })
      await fs.writeFile(this.tokenStorePath, JSON.stringify(this.tokens, null, 2))
      // Set restrictive permissions on token file
      await fs.chmod(this.tokenStorePath, 0o600)
    } catch (error) {
      console.error('Failed to save tokens:', error)
      throw error
    }
  }

  /**
   * Load tokens from storage
   */
  private async loadTokens(): Promise<void> {
    try {
      const tokenData = await fs.readFile(this.tokenStorePath, 'utf-8')
      this.tokens = JSON.parse(tokenData)
    } catch (error) {
      if ((error as any).code !== 'ENOENT') {
        console.error('Failed to load tokens:', error)
      }
      // If file doesn't exist, tokens remain null
    }
  }

  /**
   * Get current tokens (for debugging/testing)
   */
  getCurrentTokens(): OAuthTokens | null {
    return this.tokens
  }
}