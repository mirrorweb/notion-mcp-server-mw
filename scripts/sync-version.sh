#!/bin/bash

# sync-version.sh - Synchronize version numbers across all project files
# Usage: ./scripts/sync-version.sh [version]
# If no version is provided, reads from package.json

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🔄 Notion MCP Server Version Sync${NC}"
echo "=========================================="

# Get version from argument or package.json
if [ $# -eq 1 ]; then
    NEW_VERSION="$1"
    echo -e "${YELLOW}📝 Using provided version: ${NEW_VERSION}${NC}"
else
    NEW_VERSION=$(node -p "require('./package.json').version")
    echo -e "${YELLOW}📋 Reading version from package.json: ${NEW_VERSION}${NC}"
fi

# Validate semantic version format
if [[ ! $NEW_VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo -e "${RED}❌ Error: Version must be in semantic format (x.y.z)${NC}"
    exit 1
fi

echo ""
echo -e "${BLUE}🎯 Syncing all files to version: ${NEW_VERSION}${NC}"
echo ""

# Track changes
CHANGED_FILES=()

# Function to update file if content differs
update_file() {
    local file="$1"
    local old_content="$2"
    local new_content="$3"
    local description="$4"
    
    if [ "$old_content" != "$new_content" ]; then
        echo -e "${GREEN}✅ Updated: ${description}${NC}"
        CHANGED_FILES+=("$file")
        return 0
    else
        echo -e "${YELLOW}⚪ No change: ${description}${NC}"
        return 1
    fi
}

# 1. Update package.json version
echo "1. 📦 Updating package.json..."
if [ -f "package.json" ]; then
    OLD_PKG_VERSION=$(node -p "require('./package.json').version")
    if [ "$OLD_PKG_VERSION" != "$NEW_VERSION" ]; then
        npm version --no-git-tag-version "$NEW_VERSION"
        update_file "package.json" "$OLD_PKG_VERSION" "$NEW_VERSION" "package.json version"
    else
        echo -e "${YELLOW}⚪ No change: package.json already at ${NEW_VERSION}${NC}"
    fi
else
    echo -e "${RED}❌ package.json not found${NC}"
fi

# 2. Update package-lock.json via npm install
echo ""
echo "2. 🔒 Updating package-lock.json..."
npm install --package-lock-only
if [ -f "package-lock.json" ]; then
    LOCK_VERSION=$(node -p "require('./package-lock.json').version")
    update_file "package-lock.json" "previous" "$LOCK_VERSION" "package-lock.json version"
fi

# 3. Update src/index.ts MCP server version
echo ""
echo "3. 🖥️  Updating src/index.ts..."
if [ -f "src/index.ts" ]; then
    OLD_SRC_VERSION=$(grep -o 'version: "[^"]*"' src/index.ts | head -1 | sed 's/version: "\(.*\)"/\1/')
    if [ "$OLD_SRC_VERSION" != "$NEW_VERSION" ]; then
        sed -i.bak "s/version: \"[^\"]*\"/version: \"$NEW_VERSION\"/" src/index.ts
        rm -f src/index.ts.bak
        update_file "src/index.ts" "$OLD_SRC_VERSION" "$NEW_VERSION" "MCP server version"
    else
        echo -e "${YELLOW}⚪ No change: src/index.ts already at ${NEW_VERSION}${NC}"
    fi
else
    echo -e "${RED}❌ src/index.ts not found${NC}"
fi

# 4. Update Xcode project MARKETING_VERSION
echo ""
echo "4. 🍎 Updating Xcode project..."
XCODE_PROJECT="NotionConfigurator/NotionConfigurator.xcodeproj/project.pbxproj"
if [ -f "$XCODE_PROJECT" ]; then
    OLD_XCODE_VERSION=$(grep "MARKETING_VERSION = " "$XCODE_PROJECT" | head -1 | sed 's/.*MARKETING_VERSION = \([^;]*\);/\1/')
    if [ "$OLD_XCODE_VERSION" != "$NEW_VERSION" ]; then
        sed -i.bak "s/MARKETING_VERSION = [^;]*/MARKETING_VERSION = $NEW_VERSION/" "$XCODE_PROJECT"
        rm -f "${XCODE_PROJECT}.bak"
        update_file "$XCODE_PROJECT" "$OLD_XCODE_VERSION" "$NEW_VERSION" "Xcode MARKETING_VERSION"
    else
        echo -e "${YELLOW}⚪ No change: Xcode project already at ${NEW_VERSION}${NC}"
    fi
else
    echo -e "${RED}❌ Xcode project not found${NC}"
fi

# 5. Build the project to ensure everything works
echo ""
echo "5. 🔨 Testing build..."
if npm run build >/dev/null 2>&1; then
    echo -e "${GREEN}✅ Build successful${NC}"
else
    echo -e "${RED}❌ Build failed - please check TypeScript compilation${NC}"
    exit 1
fi

# Summary
echo ""
echo "=========================================="
echo -e "${BLUE}📋 Summary${NC}"
echo ""
echo -e "${GREEN}✅ Version synchronized to: ${NEW_VERSION}${NC}"

if [ ${#CHANGED_FILES[@]} -gt 0 ]; then
    echo ""
    echo -e "${YELLOW}📝 Files modified:${NC}"
    for file in "${CHANGED_FILES[@]}"; do
        echo "   • $file"
    done
    
    echo ""
    echo -e "${BLUE}💡 Next steps:${NC}"
    echo "   1. Review changes: git diff"
    echo "   2. Commit changes: git add . && git commit -m \"chore: sync version to ${NEW_VERSION}\""
    echo "   3. Create tag: git tag v${NEW_VERSION}"
    echo "   4. Push: git push origin master --tags"
else
    echo -e "${GREEN}🎉 All files already synchronized!${NC}"
fi

echo ""
echo -e "${GREEN}🚀 Version sync completed successfully!${NC}"