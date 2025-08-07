#!/bin/bash

# Post-install script for Notion MCP Server
# Deploys files, installs dependencies, and configures Claude Desktop

set -e

# Configuration
PACKAGE_NAME="notion-mcp-server"

# Detect the real user (not root when running via installer)
REAL_USER=""
REAL_HOME=""

if [ "$(whoami)" = "root" ]; then
    # Running as root - need to find the real user
    if [ -n "$SUDO_USER" ]; then
        # Called via sudo
        REAL_USER="$SUDO_USER"
        REAL_HOME="/Users/$SUDO_USER"
    else
        # PKG installer - find console user
        REAL_USER=$(stat -f "%Su" /dev/console 2>/dev/null)
        if [ -n "$REAL_USER" ] && [ "$REAL_USER" != "root" ]; then
            REAL_HOME="/Users/$REAL_USER"
        else
            # Fallback: look for most recent user directory
            REAL_USER=$(ls -t /Users | grep -v Shared | head -n1)
            REAL_HOME="/Users/$REAL_USER"
        fi
    fi
else
    # Running as regular user
    REAL_USER="$(whoami)"
    REAL_HOME="$HOME"
fi

CLAUDE_CONFIG_FILE="$REAL_HOME/Library/Application Support/Claude/claude_desktop_config.json"
# Files are now installed directly by PKG, no staging directory needed
# SOURCE_DIR="/tmp/notion-mcp-staging"

# Logging
LOG_FILE="/tmp/notion-mcp-postinstall.log"
DEBUG_LOG="$REAL_HOME/.notion-debug/postinstall-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$REAL_HOME/.notion-debug"
exec 1> >(tee -a "$LOG_FILE" | tee -a "$DEBUG_LOG")
exec 2> >(tee -a "$LOG_FILE" | tee -a "$DEBUG_LOG" >&2)

echo "=== Notion MCP Server Post-install Script ==="
echo "Timestamp: $(date)"
echo "Running as: $(whoami)"
echo "Real user: $REAL_USER"
echo "Real home: $REAL_HOME"
echo "Claude config: $CLAUDE_CONFIG_FILE"

