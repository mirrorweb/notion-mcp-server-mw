#!/bin/bash

# create-missing-release.sh - Create the missing v1.1.2 release
# This script fixes the current situation where package.json is at v1.1.2 but no release exists

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🔧 Creating Missing Release for Current Version${NC}"
echo "=========================================="

# Get current version from package.json
CURRENT_VERSION=$(node -p "require('./package.json').version")
TAG_NAME="v$CURRENT_VERSION"

echo -e "${YELLOW}📋 Current version from package.json: ${CURRENT_VERSION}${NC}"
echo -e "${YELLOW}🏷️ Target tag: ${TAG_NAME}${NC}"

# Check if tag already exists
if git tag --list | grep -q "^$TAG_NAME$"; then
    echo -e "${RED}❌ Tag $TAG_NAME already exists${NC}"
    echo -e "${YELLOW}Existing tags:${NC}"
    git tag --list | grep -E "^v[0-9]" | sort -V | tail -5
    exit 1
fi

# Check for uncommitted changes
if ! git diff-index --quiet HEAD --; then
    echo -e "${RED}❌ You have uncommitted changes. Please commit or stash them first.${NC}"
    git status --porcelain
    exit 1
fi

# Create and push the tag
echo -e "${BLUE}🏷️ Creating tag ${TAG_NAME}...${NC}"
git tag -a "$TAG_NAME" -m "chore: release $TAG_NAME

Auto-generated release to sync with package.json version.

This release includes:
- Version synchronization across all project files
- GitHub Actions workflow for Kandji deployment  
- Automated version sync script
- Enhanced build and release process"

echo -e "${BLUE}📤 Pushing tag to GitHub...${NC}"
git push origin "$TAG_NAME"

# Create the release using GitHub CLI
echo -e "${BLUE}🚀 Creating GitHub release...${NC}"
gh release create "$TAG_NAME" \
    --title "Notion MCP Server $TAG_NAME" \
    --notes "## Notion MCP Server $TAG_NAME

### 🔄 Version Sync Release

This release was created to synchronize the repository with the current package.json version ($CURRENT_VERSION).

### 🆕 Recent improvements:
- **🔒 Read-Only Mode (Default)**: Server now runs in read-only mode by default for enhanced security
- **⚡ Write Operations Control**: Set \`NOTION_ALLOW_WRITE=true\` to enable write operations when needed
- **🛡️ Enhanced Security**: Prevents accidental data modification while maintaining full read access
- **🚀 Kandji Deployment**: Automated PKG deployment to Kandji MDM
- **🔧 Version Sync**: Automated version synchronization across all project files

### 📦 Installation:

1. Download the \`notion-mcp-server-${CURRENT_VERSION}.pkg\` file (will be available once build completes)
2. Double-click to install or run: \`sudo installer -pkg notion-mcp-server-${CURRENT_VERSION}.pkg -target /\`
3. Configure your Notion OAuth2 credentials in Claude Desktop
4. Restart Claude Desktop

### 🔧 Requirements:

• macOS 10.15 or later
• Node.js 18 or later
• Claude Desktop  
• Notion OAuth2 credentials (NOTION_CLIENT_ID, NOTION_REFRESH_TOKEN, NOTION_INSTANCE_URL)

---

*The PKG file will be attached automatically once the build workflow completes.*"

echo -e "${GREEN}✅ Release $TAG_NAME created successfully!${NC}"
echo ""
echo -e "${YELLOW}📋 Next steps:${NC}"
echo "1. The build-and-release workflow should start automatically"
echo "2. Wait for the PKG file to be built and attached (~5 minutes)"
echo "3. The Kandji deployment can then be triggered manually or automatically"
echo ""
echo -e "${BLUE}🔗 View release: $(gh release view $TAG_NAME --web --json url --jq .url)${NC}"