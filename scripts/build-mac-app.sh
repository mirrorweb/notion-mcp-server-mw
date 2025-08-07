#!/bin/bash

# Build script for MirrorWeb Notion Configurator Mac App
# This script builds the Mac app and prepares it for distribution

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
APP_NAME="MirrorWeb Notion Configurator"
XCODE_PROJECT="NotionConfigurator/NotionConfigurator.xcodeproj"
SCHEME="NotionConfigurator"
BUILD_CONFIG="Release"
ARCHIVE_PATH="build/NotionConfigurator.xcarchive"
EXPORT_PATH="build/app-export"
APP_PATH="$EXPORT_PATH/NotionConfigurator.app"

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

# Check prerequisites
check_prerequisites() {
    log "Checking prerequisites..."
    
    # Check if Xcode is installed
    if ! command -v xcodebuild &> /dev/null; then
        error "Xcode command line tools not installed. Install with: xcode-select --install"
    fi
    
    # Check if project exists
    if [ ! -d "$XCODE_PROJECT" ]; then
        error "Xcode project not found at $XCODE_PROJECT"
    fi
    
    success "Prerequisites check passed"
}

# Clean previous builds
clean_build() {
    log "Cleaning previous build artifacts..."
    rm -rf build/NotionConfigurator.xcarchive
    rm -rf build/app-export
    rm -rf build/NotionConfigurator.app
    mkdir -p build
    success "Build directory cleaned"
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

# Update client credentials if provided
update_credentials() {
    if [ ! -z "$MW_NOTION_CLIENT_ID" ] && [ ! -z "$MW_NOTION_CLIENT_SECRET" ]; then
        log "Updating OAuth credentials in source code..."
        
        # Update OAuthManager.swift with actual client ID and secret
        sed -i '' "s/YOUR_CLIENT_ID/$MW_NOTION_CLIENT_ID/g" "NotionConfigurator/NotionConfigurator/OAuthManager.swift"
        sed -i '' "s/YOUR_CLIENT_SECRET/$MW_NOTION_CLIENT_SECRET/g" "NotionConfigurator/NotionConfigurator/OAuthManager.swift"
        
        # Update ConfigManager.swift with actual client ID and secret
        sed -i '' "s/YOUR_CLIENT_ID/$MW_NOTION_CLIENT_ID/g" "NotionConfigurator/NotionConfigurator/ConfigManager.swift"
        sed -i '' "s/YOUR_CLIENT_SECRET/$MW_NOTION_CLIENT_SECRET/g" "NotionConfigurator/NotionConfigurator/ConfigManager.swift"
        
        success "OAuth credentials updated"
    elif [ ! -z "$NOTION_CLIENT_ID" ] && [ ! -z "$NOTION_CLIENT_SECRET" ]; then
        # Fallback to non-prefixed env vars for backward compatibility
        log "Using non-prefixed environment variables..."
        
        sed -i '' "s/YOUR_CLIENT_ID/$NOTION_CLIENT_ID/g" "NotionConfigurator/NotionConfigurator/OAuthManager.swift"
        sed -i '' "s/YOUR_CLIENT_ID/$NOTION_CLIENT_ID/g" "NotionConfigurator/NotionConfigurator/ConfigManager.swift"
        sed -i '' "s/YOUR_CLIENT_SECRET/$NOTION_CLIENT_SECRET/g" "NotionConfigurator/NotionConfigurator/ConfigManager.swift"
        
        success "OAuth credentials updated"
    else
        warning "MW_NOTION_CLIENT_ID and MW_NOTION_CLIENT_SECRET not provided, using placeholders"
    fi
}

# Archive the app
archive_app() {
    log "Archiving app..."
    
    # Check if we want to skip code signing for local development
    if [ "$SKIP_CODE_SIGNING" = "true" ]; then
        log "Skipping code signing for local development..."
        xcodebuild archive \
            -project "$XCODE_PROJECT" \
            -scheme "$SCHEME" \
            -configuration "$BUILD_CONFIG" \
            -archivePath "$ARCHIVE_PATH" \
            -destination "generic/platform=macOS" \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGNING_ALLOWED=NO || error "Archive failed"
    elif [ ! -z "$MW_APPLE_APPLICATION_IDENTITY" ]; then
        # Build unsigned first, then sign manually to avoid provisioning profile issues
        log "Building unsigned app for CI, will sign manually..."
        xcodebuild archive \
            -project "$XCODE_PROJECT" \
            -scheme "$SCHEME" \
            -configuration "$BUILD_CONFIG" \
            -archivePath "$ARCHIVE_PATH" \
            -destination "generic/platform=macOS" \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGNING_ALLOWED=NO || error "Archive failed"
            
        # Extract the unsigned app from archive
        log "Extracting unsigned app from archive..."
        UNSIGNED_APP_PATH="$ARCHIVE_PATH/Products/Applications/NotionConfigurator.app"
        
        # Sign the app manually with proper entitlements
        log "Signing app manually with Developer ID certificate..."
        codesign --force --sign "$MW_APPLE_APPLICATION_IDENTITY" \
            --entitlements "NotionConfigurator/NotionConfigurator/NotionConfigurator.entitlements" \
            --options runtime --timestamp \
            "$UNSIGNED_APP_PATH" || error "Manual signing failed"
            
        # Verify the signature
        log "Verifying app signature..."
        codesign --verify --verbose "$UNSIGNED_APP_PATH" || error "Signature verification failed"
    else
        # Use automatic signing when no identity specified
        xcodebuild archive \
            -project "$XCODE_PROJECT" \
            -scheme "$SCHEME" \
            -configuration "$BUILD_CONFIG" \
            -archivePath "$ARCHIVE_PATH" \
            -destination "generic/platform=macOS" \
            -allowProvisioningUpdates \
            DEVELOPMENT_TEAM="$MW_APPLE_TEAM_ID" \
            CODE_SIGN_STYLE=Automatic || error "Archive failed"
    fi
    
    success "App archived successfully"
}

# Export the app
export_app() {
    if [ "$SKIP_CODE_SIGNING" = "true" ]; then
        log "Skipping export for unsigned app, copying directly from archive..."
        
        # Copy the app directly from the archive
        mkdir -p "$EXPORT_PATH"
        cp -R "$ARCHIVE_PATH/Products/Applications/NotionConfigurator.app" "$EXPORT_PATH/"
        
        success "App copied from archive successfully"
        return
    fi
    
    # For CI builds with manual signing, copy directly since we already have a properly signed app
    if [ ! -z "$MW_APPLE_APPLICATION_IDENTITY" ]; then
        log "CI build with manual signing detected, copying signed app directly from archive..."
        
        # Copy the already-signed app directly from the archive
        mkdir -p "$EXPORT_PATH"
        cp -R "$ARCHIVE_PATH/Products/Applications/NotionConfigurator.app" "$EXPORT_PATH/"
        
        success "Manually signed app copied from archive successfully"
        return
    fi
    
    log "Exporting app..."
    
    # Create export options plist
    cat > build/ExportOptions.plist << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>teamID</key>
    <string>$MW_APPLE_TEAM_ID</string>
    <key>signingStyle</key>
    <string>manual</string>
    <key>signingCertificate</key>
    <string>Developer ID Application</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>thinning</key>
    <string>&lt;none&gt;</string>
</dict>
</plist>
EOF
    
    xcodebuild -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$EXPORT_PATH" \
        -exportOptionsPlist build/ExportOptions.plist || error "Export failed"
    
    success "App exported successfully"
}

# Notarize the app
notarize_app() {
    if [ "$SKIP_CODE_SIGNING" = "true" ]; then
        log "Skipping notarization for unsigned app"
        return
    fi
    
    # Skip notarization for CI builds (app will be notarized as part of PKG)
    if [ ! -z "$MW_APPLE_APPLICATION_IDENTITY" ]; then
        log "Skipping individual app notarization for CI build (app will be notarized during PKG creation)"
        return
    fi
    
    if [ -z "$MW_APPLE_ID" ] || [ -z "$MW_APPLE_ID_PASSWORD" ]; then
        warning "Notarization credentials not provided, skipping notarization"
        return
    fi
    
    log "Notarizing app..."
    
    # Create a zip file for notarization
    cd "$EXPORT_PATH"
    zip -r "../NotionConfigurator.zip" "NotionConfigurator.app"
    cd - > /dev/null
    
    # Submit for notarization
    xcrun notarytool submit "build/NotionConfigurator.zip" \
        --apple-id "$MW_APPLE_ID" \
        --password "$MW_APPLE_ID_PASSWORD" \
        --team-id "$MW_APPLE_TEAM_ID" \
        --wait || error "Notarization failed"
    
    # Staple the notarization
    xcrun stapler staple "$APP_PATH" || error "Stapling failed"
    
    success "App notarized and stapled successfully"
}

# Verify the app
verify_app() {
    if [ "$SKIP_CODE_SIGNING" = "true" ]; then
        log "Skipping app verification for unsigned app"
        return
    fi
    
    # Skip verification for CI builds (ad-hoc signed apps)
    if [ ! -z "$MW_APPLE_APPLICATION_IDENTITY" ]; then
        log "Skipping app verification for CI build (ad-hoc signed app)"
        return
    fi
    
    log "Verifying app signature..."
    
    codesign --verify --verbose "$APP_PATH" || error "Code signature verification failed"
    
    if command -v spctl &> /dev/null; then
        spctl --assess --verbose "$APP_PATH" || error "Gatekeeper assessment failed"
    fi
    
    success "App verification passed"
}

# Create DMG (optional)
create_dmg() {
    if [ "$CREATE_DMG" = "true" ]; then
        log "Creating DMG..."
        
        # Create temporary DMG directory
        DMG_DIR="build/dmg"
        mkdir -p "$DMG_DIR"
        cp -R "$APP_PATH" "$DMG_DIR/"
        
        # Create DMG
        hdiutil create -volname "$APP_NAME" \
            -srcfolder "$DMG_DIR" \
            -ov -format UDZO \
            "build/NotionConfigurator.dmg" || error "DMG creation failed"
        
        success "DMG created successfully"
    fi
}

# Copy app to final location
finalize_build() {
    log "Finalizing build..."
    
    # Copy app to build directory
    cp -R "$APP_PATH" "build/"
    
    success "Build finalized - app available at: build/NotionConfigurator.app"
}

# Main execution
main() {
    log "Starting build process for $APP_NAME"
    
    check_prerequisites
    clean_build
    load_env_vars
    update_credentials
    archive_app
    export_app
    notarize_app
    verify_app
    create_dmg
    finalize_build
    
    success "Build process completed successfully!"
    
    if [ "$CREATE_DMG" = "true" ]; then
        log "Deliverables:"
        log "  - App: build/NotionConfigurator.app"
        log "  - DMG: build/NotionConfigurator.dmg"
    else
        log "Deliverable: build/NotionConfigurator.app"
    fi
}

# Run main function
main "$@"