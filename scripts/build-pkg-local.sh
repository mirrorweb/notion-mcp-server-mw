#!/bin/bash

# Local PKG build script for Notion MCP Server
# This script allows you to build the PKG installer locally for testing

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PACKAGE_NAME="notion-mcp-server"
BUILD_DIR="build"
PKG_ROOT="$BUILD_DIR/pkg-root"
STAGING_DIR="$PKG_ROOT/usr/local/lib/notion-mcp-server"
SCRIPTS_DIR="$BUILD_DIR/scripts"
TEMPLATES_DIR="$BUILD_DIR/pkg-templates"
DIST_DIR="dist"
OFFICIAL_MCP_DIR="official-notion-mcp"

# Functions
log() {
    echo -e "${BLUE}[$(date '+%H:%M:%S')]${NC} $1"
}

success() {
    echo -e "${GREEN}✅ $1${NC}"
}

warning() {
    echo -e "${YELLOW}⚠️ $1${NC}"
}

error() {
    echo -e "${RED}❌ $1${NC}"
    exit 1
}

# Clean previous build
clean_build() {
    log "Cleaning previous build artifacts..."
    # Preserve existing TypeScript build if it exists
    if [ -d "build" ] && [ -f "build/index.js" ]; then
        log "Preserving existing TypeScript build"
        mv build ts-build-preserve
    fi
    rm -rf "$BUILD_DIR"
    rm -rf "$DIST_DIR"
    mkdir -p "$DIST_DIR"
    # Restore TypeScript build if it was preserved
    if [ -d "ts-build-preserve" ]; then
        log "Restoring TypeScript build"
        mv ts-build-preserve build
    fi
    mkdir -p "$STAGING_DIR"
    mkdir -p "$SCRIPTS_DIR"
    mkdir -p "$TEMPLATES_DIR"
    success "Build environment cleaned"
}

# Check prerequisites
check_prerequisites() {
    log "Checking prerequisites..."
    
    # Check Node.js
    if ! command -v node >/dev/null 2>&1; then
        error "Node.js is not installed or not in PATH"
    fi
    
    # Check npm
    if ! command -v npm >/dev/null 2>&1; then
        error "npm is not installed or not in PATH"
    fi
    
    # Check package.json
    if [ ! -f "package.json" ]; then
        error "package.json not found. Run this script from the project root."
    fi
    
    # Check for pkgbuild (macOS only)
    if ! command -v pkgbuild >/dev/null 2>&1; then
        error "pkgbuild not found. This script requires macOS with Xcode Command Line Tools."
    fi
    
    # Check for productbuild (macOS only)
    if ! command -v productbuild >/dev/null 2>&1; then
        error "productbuild not found. This script requires macOS with Xcode Command Line Tools."
    fi
    
    success "All prerequisites met"
}

# Get version from package.json
get_version() {
    VERSION=$(node -p "require('./package.json').version")
    log "Building version: $VERSION"
}

# Install dependencies and build
build_project() {
    # Build the official Notion MCP server
    if [ ! -d "$OFFICIAL_MCP_DIR/node_modules" ]; then
        log "Installing dependencies for official Notion MCP server..."
        cd "$OFFICIAL_MCP_DIR" && npm ci || error "Failed to install dependencies"
        cd ..
    else
        log "Dependencies already installed for official Notion MCP server"
    fi
    
    # Check if build is needed
    if [ ! -f "$OFFICIAL_MCP_DIR/bin/cli.mjs" ]; then
        log "Building official Notion MCP server (no existing build found)..."
        cd "$OFFICIAL_MCP_DIR" && npm run build || error "Failed to build Notion MCP server"
        cd ..
    else
        # Check if any source files are newer than the build
        if find "$OFFICIAL_MCP_DIR/src" -newer "$OFFICIAL_MCP_DIR/bin/cli.mjs" 2>/dev/null | grep -q .; then
            log "Building official Notion MCP server (source files changed)..."
            cd "$OFFICIAL_MCP_DIR" && npm run build || error "Failed to build Notion MCP server"
            cd ..
        else
            log "Official Notion MCP server build is up-to-date, skipping compilation"
        fi
    fi
    
    success "Project built successfully"
}

