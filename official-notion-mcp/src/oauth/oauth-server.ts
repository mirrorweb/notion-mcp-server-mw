import path from 'node:path'
import { fileURLToPath } from 'url'
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js'
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js'
import { isInitializeRequest } from '@modelcontextprotocol/sdk/types.js'
import { randomUUID, randomBytes } from 'node:crypto'
import express from 'express'

import { ValidationError } from '../init-server'
import { createOAuthMCPProxy, getOAuthConfigFromEnv } from './oauth-proxy'

/**
 * Enhanced server that supports OAuth authentication
 */
export async function startOAuthServer(args: string[] = process.argv) {
  const filename = fileURLToPath(import.meta.url)
  const directory = path.dirname(filename)
  // Handle both source and built paths
  let specPath = path.resolve(directory, '../../scripts/notion-openapi.json')
  // If running from built JS (from bin/), adjust path
  if (filename.includes('/bin/')) {
    specPath = path.resolve(directory, '../scripts/notion-openapi.json')
  }
  
  const baseUrl = process.env.BASE_URL ?? undefined

  // Parse command line arguments (same as original)
  function parseArgs() {
    const args = process.argv.slice(2);
    let transport = 'stdio'; // default
    let port = 3000;
    let authToken: string | undefined;
    let enableOAuth = false;

    for (let i = 0; i < args.length; i++) {
      if (args[i] === '--transport' && i + 1 < args.length) {
        transport = args[i + 1];
        i++; // skip next argument
      } else if (args[i] === '--port' && i + 1 < args.length) {
        port = parseInt(args[i + 1], 10);
        i++; // skip next argument
      } else if (args[i] === '--auth-token' && i + 1 < args.length) {
        authToken = args[i + 1];
        i++; // skip next argument
      } else if (args[i] === '--enable-oauth') {
        enableOAuth = true;
      } else if (args[i] === '--help' || args[i] === '-h') {
        console.log(`
Usage: notion-mcp-server [options]

Options:
  --transport <type>     Transport type: 'stdio' or 'http' (default: stdio)
  --port <number>        Port for HTTP server when using Streamable HTTP transport (default: 3000)
  --auth-token <token>   Bearer token for HTTP transport authentication (optional)
  --enable-oauth         Enable OAuth 2.0 authentication support
  --help, -h             Show this help message

Environment Variables:
  NOTION_TOKEN           Notion integration token (simple auth)
  OPENAPI_MCP_HEADERS    JSON string with Notion API headers (alternative)
  AUTH_TOKEN             Bearer token for HTTP transport authentication (alternative to --auth-token)
  
  OAuth Environment Variables (when --enable-oauth is used):
  NOTION_CLIENT_ID         OAuth client ID from Notion integration
  NOTION_CLIENT_SECRET     OAuth client secret from Notion integration
  NOTION_REDIRECT_URI      OAuth redirect URI (default: http://localhost:3000/oauth/callback)
  NOTION_SCOPES            Comma-separated list of OAuth scopes
  NOTION_TOKEN_STORE_PATH  Path to store OAuth tokens (default: ~/.notion-mcp/tokens.json)
  NOTION_AUTHORIZATION_URL Custom authorization URL (default: https://api.notion.com/v1/oauth/authorize)
  NOTION_TOKEN_URL         Custom token URL (default: https://api.notion.com/v1/oauth/token)

Examples:
  notion-mcp-server                                    # Use stdio transport (default)
  notion-mcp-server --transport stdio                  # Use stdio transport explicitly
  notion-mcp-server --transport http                   # Use Streamable HTTP transport on port 3000
  notion-mcp-server --transport http --port 8080       # Use Streamable HTTP transport on port 8080
  notion-mcp-server --transport http --enable-oauth    # Use HTTP transport with OAuth support
  notion-mcp-server --enable-oauth                     # Use stdio transport with OAuth support
`);
        process.exit(0);
      }
      // Ignore unrecognized arguments (like command name passed by Docker)
    }

    return { transport: transport.toLowerCase(), port, authToken, enableOAuth };
  }

  const options = parseArgs()
  const transport = options.transport

  // Load OAuth config if enabled
  const oauthConfig = options.enableOAuth ? getOAuthConfigFromEnv() : null
  
  if (options.enableOAuth && !oauthConfig) {
    console.warn('OAuth enabled but configuration not found. Please set NOTION_CLIENT_ID and NOTION_CLIENT_SECRET environment variables.')
    console.warn('Falling back to standard authentication methods.')
  }

  // Load OpenAPI spec
  const fs = await import('node:fs/promises')
  let openApiSpec
  try {
    const specContent = await fs.readFile(specPath, 'utf-8')
    openApiSpec = JSON.parse(specContent)
    
    // Override baseUrl if specified
    if (baseUrl) {
      openApiSpec.servers[0].url = baseUrl
    }
  } catch (error) {
    console.error('Failed to load OpenAPI specification:', error)
    process.exit(1)
  }

  if (transport === 'stdio') {
    // Use stdio transport (default)
    const proxy = createOAuthMCPProxy('Notion API', openApiSpec, oauthConfig || undefined)
    await proxy.connect(new StdioServerTransport())
    return proxy.getServer()
  } else if (transport === 'http') {
    // Use Streamable HTTP transport with OAuth support
    const app = express()
    app.use(express.json())

    // Generate or use provided auth token (from CLI arg or env var)
    const authToken = options.authToken || process.env.AUTH_TOKEN || randomBytes(32).toString('hex')
    if (!options.authToken && !process.env.AUTH_TOKEN) {
      console.log(`Generated auth token: ${authToken}`)
      console.log(`Use this token in the Authorization header: Bearer ${authToken}`)
    }

    // Create OAuth-enabled proxy
    const proxy = createOAuthMCPProxy('Notion API', openApiSpec, oauthConfig || undefined)

    // OAuth endpoints (if OAuth is enabled)
    if (oauthConfig) {
      // OAuth initiation endpoint
      app.get('/oauth/authorize', (req, res) => {
        const state = req.query.state as string | undefined
        const authUrl = proxy.generateOAuthUrl(state)
        
        if (!authUrl) {
          res.status(500).json({ error: 'OAuth not configured' })
          return
        }
        
        res.json({
          authorization_url: authUrl.url,
          state: authUrl.state
        })
      })

      // OAuth callback endpoint
      app.get('/oauth/callback', async (req, res) => {
        const { code, state, error } = req.query
        
        if (error) {
          res.status(400).json({ error: `OAuth error: ${error}` })
          return
        }
        
        if (!code) {
          res.status(400).json({ error: 'Missing authorization code' })
          return
        }
        
        try {
          const success = await proxy.completeOAuthFlow(code as string, state as string)
          if (success) {
            res.json({ 
              message: 'OAuth flow completed successfully',
              authenticated: true
            })
          } else {
            res.status(400).json({ error: 'OAuth flow failed' })
          }
        } catch (error) {
          console.error('OAuth callback error:', error)
          res.status(500).json({ error: 'Internal server error during OAuth flow' })
        }
      })

      // OAuth status endpoint
      app.get('/oauth/status', async (req, res) => {
        try {
          const isAuthenticated = await proxy.isOAuthAuthenticated()
          const authMethod = await proxy.getAuthenticationMethod()
          
          res.json({
            oauth_configured: true,
            authenticated: isAuthenticated,
            auth_method: authMethod
          })
        } catch (error) {
          console.error('OAuth status error:', error)
          res.status(500).json({ error: 'Failed to check OAuth status' })
        }
      })

      // OAuth logout endpoint
      app.post('/oauth/logout', async (req, res) => {
        try {
          await proxy.clearOAuthTokens()
          res.json({ message: 'OAuth tokens cleared successfully' })
        } catch (error) {
          console.error('OAuth logout error:', error)
          res.status(500).json({ error: 'Failed to clear OAuth tokens' })
        }
      })
    }

    // Authorization middleware for MCP endpoints
    const authenticateToken = (req: express.Request, res: express.Response, next: express.NextFunction): void => {
      const authHeader = req.headers['authorization']
      const token = authHeader && authHeader.split(' ')[1] // Bearer TOKEN

      if (!token) {
        res.status(401).json({
          jsonrpc: '2.0',
          error: {
            code: -32001,
            message: 'Unauthorized: Missing bearer token',
          },
          id: null,
        })
        return
      }

      if (token !== authToken) {
        res.status(403).json({
          jsonrpc: '2.0',
          error: {
            code: -32002,
            message: 'Forbidden: Invalid bearer token',
          },
          id: null,
        })
        return
      }

      next()
    }

    // Health endpoint (no authentication required)
    app.get('/health', async (req, res) => {
      try {
        const authMethod = await proxy.getAuthenticationMethod()
        res.status(200).json({
          status: 'healthy',
          timestamp: new Date().toISOString(),
          transport: 'http',
          port: options.port,
          oauth_enabled: !!oauthConfig,
          auth_method: authMethod
        })
      } catch (error) {
        res.status(200).json({
          status: 'healthy',
          timestamp: new Date().toISOString(),
          transport: 'http',
          port: options.port,
          oauth_enabled: !!oauthConfig,
          auth_method: 'unknown'
        })
      }
    })

    // Apply authentication to all /mcp routes
    app.use('/mcp', authenticateToken)

    // Map to store transports by session ID
    const transports: { [sessionId: string]: StreamableHTTPServerTransport } = {}

    // Handle POST requests for client-to-server communication
    app.post('/mcp', async (req, res) => {
      try {
        // Check for existing session ID
        const sessionId = req.headers['mcp-session-id'] as string | undefined
        let transport: StreamableHTTPServerTransport

        if (sessionId && transports[sessionId]) {
          // Reuse existing transport
          transport = transports[sessionId]
        } else if (!sessionId && isInitializeRequest(req.body)) {
          // New initialization request
          transport = new StreamableHTTPServerTransport({
            sessionIdGenerator: () => randomUUID(),
            onsessioninitialized: (sessionId) => {
              // Store the transport by session ID
              transports[sessionId] = transport
            }
          })

          // Clean up transport when closed
          transport.onclose = () => {
            if (transport.sessionId) {
              delete transports[transport.sessionId]
            }
          }

          await proxy.connect(transport)
        } else {
          // Invalid request
          res.status(400).json({
            jsonrpc: '2.0',
            error: {
              code: -32000,
              message: 'Bad Request: No valid session ID provided',
            },
            id: null,
          })
          return
        }

        // Handle the request
        await transport.handleRequest(req, res, req.body)
      } catch (error) {
        console.error('Error handling MCP request:', error)
        if (!res.headersSent) {
          res.status(500).json({
            jsonrpc: '2.0',
            error: {
              code: -32603,
              message: 'Internal server error',
            },
            id: null,
          })
        }
      }
    })

    // Handle GET requests for server-to-client notifications via Streamable HTTP
    app.get('/mcp', async (req, res) => {
      const sessionId = req.headers['mcp-session-id'] as string | undefined
      if (!sessionId || !transports[sessionId]) {
        res.status(400).send('Invalid or missing session ID')
        return
      }
      
      const transport = transports[sessionId]
      await transport.handleRequest(req, res)
    })

    // Handle DELETE requests for session termination
    app.delete('/mcp', async (req, res) => {
      const sessionId = req.headers['mcp-session-id'] as string | undefined
      if (!sessionId || !transports[sessionId]) {
        res.status(400).send('Invalid or missing session ID')
        return
      }
      
      const transport = transports[sessionId]
      await transport.handleRequest(req, res)
    })

    const port = options.port
    app.listen(port, '0.0.0.0', () => {
      console.log(`MCP Server listening on port ${port}`)
      console.log(`Endpoint: http://0.0.0.0:${port}/mcp`)
      console.log(`Health check: http://0.0.0.0:${port}/health`)
      console.log(`Authentication: Bearer token required`)
      
      if (oauthConfig) {
        console.log(`OAuth enabled:`)
        console.log(`  - Authorization URL: http://0.0.0.0:${port}/oauth/authorize`)
        console.log(`  - Callback URL: http://0.0.0.0:${port}/oauth/callback`)
        console.log(`  - Status URL: http://0.0.0.0:${port}/oauth/status`)
        console.log(`  - Logout URL: http://0.0.0.0:${port}/oauth/logout`)
      }
      
      if (options.authToken) {
        console.log(`Using provided auth token`)
      }
    })

    // Return a dummy server for compatibility
    return { close: () => {} }
  } else {
    throw new Error(`Unsupported transport: ${transport}. Use 'stdio' or 'http'.`)
  }
}

// Note: Main execution is handled by scripts/start-oauth-server.ts
// to avoid double execution when compiled to CLI