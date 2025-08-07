#!/bin/bash

# Pre-install script for Notion MCP Server
# Detects existing installations and prepares for update or new installation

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
DEFAULT_INSTALL_DIR="/usr/local/lib/notion-mcp-server"
BACKUP_DIR="/usr/local/lib/notion-mcp-server-backup-$(date +%Y%m%d-%H%M%S)"

# Logging
LOG_FILE="/tmp/notion-mcp-preinstall.log"
DEBUG_LOG="$REAL_HOME/.notion-debug/preinstall-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$REAL_HOME/.notion-debug"
exec 1> >(tee -a "$LOG_FILE" | tee -a "$DEBUG_LOG")
exec 2> >(tee -a "$LOG_FILE" | tee -a "$DEBUG_LOG" >&2)

echo "=== Notion MCP Server Pre-install Script ==="
echo "Timestamp: $(date)"
echo "Running as: $(whoami)"
echo "Real user: $REAL_USER"
echo "Real home: $REAL_HOME"
echo "Claude config: $CLAUDE_CONFIG_FILE"

# Function to log with timestamp
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Function to safely parse JSON
parse_json() {
    local file="$1"
    local query="$2"
    
    if [ -f "$file" ] && command -v jq >/dev/null 2>&1; then
        jq -r "$query" "$file" 2>/dev/null || echo ""
    else
        echo ""
    fi
}

# Check if Claude Desktop is installed
check_claude_desktop() {
    log "Checking Claude Desktop installation..."
    
    if [ ! -d "$HOME/Library/Application Support/Claude" ]; then
        log "Warning: Claude Desktop application support directory not found"
        log "Claude Desktop may not be installed, but proceeding with MCP server installation"
        return 1
    fi
    
    log "Claude Desktop application support directory found"
    return 0
}

# Detect existing Notion MCP installation
detect_existing_installation() {
    log "Detecting existing Notion MCP installation..."
    
    if [ ! -f "$CLAUDE_CONFIG_FILE" ]; then
        log "No Claude Desktop config file found - this will be a new installation"
        echo "NEW_INSTALL" > /tmp/notion-install-type
        echo "$DEFAULT_INSTALL_DIR" > /tmp/notion-install-path
        return 0
    fi
    
    log "Found Claude Desktop config file: $CLAUDE_CONFIG_FILE"
    
    # Check if notion is already configured
    local notion_config=$(parse_json "$CLAUDE_CONFIG_FILE" '.mcpServers.notion // empty')
    
    if [ -z "$notion_config" ] || [ "$notion_config" = "null" ]; then
        log "No existing Notion MCP configuration found - this will be a new installation"
        echo "NEW_INSTALL" > /tmp/notion-install-type
        echo "$DEFAULT_INSTALL_DIR" > /tmp/notion-install-path
        return 0
    fi
    
    log "Found existing Notion MCP configuration"
    
    # Extract the current installation path from the command
    local command_path=$(parse_json "$CLAUDE_CONFIG_FILE" '.mcpServers.notion.args[0] // .mcpServers.notion.command // ""')
    
    if [ -n "$command_path" ] && [ "$command_path" != "null" ]; then
        # Extract directory from the command path
        local install_dir=$(dirname "$command_path")
        
        # If it's just "node", extract from args
        if [ "$command_path" = "node" ]; then
            local args_path=$(parse_json "$CLAUDE_CONFIG_FILE" '.mcpServers.notion.args[0] // ""')
            if [ -n "$args_path" ] && [ "$args_path" != "null" ]; then
                install_dir=$(dirname "$args_path")
            fi
        fi
        
        # Validate the installation directory
        if [ -d "$install_dir" ] && [ -f "$install_dir/package.json" ]; then
            log "Found existing installation at: $install_dir"
            echo "UPDATE" > /tmp/notion-install-type
            echo "$install_dir" > /tmp/notion-install-path
        else
            log "Warning: Configuration points to non-existent directory: $install_dir"
            log "Will treat as new installation"
            echo "NEW_INSTALL" > /tmp/notion-install-type
            echo "$DEFAULT_INSTALL_DIR" > /tmp/notion-install-path
        fi
    else
        log "Could not extract installation path from configuration"
        log "Will treat as new installation"
        echo "NEW_INSTALL" > /tmp/notion-install-type
        echo "$DEFAULT_INSTALL_DIR" > /tmp/notion-install-path
    fi
}