# Create package payload
create_payload() {
    log "Creating package payload..."
    
    # Create staging directory structure
    mkdir -p "$STAGING_DIR"
    
    # Copy the contents of official Notion MCP server (not the directory itself)
    log "Copying official Notion MCP server contents..."
    cp -r "$OFFICIAL_MCP_DIR"/* "$STAGING_DIR/"
    
    # Handle Node.js bundling for standalone builds
    if [ "$BUILD_STANDALONE" = "true" ]; then
        log "📦 Including Node.js installer for standalone build..."
        if [ -d "build/nodejs-bundle" ]; then
            # Copy Node.js installer to payload
            mkdir -p "$STAGING_DIR/nodejs-bundle"
            cp -r build/nodejs-bundle/* "$STAGING_DIR/nodejs-bundle/"
            success "Node.js installer included in standalone payload"
        else
            warning "Node.js bundle not found - standalone build may not work correctly"
        fi
    fi
    
    # Copy Mac app for postinstall script access
    if [ -d "build/app-export" ]; then
        mkdir -p "$STAGING_DIR/build"
        cp -R "build/app-export" "$STAGING_DIR/build/"
    fi
    
    # Copy packaging files
    cp package.json "$STAGING_DIR/"
    [ -f "package-lock.json" ] && cp package-lock.json "$STAGING_DIR/"
    
    # Copy documentation
    cp README.md "$STAGING_DIR/" 2>/dev/null || warning "README.md not found"
    cp LICENSE "$STAGING_DIR/" 2>/dev/null || warning "LICENSE not found"
    
    success "Package payload created"
    
    # Debug: Show payload structure
    log "Payload structure:"
    find "$PKG_ROOT" -type f | head -20
    log "Payload sizes:"
    du -sh "$STAGING_DIR"/*
}

# Copy installation scripts
copy_scripts() {
    log "Copying installation scripts..."
    
    # Check if scripts exist
    if [ ! -f "scripts/preinstall.sh" ] || [ ! -f "scripts/postinstall.sh" ]; then
        error "Installation scripts not found. Please ensure scripts/preinstall.sh and scripts/postinstall.sh exist."
    fi
    
    # Copy scripts without .sh extension (required by pkgbuild)
    cp scripts/preinstall.sh "$SCRIPTS_DIR/preinstall"
    cp scripts/postinstall.sh "$SCRIPTS_DIR/postinstall"
    chmod +x "$SCRIPTS_DIR/preinstall"
    chmod +x "$SCRIPTS_DIR/postinstall"
    
    success "Installation scripts copied"
}

# Copy PKG templates
copy_templates() {
    log "Copying PKG templates..."
    
    # Check if templates exist
    if [ ! -f "pkg-templates/Distribution.xml" ]; then
        error "PKG templates not found. Please ensure pkg-templates/Distribution.xml exists."
    fi
    
    # Copy all template files
    cp -r pkg-templates/* "$TEMPLATES_DIR/"
    
    success "PKG templates copied"
}

# Build the PKG installer
build_pkg() {
    log "Building PKG installer..."
    
    COMPONENT_PKG="$BUILD_DIR/$PACKAGE_NAME-component.pkg"
    PKG_FILE="$DIST_DIR/$PACKAGE_NAME-$VERSION.pkg"
    
    # First create the component package
    pkgbuild \
        --root "$PKG_ROOT" \
        --scripts "$SCRIPTS_DIR" \
        --identifier "com.mirrorweb.notion-mcp-server" \
        --version "$VERSION" \
        --install-location "/" \
        "$COMPONENT_PKG" || error "Failed to create component package"
    
    # Then create the product archive with Distribution.xml
    productbuild \
        --distribution "$TEMPLATES_DIR/Distribution.xml" \
        --package-path "$BUILD_DIR/" \
        --resources "$TEMPLATES_DIR" \
        "$PKG_FILE" || error "Failed to create PKG installer"
    
    success "PKG installer created: $PKG_FILE"
    
    # Apply icon to PKG file
    if [ -f "$TEMPLATES_DIR/NotionIcon.icns" ]; then
        log "Applying Notion icon to PKG file..."
        # Use proper method to set PKG file icon
        if command -v DeRez >/dev/null 2>&1 && command -v Rez >/dev/null 2>&1 && command -v SetFile >/dev/null 2>&1; then
            # First ensure the icon file has the icon resource
            sips -i "$TEMPLATES_DIR/NotionIcon.icns" >/dev/null 2>&1 || true
            # Extract icon resource and apply to PKG
            if DeRez -only icns "$TEMPLATES_DIR/NotionIcon.icns" > temp_icon.r 2>/dev/null && \
               Rez -append temp_icon.r -o "$PKG_FILE" 2>/dev/null && \
               rm -f temp_icon.r 2>/dev/null && \
               SetFile -a C "$PKG_FILE" 2>/dev/null; then
                success "Icon applied to PKG file"
            else
                log "Note: Could not apply icon to PKG file"
            fi
        else
            log "Note: Required tools (DeRez, Rez, SetFile) not available, skipping icon application"
        fi
    else
        log "Note: No icon file found, PKG will use default icon"
    fi
    
    # Show PKG details
    log "PKG Details:"
    ls -lh "$PKG_FILE"
    log "PKG Contents (first 20 files):"
    pkgutil --payload-files "$COMPONENT_PKG" | head -20
}

# Load environment variables from .env.test.local if it exists
load_env_vars() {
    if [ -f ".env.test.local" ]; then
        log "Loading environment variables from .env.test.local..."
        set -a  # automatically export all variables
        source .env.test.local
        set +a  # stop automatically exporting
        success "Environment variables loaded from .env.test.local"
    else
        log "No .env.test.local file found, using environment variables"
    fi
}

# Build Mac App
build_mac_app() {
    if command -v xcodebuild &> /dev/null && [ -d "NotionConfigurator" ]; then
        log "Building Mac app..."
        
        # Load environment variables before building
        load_env_vars
        
        # Check if we can build the Mac app
        if ./scripts/build-mac-app.sh; then
            success "Mac app built successfully"
        else
            warning "Mac app build failed, continuing without it"
        fi
    else
        warning "Xcode not available or NotionConfigurator project not found, skipping Mac app build"
    fi
}

# Copy Mac App to payload
copy_mac_app() {
    if [ -d "build/app-export/NotionConfigurator.app" ]; then
        log "Including Mac app in PKG..."
        
        # Create Applications folder in payload
        mkdir -p "$PKG_ROOT/Applications"
        
        # Copy the Mac app 
        cp -R "build/app-export/NotionConfigurator.app" "$PKG_ROOT/Applications/NotionConfigurator.app"
        
        success "Mac app included in PKG"
    else
        log "Mac app not found at build/app-export/NotionConfigurator.app, PKG will not include it"
    fi
}

# Validate the PKG
validate_pkg() {
    PKG_FILE="$DIST_DIR/$PACKAGE_NAME-$VERSION.pkg"
    
    log "Validating PKG installer..."
    
    # Check if file exists and has reasonable size
    if [ ! -f "$PKG_FILE" ]; then
        error "PKG file not found: $PKG_FILE"
    fi
    
    PKG_SIZE=$(stat -f%z "$PKG_FILE")
    if [ "$PKG_SIZE" -lt 1000 ]; then
        error "PKG file seems too small: $PKG_SIZE bytes"
    fi
    
    log "PKG size: $PKG_SIZE bytes"
    
    # Check signatures (will show unsigned for local builds)
    log "Checking PKG signatures..."
    if pkgutil --check-signature "$PKG_FILE" >/dev/null 2>&1; then
        success "PKG has valid signatures"
        pkgutil --check-signature "$PKG_FILE" | head -5
    else
        warning "PKG is unsigned (expected for local builds)"
    fi
    
    success "PKG validation completed"
}

# Show completion message
show_completion() {
    PKG_FILE="$DIST_DIR/$PACKAGE_NAME-$VERSION.pkg"
    
    echo ""
    echo -e "${GREEN}🎉 PKG Build Completed Successfully!${NC}"
    echo ""
    echo "Build Details:"
    echo "  Version: $VERSION"
    echo "  PKG File: $PKG_FILE"
    echo "  Size: $(ls -lh "$PKG_FILE" | awk '{print $5}')"
    echo ""
    echo "Next Steps:"
    echo "  1. Test the installation: sudo installer -pkg \"$PKG_FILE\" -target /"
    echo "  2. Or double-click the PKG file to install via GUI"
    echo "  3. Check installation in ~/.mcp/notion"
    echo "  4. Configure OAuth2 credentials in Claude Desktop"
    echo ""
    echo "Note: This is an unsigned PKG for local testing only."
    echo "For production, use the GitHub Actions workflow with signing certificates."
}

# Main execution
main() {
    echo ""
    echo -e "${BLUE}🔨 Notion MCP Server - Local PKG Builder${NC}"
    echo ""
    
    check_prerequisites
    get_version
    clean_build
    build_project
    create_payload
    copy_scripts
    copy_templates
    build_mac_app
    copy_mac_app
    build_pkg
    validate_pkg
    show_completion
}

# Check if script is being run from project root
if [ ! -f "package.json" ] || [ ! -d "official-notion-mcp" ]; then
    error "Please run this script from the project root directory"
fi

# Run main function
main "$@"