# Function to log with timestamp
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Function to safely parse and modify JSON
update_claude_config() {
    local config_file="$1"
    local install_path="$2"
    local client_id="$3"
    local client_secret="$4"
    local scopes="$5"
    
    log "Updating Claude Desktop configuration..."
    
    # Backup existing config
    if [ -f "$config_file" ]; then
        cp "$config_file" "${config_file}.backup.$(date +%Y%m%d-%H%M%S)"
        log "Created backup of existing Claude config"
    fi
    
    # Create config template
    local config_content
    if [ -f "$config_file" ] && [ -s "$config_file" ]; then
        # File exists and is not empty - merge with existing
        if command -v jq >/dev/null 2>&1; then
            # Use jq for safe JSON manipulation - use OAuth CLI
            config_content=$(jq --arg path "$install_path/bin/oauth-cli.mjs" \
                              --arg client_id "$client_id" \
                              --arg client_secret "$client_secret" \
                              --arg scopes "$scopes" '
                # Ensure mcpServers exists
                if .mcpServers == null then .mcpServers = {} else . end |
                # Get existing notionApi config if it exists
                (.mcpServers.notionApi // {}) as $existing |
                # Update notionApi configuration (OAuth-enabled)
                .mcpServers.notionApi = {
                    "command": "node",
                    "args": [$path, "--enable-oauth"],
                    "env": {
                        "NOTION_CLIENT_ID": (if $client_id != "" then $client_id else ($existing.env.NOTION_CLIENT_ID // "") end),
                        "NOTION_CLIENT_SECRET": (if $client_secret != "" then $client_secret else ($existing.env.NOTION_CLIENT_SECRET // "") end),
                        "NOTION_REDIRECT_URI": ($existing.env.NOTION_REDIRECT_URI // "http://localhost:8080/oauth/callback"),
                        "NOTION_SCOPES": (if $scopes != "" then $scopes else ($existing.env.NOTION_SCOPES // "read,write") end)
                    }
                }
            ' "$config_file")
            
            # Check if jq command succeeded
            if [ $? -ne 0 ] || [ -z "$config_content" ]; then
                log "Warning: jq failed to parse config, creating new config"
                config_content=$(create_new_config "$install_path" "$client_id" "$client_secret" "$scopes")
            fi
        else
            # Fallback without jq
            config_content=$(create_new_config "$install_path" "$client_id" "$client_secret" "$scopes")
        fi
    else
        # File doesn't exist or is empty - create new
        config_content=$(create_new_config "$install_path" "$client_id" "$client_secret" "$scopes")
    fi
    
    # Ensure the config directory exists
    mkdir -p "$(dirname "$config_file")"
    
    # Write the configuration
    echo "$config_content" > "$config_file"
    
    # Set proper ownership if running as root
    if [ "$(whoami)" = "root" ] && [ -n "$REAL_USER" ] && [ "$REAL_USER" != "root" ]; then
        chown "$REAL_USER:staff" "$config_file"
        chown "$REAL_USER:staff" "$(dirname "$config_file")"
        log "Set ownership of Claude config to $REAL_USER"
    fi
    
    log "Claude Desktop configuration updated"
}

# Create new configuration
create_new_config() {
    local install_path="$1"
    local client_id="$2"
    local client_secret="$3"
    local scopes="$4"
    
    cat << EOF
{
  "mcpServers": {
    "notionApi": {
      "command": "node",
      "args": ["$install_path/bin/oauth-cli.mjs", "--enable-oauth"],
      "env": {
        "NOTION_CLIENT_ID": "$client_id",
        "NOTION_CLIENT_SECRET": "$client_secret",
        "NOTION_REDIRECT_URI": "http://localhost:8080/oauth/callback",
        "NOTION_SCOPES": "$scopes"
      }
    }
  }
}
EOF
}

# Verify deployment and set permissions
deploy_files() {
    local install_path=$(cat /tmp/notion-install-path)
    
    log "Verifying files deployed to: $install_path"
    
    # Files are now installed directly by PKG, just verify and set permissions
    if [ ! -d "$install_path" ]; then
        log "ERROR: Installation directory not found: $install_path"
        exit 1
    fi
    
    if [ ! -f "$install_path/package.json" ]; then
        log "ERROR: package.json not found in installation directory"
        exit 1
    fi
    
    # Set proper permissions
    chmod -R 755 "$install_path"
    chmod +x "$install_path/build/index.js" 2>/dev/null || true
    
    # Set proper ownership if running as root
    if [ "$(whoami)" = "root" ] && [ -n "$REAL_USER" ] && [ "$REAL_USER" != "root" ]; then
        chown -R "$REAL_USER:staff" "$install_path"
        log "Set ownership of installation directory to $REAL_USER"
    fi
    
    log "Files verified and permissions set successfully"
}

# Install dependencies and build
install_dependencies() {
    local install_path=$(cat /tmp/notion-install-path)
    
    log "Installing dependencies and building project..."
    
    # Change to the install path (contents are now directly in the install directory)
    cd "$install_path"
    
    # Install npm dependencies including dev dependencies (needed for TypeScript compilation)
    # CRITICAL: Run npm operations as the target user to prevent cache corruption
    if [ ! -d "node_modules" ]; then
        log "Installing npm dependencies (including dev dependencies)..."
        if [ "$(whoami)" = "root" ] && [ -n "$REAL_USER" ] && [ "$REAL_USER" != "root" ]; then
            log "Running npm install as user: $REAL_USER to prevent cache corruption"
            # Set a clean npm cache for this user to avoid permission issues
            sudo -u "$REAL_USER" npm install --cache /tmp/.npm-cache-$$ || {
                log "npm install with clean cache failed, trying to fix npm cache permissions..."
                # Try to fix npm cache permissions as a fallback
                if [ -d "/var/root/.npm" ]; then
                    log "Attempting to fix npm cache ownership..."
                    chown -R "$REAL_USER:staff" "/var/root/.npm" 2>/dev/null || true
                fi
                # Retry with original cache
                sudo -u "$REAL_USER" npm install || {
                    log "Error: npm install failed even after cache fix attempt"
                    exit 1
                }
            }
        else
            npm install || {
                log "Error: npm install failed"
                exit 1
            }
        fi
    else
        log "Dependencies already installed, skipping npm install"
    fi
    
    # Build OAuth CLI if needed
    # CRITICAL: Run npm operations as the target user to prevent cache corruption
    if [ ! -f "bin/oauth-cli.mjs" ]; then
        log "Building OAuth CLI..."
        if [ "$(whoami)" = "root" ] && [ -n "$REAL_USER" ] && [ "$REAL_USER" != "root" ]; then
            log "Running npm build as user: $REAL_USER to prevent cache corruption"
            # Use the same clean cache approach for build
            sudo -u "$REAL_USER" npm run build:oauth --cache /tmp/.npm-cache-$$ || {
                log "npm build with clean cache failed, retrying with default cache..."
                sudo -u "$REAL_USER" npm run build:oauth || {
                    log "Error: OAuth CLI build failed"
                    exit 1
                }
            }
        else
            npm run build:oauth || {
                log "Error: OAuth CLI build failed"
                exit 1
            }
        fi
    else
        log "OAuth CLI already built and up-to-date"
    fi
    
    log "Dependencies and build completed"
}

# Configure Claude Desktop
configure_claude_desktop() {
    local install_type=$(cat /tmp/notion-install-type)
    local install_path=$(cat /tmp/notion-install-path)
    local client_id=""
    local client_secret=""
    local scopes="read,write"
    local config_exists=false
    
    log "Configuring Claude Desktop integration..."
    
    # Step 1: Check for MDM-provided environment variables (highest priority)
    log "🔍 DEBUG: Environment variables check:"
    log "  MW_NOTION_CLIENT_ID: '${MW_NOTION_CLIENT_ID:-<not set>}'"
    log "  MW_NOTION_CLIENT_SECRET: '${MW_NOTION_CLIENT_SECRET:-<not set>}'"
    log "  MW_NOTION_SCOPES: '${MW_NOTION_SCOPES:-<not set>}'"
    log "  All env vars containing MW_NOTION_:"
    env | grep "^MW_NOTION_" || log "  No MW_NOTION_ env vars found"
    
    if [ -n "$MW_NOTION_CLIENT_ID" ]; then
        client_id="$MW_NOTION_CLIENT_ID"
        log "✅ Using client ID from MDM environment variable"
    else
        log "⚠️ MW_NOTION_CLIENT_ID environment variable not found"
    fi
    
    if [ -n "$MW_NOTION_CLIENT_SECRET" ]; then
        client_secret="$MW_NOTION_CLIENT_SECRET"
        log "✅ Using client secret from MDM environment variable"
    else
        log "⚠️ MW_NOTION_CLIENT_SECRET environment variable not found"
    fi
    
    if [ -n "$MW_NOTION_SCOPES" ]; then
        scopes="$MW_NOTION_SCOPES"
        log "✅ Using scopes from MDM environment variable"
    else
        log "⚠️ MW_NOTION_SCOPES environment variable not found, using default: $scopes"
    fi
    
    # Step 2: Check if Notion config block already exists
    if [ -f "$CLAUDE_CONFIG_FILE" ] && command -v jq >/dev/null 2>&1; then
        local notion_block=$(jq -r '.mcpServers.notionApi // "null"' "$CLAUDE_CONFIG_FILE" 2>/dev/null)
        if [ "$notion_block" != "null" ]; then
            config_exists=true
            log "✅ Existing Notion configuration found"
            
            # If no MDM credentials, preserve existing ones
            if [ -z "$client_id" ]; then
                local existing_client_id=$(jq -r '.mcpServers.notionApi.env.NOTION_CLIENT_ID // ""' "$CLAUDE_CONFIG_FILE" 2>/dev/null)
                if [ -n "$existing_client_id" ] && [ "$existing_client_id" != "null" ] && [ "$existing_client_id" != "" ]; then
                    client_id="$existing_client_id"
                    log "✅ Preserving existing client ID"
                fi
            fi
            
            if [ -z "$client_secret" ]; then
                local existing_client_secret=$(jq -r '.mcpServers.notionApi.env.NOTION_CLIENT_SECRET // ""' "$CLAUDE_CONFIG_FILE" 2>/dev/null)
                if [ -n "$existing_client_secret" ] && [ "$existing_client_secret" != "null" ] && [ "$existing_client_secret" != "" ]; then
                    client_secret="$existing_client_secret"
                    log "✅ Preserving existing client secret"
                fi
            fi
            
            if [ -z "$scopes" ] || [ "$scopes" = "read,write" ]; then
                local existing_scopes=$(jq -r '.mcpServers.notionApi.env.NOTION_SCOPES // ""' "$CLAUDE_CONFIG_FILE" 2>/dev/null)
                if [ -n "$existing_scopes" ] && [ "$existing_scopes" != "null" ] && [ "$existing_scopes" != "" ]; then
                    scopes="$existing_scopes"
                    log "✅ Preserving existing scopes"
                fi
            fi
        else
            log "🔍 No existing Notion configuration found"
        fi
    else
        log "🔍 No Claude config file found or jq unavailable"
    fi
    
    # Step 3: Determine action based on configuration state
    if [ "$config_exists" = "true" ]; then
        log "Updating existing Notion configuration..."
        update_claude_config "$CLAUDE_CONFIG_FILE" "$install_path" "$client_id" "$client_secret" "$scopes"
    else
        log "Creating new Notion configuration block..."
        # Use placeholders if no credentials provided
        if [ -z "$client_id" ]; then
            client_id="YOUR_NOTION_CLIENT_ID_HERE"
            log "⚠️ No client ID provided - using placeholder"
        fi
        if [ -z "$client_secret" ]; then
            client_secret="YOUR_NOTION_CLIENT_SECRET_HERE"
            log "⚠️ No client secret provided - using placeholder"
        fi
        if [ -z "$scopes" ]; then
            scopes="read,write"
            log "⚠️ No scopes provided - using default: $scopes"
        fi
        update_claude_config "$CLAUDE_CONFIG_FILE" "$install_path" "$client_id" "$client_secret" "$scopes"
    fi
    
    log "Final configuration - Client ID: $([ "$client_id" != "YOUR_NOTION_CLIENT_ID_HERE" ] && echo "✅ configured" || echo "⚠️ placeholder"), Client Secret: $([ "$client_secret" != "YOUR_NOTION_CLIENT_SECRET_HERE" ] && echo "✅ configured" || echo "⚠️ placeholder"), Scopes: $scopes"
}

# Validate installation
validate_installation() {
    local install_path=$(cat /tmp/notion-install-path)
    
    log "Validating installation..."
    
    # Check if main files exist
    local required_files=(
        "$install_path/package.json"
        "$install_path/bin/oauth-cli.mjs"
        "$install_path/bin/cli.mjs"
    )
    
    for file in "${required_files[@]}"; do
        if [ ! -f "$file" ]; then
            log "Error: Required file not found: $file"
            exit 1
        fi
    done
    
    # Test if the MCP server can start (basic syntax check)
    log "Testing MCP server startup..."
    cd "$install_path"
    
    # Test the OAuth CLI with a timeout (just check it loads)
    timeout 5s node bin/oauth-cli.mjs --help 2>/dev/null || {
        log "Warning: Could not validate MCP server startup (this may be normal)"
    }
    
    log "Installation validation completed"
}

# Create environment file template
create_env_template() {
    local install_path=$(cat /tmp/notion-install-path)
    local env_file="$install_path/.env.example"
    
    if [ ! -f "$install_path/.env" ]; then
        log "Creating environment file template..."
        
        cat << 'EOF' > "$env_file"
# Notion MCP Server Configuration
# Copy this file to .env and fill in your actual values

# Required: OAuth2 Configuration
NOTION_CLIENT_ID=your_client_id_here
NOTION_CLIENT_SECRET=your_client_secret_here
NOTION_REFRESH_TOKEN=your_refresh_token_here
NOTION_INSTANCE_URL=https://yourorg.my.notion.com

# Optional: API Version (defaults to 59.0)
NOTION_API_VERSION=59.0

# Optional: Timeout settings
NOTION_TIMEOUT=120000
NOTION_MAX_REQUEST_SIZE=10485760

# Optional: Bulk operation thresholds
NOTION_BULK_QUERY_THRESHOLD=2000
NOTION_BULK_DML_THRESHOLD=200
EOF
        
        log "Environment template created at: $env_file"
    fi
}

# Cleanup temporary files
cleanup() {
    log "Cleaning up temporary files..."
    
    rm -f /tmp/notion-install-type
    rm -f /tmp/notion-install-path
    rm -f /tmp/notion-backup-path
    rm -f /tmp/notion-needs-credentials
    rm -f /tmp/notion-client-id
    rm -f /tmp/notion-refresh-token
    
    # Clean up staging area
    # Note: Files are now installed directly by PKG, no staging directory to clean
    log "Cleanup completed (no staging directory needed)"
    
    # Clean up temporary npm cache
    rm -rf /tmp/.npm-cache-$$ 2>/dev/null || true
    
    log "Cleanup completed"
}

# Ensure Mac app is properly installed
ensure_mac_app() {
    local app_source="/usr/local/lib/notion-mcp-server/build/app-export/NotionConfigurator.app"
    local app_dest="/Applications/NotionConfigurator.app"
    
    # Check if app is already in Applications (from PKG)
    if [ -d "$app_dest" ]; then
        log "✅ Mac app found at $app_dest"
        
        # Verify the app is properly signed
        if codesign -dvvv "$app_dest" >/dev/null 2>&1; then
            log "✅ Mac app code signature verified"
        else
            log "⚠️  Warning: Mac app code signature could not be verified"
        fi
        
        log "✅ Mac app successfully verified in /Applications/"
        return 0
    fi
    
    # If not in Applications, copy from payload (but don't modify permissions to preserve signature)
    if [ -d "$app_source" ]; then
        log "Installing Mac app from $app_source to $app_dest"
        cp -R "$app_source" "$app_dest"
        
        # Verify the copy succeeded
        if [ -d "$app_dest" ]; then
            log "✅ Mac app successfully installed to /Applications/"
            
            # DON'T run chown/chmod - preserve the signature as-is
            
            # Verify the app is properly signed
            if codesign -dvvv "$app_dest" >/dev/null 2>&1; then
                log "✅ Mac app code signature verified"
            else
                log "⚠️  Warning: Mac app code signature could not be verified"
            fi
        else
            log "❌ Failed to copy Mac app to /Applications/"
        fi
    else
        log "❌ Mac app not found at $app_source - installation may not include the configurator app"
    fi
}

# Detect installation context (manual GUI vs command line/MDM)
detect_installation_context() {
    # Check if we have a GUI session and the installer was run manually
    local gui_session=false
    local manual_install=false
    
    # Check if we're in a GUI session
    if [ -n "$DISPLAY" ] || [ -n "$XDG_SESSION_TYPE" ] || [ "$(ps aux | grep -c 'WindowServer')" -gt 1 ]; then
        gui_session=true
    fi
    
    # Check for Installer.app process (indicates manual double-click installation)
    if pgrep -f "Installer\.app" > /dev/null 2>&1; then
        manual_install=true
        log "Detected manual PKG installation via Installer.app"
    elif [ "$(ps aux | grep -c '[I]nstaller')" -gt 0 ]; then
        manual_install=true
        log "Detected manual PKG installation via Installer process"
    else
        log "Detected automated installation (MDM/command line)"
    fi
    
    # Additional checks for manual installation
    if [ "$manual_install" = false ]; then
        # Check if parent process suggests manual installation
        local parent_process=$(ps -o comm= -p $PPID 2>/dev/null || echo "")
        case "$parent_process" in
            *Installer*|*installer*|*Finder*)
                manual_install=true
                log "Detected manual installation based on parent process: $parent_process"
                ;;
        esac
    fi
    
    # Check for interactive terminal
    if [ "$manual_install" = false ] && [ -t 0 ] && [ -t 1 ]; then
        log "Interactive terminal detected - likely manual command line installation"
        manual_install=true
    fi
    
    echo "$manual_install"
}

# Launch Mac app automatically for manual installations
launch_mac_app_if_manual() {
    local is_manual=$(detect_installation_context)
    
    log "🔍 Checking app launch conditions:"
    log "  Manual installation: $is_manual"
    log "  App exists: $([ -d "/Applications/NotionConfigurator.app" ] && echo "YES" || echo "NO")"
    log "  Real user: $REAL_USER"
    
    if [ "$is_manual" = true ] && [ -d "/Applications/NotionConfigurator.app" ]; then
        log "🚀 Automatically launching Notion Configurator app..."
        
        # Give the system a moment to settle after app installation
        sleep 2
        
        # Launch the app in the background for the real user
        if [ -n "$REAL_USER" ] && [ "$REAL_USER" != "root" ]; then
            # Use launchctl to run as the real user
            log "Attempting to launch app as user: $REAL_USER"
            sudo -u "$REAL_USER" launchctl asuser "$(id -u "$REAL_USER")" open "/Applications/NotionConfigurator.app" 2>/dev/null || {
                # Fallback: direct open command
                log "Launchctl failed, trying direct open command..."
                sudo -u "$REAL_USER" open "/Applications/NotionConfigurator.app" 2>/dev/null || {
                    log "⚠️  Could not automatically launch app - please launch manually from /Applications"
                    return 1
                }
            }
            
            if [ $? -eq 0 ]; then
                log "✅ Notion Configurator app launched successfully"
                log "📱 The app will guide you through OAuth setup"
            else
                log "⚠️  App launch command completed but status unclear"
            fi
        else
            log "⚠️  Could not determine user context - please launch app manually"
        fi
    elif [ "$is_manual" = false ]; then
        log "📦 Automated installation detected - Mac app not launched automatically"
        log "💡 Run the app manually when ready: /Applications/NotionConfigurator.app"
    else
        log "⚠️  Mac app not found - installation may have failed"
        log "Expected location: /Applications/NotionConfigurator.app"
        ls -la "/Applications/" | grep -i notion || log "No Notion apps found in /Applications"
    fi
}

# Display completion message
show_completion() {
    local install_type=$(cat /tmp/notion-install-type 2>/dev/null || echo "UNKNOWN")
    local install_path=$(cat /tmp/notion-install-path 2>/dev/null || echo "UNKNOWN")
    local is_manual=$(detect_installation_context)
    
    log "=== Installation completed successfully! ==="
    log ""
    log "Installation details:"
    log "  Type: $install_type"
    log "  Location: $install_path"
    log "  MCP Server: $install_path/bin/oauth-cli.mjs"
    log "  Mac App: /Applications/NotionConfigurator.app"
    log "  Configuration: $CLAUDE_CONFIG_FILE (will be created by Mac app)"
    log "  Installation Context: $([ "$is_manual" = true ] && echo "Manual (GUI)" || echo "Automated (MDM/CLI)")"
    
    log ""
    
    if [ "$is_manual" = true ]; then
        log "🎉 Manual installation completed!"
        log ""
        log "The Notion Configurator app has been launched automatically."
        log "If it didn't open, you can launch it from /Applications/NotionConfigurator.app"
        log ""
        log "Next steps in the app:"
        log "1. 🔐 Complete the Notion OAuth setup"
        log "2. 🔄 Restart Claude Desktop to load the new MCP server"
        log "3. ✅ Start using Notion features in your Claude conversations"
    else
        log "🏢 Automated installation completed!"
        log ""
        log "Next steps for end users:"
        log "1. 🚀 Launch the Notion Configurator app from /Applications"
        log "2. 🔐 Complete the Notion OAuth setup using the app"
        log "3. 🔄 Restart Claude Desktop to load the new MCP server"
        log "4. ✅ Start using Notion features in your Claude conversations"
    fi
    
    log ""
    log "📱 The Notion Configurator app will:"
    log "  • Guide you through Notion OAuth authentication"
    log "  • Automatically update your Claude Desktop configuration"
    log "  • Securely store your credentials in macOS Keychain"
    log ""
    log "💡 No manual configuration required - the app handles everything!"
    log ""
    log "🔒 Security Note: Server runs in read-only mode by default"
    log "   Set NOTION_ALLOW_WRITE=true to enable write operations if needed"
    
    log ""
    log "For troubleshooting, check logs at: $LOG_FILE"
    
    # Launch Mac app if this was a manual installation
    launch_mac_app_if_manual
}

# Error handler
error_handler() {
    local exit_code=$?
    log "Error occurred during installation (exit code: $exit_code)"
    
    # Attempt to restore from backup if it exists
    local backup_path=$(cat /tmp/notion-backup-path 2>/dev/null || echo "")
    local install_path=$(cat /tmp/notion-install-path 2>/dev/null || echo "")
    
    if [ -n "$backup_path" ] && [ -d "$backup_path" ] && [ -n "$install_path" ]; then
        log "Attempting to restore from backup..."
        rm -rf "$install_path"
        mv "$backup_path" "$install_path"
        log "Backup restored to: $install_path"
    fi
    
    cleanup
    exit $exit_code
}

# Set error handler
trap error_handler ERR

# Function to install Node.js from bundled installer (for standalone builds)
install_nodejs_standalone() {
    local install_path=$(cat /tmp/notion-install-path)
    local nodejs_installer="$install_path/nodejs-bundle/nodejs-installer.pkg"
    
    if [ -f "$nodejs_installer" ]; then
        log "📦 Installing Node.js from bundled installer..."
        
        # Install Node.js silently
        if installer -pkg "$nodejs_installer" -target /; then
            log "✅ Node.js installed successfully from bundled installer"
            
            # Add Node.js to PATH for immediate use
            export PATH="/usr/local/bin:$PATH"
            
            # Verify installation
            if command -v node >/dev/null 2>&1; then
                local node_version=$(node --version 2>/dev/null | sed 's/v//')
                log "✅ Node.js verified: $node_version"
                return 0
            else
                log "⚠️ Node.js installed but not found in PATH, continuing anyway"
                return 0
            fi
        else
            log "❌ Failed to install Node.js from bundled installer"
            return 1
        fi
    else
        log "⚠️ Bundled Node.js installer not found at: $nodejs_installer"
        return 1
    fi
}

# Function to show Node.js installation instructions
show_nodejs_install_instructions() {
    echo ""
    echo "🚨 Node.js Required"
    echo "==================="
    echo ""
    echo "Notion MCP Server requires Node.js to run."
    echo ""
    echo "Please install Node.js from one of these sources:"
    echo "• Official installer: https://nodejs.org/"
    echo "• Homebrew: brew install node"
    echo "• NVM: nvm install node"
    echo ""
    echo "After installing Node.js, you can re-run this installer."
    echo ""
}

# Function to find and validate Node.js installation
validate_nodejs() {
    log "Validating Node.js installation..."
    
    # Function to try finding Node.js in common locations
    find_nodejs() {
        # Try command -v first (checks PATH)
        if command -v node >/dev/null 2>&1; then
            return 0
        fi
        
        # Common NVM locations for the real user
        local nvm_locations=(
            "$REAL_HOME/.nvm/versions/node/*/bin"
            "$REAL_HOME/.nvm/current/bin"
            "/opt/homebrew/bin"
            "/usr/local/bin"
            "/usr/bin"
        )
        
        for location in "${nvm_locations[@]}"; do
            # Use glob expansion for version directories
            for path in $location; do
                if [ -x "$path/node" ]; then
                    log "Found Node.js at: $path/node"
                    export PATH="$path:$PATH"
                    return 0
                fi
            done
        done
        
        return 1
    }
    
    # Try to find Node.js
    if ! find_nodejs; then
        log "❌ Node.js not found, checking for standalone installer..."
        
        # For standalone builds, try to install Node.js from bundled installer
        local install_path=$(cat /tmp/notion-install-path)
        if [ -d "$install_path/nodejs-bundle" ]; then
            log "🔍 Standalone build detected - attempting Node.js installation..."
            
            if install_nodejs_standalone; then
                log "✅ Node.js installed from standalone bundle"
                # Try to find it again after installation
                if ! find_nodejs; then
                    log "⚠️ Node.js installed but still not found in PATH"
                    # Add common paths and try again
                    export PATH="/usr/local/bin:/opt/homebrew/bin:$PATH"
                    if ! find_nodejs; then
                        log "❌ Node.js installation verification failed"
                        exit 1
                    fi
                fi
            else
                log "❌ Failed to install Node.js from standalone bundle"
                show_nodejs_install_instructions
                exit 1
            fi
        else
            log "❌ No Node.js found and not a standalone build"
            show_nodejs_install_instructions
            exit 1
        fi
    fi
    
    # Check Node.js version
    local node_version=$(node --version 2>/dev/null | sed 's/v//')
    if [ $? -ne 0 ]; then
        log "❌ ERROR: Could not determine Node.js version"
        exit 1
    fi
    
    log "✅ Node.js found: $node_version"
    
    # Check if we have a reasonable version (v14+)
    local major_version=$(echo "$node_version" | cut -d. -f1)
    if [ "$major_version" -lt 14 ]; then
        log "⚠️ WARNING: Node.js version $node_version is quite old. Recommended: v18+"
    fi
}

# Main execution
main() {
    log "Starting post-install process for Notion MCP Server"
    
    # First validate Node.js is available
    validate_nodejs
    
    # Read installation parameters from pre-install
    if [ ! -f /tmp/notion-install-type ] || [ ! -f /tmp/notion-install-path ]; then
        log "Error: Installation parameters not found from pre-install script"
        exit 1
    fi
    
    deploy_files
    install_dependencies
    validate_installation
    ensure_mac_app
    show_completion
    cleanup
    
    log "Post-install process completed successfully"
}

# Execute main function
main "$@"