# Create backup of existing installation
create_backup() {
    local install_type=$(cat /tmp/notion-install-type)
    local install_path=$(cat /tmp/notion-install-path)
    
    if [ "$install_type" = "UPDATE" ] && [ -d "$install_path" ]; then
        log "Creating backup of existing installation..."
        
        mkdir -p "$(dirname "$BACKUP_DIR")"
        
        if cp -r "$install_path" "$BACKUP_DIR"; then
            log "Backup created successfully at: $BACKUP_DIR"
            echo "$BACKUP_DIR" > /tmp/notion-backup-path
        else
            log "Warning: Failed to create backup, but continuing with installation"
            echo "" > /tmp/notion-backup-path
        fi
    else
        log "No backup needed for new installation"
        echo "" > /tmp/notion-backup-path
    fi
}

# Validate environment
validate_environment() {
    log "Validating installation environment..."
    
    # Note: Node.js validation moved to postinstall script where it's actually needed
    # PKG installer has limited PATH and may not find Node.js installed via NVM
    log "Environment validation completed (Node.js will be validated during installation)"
    
    # Check write permissions for installation directory
    local install_path=$(cat /tmp/notion-install-path)
    local parent_dir=$(dirname "$install_path")
    
    if [ ! -d "$parent_dir" ]; then
        log "Creating parent directory: $parent_dir"
        mkdir -p "$parent_dir" || {
            log "Error: Cannot create parent directory: $parent_dir"
            exit 1
        }
    fi
    
    if [ ! -w "$parent_dir" ]; then
        log "Error: No write permission to parent directory: $parent_dir"
        exit 1
    fi
    
    log "Environment validation completed"
}

# Create installation directories
prepare_directories() {
    local install_path=$(cat /tmp/notion-install-path)
    
    log "Preparing installation directories..."
    
    # Create installation directory if it doesn't exist
    if [ ! -d "$install_path" ]; then
        log "Creating installation directory: $install_path"
        mkdir -p "$install_path" || {
            log "Error: Cannot create installation directory: $install_path"
            exit 1
        }
    fi
    
    # Create Claude config directory if needed
    local claude_config_dir=$(dirname "$CLAUDE_CONFIG_FILE")
    if [ ! -d "$claude_config_dir" ]; then
        log "Creating Claude config directory: $claude_config_dir"
        mkdir -p "$claude_config_dir" || {
            log "Warning: Cannot create Claude config directory: $claude_config_dir"
        }
    fi
    
    log "Directory preparation completed"
}

# Main execution
main() {
    log "Starting pre-install process for Notion MCP Server"
    
    # Add error handling to catch any failures
    set -e
    trap 'log "ERROR: Pre-install script failed at line $LINENO in function ${FUNCNAME[1]:-main}"; exit 1' ERR
    
    log "Step 1: Checking Claude Desktop..."
    check_claude_desktop || true  # Don't exit if Claude Desktop not found
    log "Step 2: Detecting existing installation..."
    detect_existing_installation
    log "Step 3: Creating backup..."
    create_backup
    log "Step 4: Validating environment..."
    validate_environment
    log "Step 5: Preparing directories..."
    prepare_directories
    
    log "Pre-install process completed successfully"
    
    # Summary
    local install_type=$(cat /tmp/notion-install-type)
    local install_path=$(cat /tmp/notion-install-path)
    
    log "Installation summary:"
    log "  Type: $install_type"
    log "  Path: $install_path"
    
    if [ -f /tmp/notion-backup-path ] && [ -s /tmp/notion-backup-path ]; then
        local backup_path=$(cat /tmp/notion-backup-path)
        log "  Backup: $backup_path"
    fi
}

# Execute main function
main "$@"