#!/bin/bash

# bump-version.sh - Automated version bumping and release creation
# Usage: ./scripts/bump-version.sh [patch|minor|major]

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

BUMP_TYPE=${1:-patch}

if [[ ! "$BUMP_TYPE" =~ ^(patch|minor|major)$ ]]; then
    echo -e "${RED}❌ Invalid bump type. Use: patch, minor, or major${NC}"
    exit 1
fi

echo -e "${BLUE}🚀 Automated Version Bump and Release${NC}"
echo "==========================================="

# Check for uncommitted changes
if ! git diff-index --quiet HEAD --; then
    echo -e "${RED}❌ You have uncommitted changes. Please commit or stash them first.${NC}"
    git status --porcelain
    exit 1
fi

# Get current version
CURRENT_VERSION=$(node -p "require('./package.json').version")
echo -e "${YELLOW}📋 Current version: ${CURRENT_VERSION}${NC}"

# Bump version using npm
echo -e "${BLUE}⬆️ Bumping ${BUMP_TYPE} version...${NC}"
npm version "$BUMP_TYPE" --no-git-tag-version

# Get new version
NEW_VERSION=$(node -p "require('./package.json').version")
TAG_NAME="v$NEW_VERSION"

echo -e "${GREEN}✅ Version bumped: ${CURRENT_VERSION} → ${NEW_VERSION}${NC}"

# Sync version across all files
echo -e "${BLUE}🔄 Syncing version across all project files...${NC}"
./scripts/sync-version.sh "$NEW_VERSION"

# Commit changes
echo -e "${BLUE}📝 Committing version bump...${NC}"
git add .
git commit -m "chore: bump version to $NEW_VERSION

- Update package.json to $NEW_VERSION
- Sync version across all project files
- Prepare for release $TAG_NAME"

# Create and push tag
echo -e "${BLUE}🏷️ Creating and pushing tag ${TAG_NAME}...${NC}"
git tag -a "$TAG_NAME" -m "chore: release $TAG_NAME

Release $TAG_NAME with $BUMP_TYPE version bump.

Changes in this release will be automatically populated by the release workflow."

# Push changes and tag
echo -e "${BLUE}📤 Pushing changes to GitHub...${NC}"
git push origin master
git push origin "$TAG_NAME"

echo -e "${GREEN}🎉 Version bump completed successfully!${NC}"
echo ""
echo -e "${YELLOW}📋 Summary:${NC}"
echo "  • Version: ${CURRENT_VERSION} → ${NEW_VERSION}"
echo "  • Tag: ${TAG_NAME}"
echo "  • Branch: master"
echo ""
echo -e "${YELLOW}⏳ Next steps (automated):${NC}"
echo "  1. Build and Release workflow will start automatically"
echo "  2. PKG file will be built and attached to release (~5 minutes)"
echo "  3. Auto-release workflow will trigger Kandji deployment"
echo ""
echo -e "${BLUE}🔗 Monitor progress:${NC}"
echo "  • Releases: $(gh repo view --json url -q .url)/releases"
echo "  • Actions: $(gh repo view --json url -q .url)/actions"