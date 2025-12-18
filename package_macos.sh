#!/bin/bash

# XJ Music macOS 正式版打包脚本
# 用于创建可分发的 macOS 应用

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 项目配置
PROJECT_NAME="Xjmusic"
SCHEME_NAME="Xjmusic"
CONFIGURATION="Release"
BUILD_DIR="build"
ARCHIVE_DIR="${BUILD_DIR}/archive"
APP_NAME="${PROJECT_NAME}.app"
VERSION="1.0"
DMG_NAME="${PROJECT_NAME}-macOS-v${VERSION}.dmg"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}XJ Music macOS 正式版打包${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# 清理之前的构建
echo -e "${YELLOW}[1/5] 清理之前的构建...${NC}"
rm -rf "${BUILD_DIR}/DerivedData"
rm -rf "${ARCHIVE_DIR}"
mkdir -p "${ARCHIVE_DIR}"

# 构建 macOS 应用
echo -e "${YELLOW}[2/5] 构建 macOS Release 版本...${NC}"
xcodebuild \
    -project "${PROJECT_NAME}.xcodeproj" \
    -scheme "${SCHEME_NAME}" \
    -configuration "${CONFIGURATION}" \
    -destination "platform=macOS" \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    clean build \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    > /dev/null 2>&1

# 查找构建的 .app 文件
APP_PATH=$(find "${BUILD_DIR}/DerivedData" -name "${APP_NAME}" -type d | head -n 1)

if [ -z "$APP_PATH" ]; then
    echo -e "${RED}❌ 错误: 未找到构建的 .app 文件${NC}"
    exit 1
fi

echo -e "${GREEN}✓ 找到应用: ${APP_PATH}${NC}"

# 验证应用
echo -e "${YELLOW}[3/5] 验证应用...${NC}"
if [ ! -f "${APP_PATH}/Contents/MacOS/${PROJECT_NAME}" ]; then
    echo -e "${RED}❌ 错误: 应用可执行文件不存在${NC}"
    exit 1
fi

APP_SIZE=$(du -sh "${APP_PATH}" | cut -f1)
echo -e "${GREEN}✓ 应用大小: ${APP_SIZE}${NC}"

# 复制到归档目录
echo -e "${YELLOW}[4/5] 复制应用到归档目录...${NC}"
cp -R "${APP_PATH}" "${ARCHIVE_DIR}/"
echo -e "${GREEN}✓ 应用已复制到: ${ARCHIVE_DIR}/${APP_NAME}${NC}"

# 创建 DMG（可选）
echo ""
read -p "是否创建 DMG 安装包? (y/n): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}[5/5] 创建 DMG 安装包...${NC}"
    
    DMG_DIR="${BUILD_DIR}/dmg"
    rm -rf "${DMG_DIR}"
    mkdir -p "${DMG_DIR}"
    
    # 复制应用到 DMG 目录
    cp -R "${APP_PATH}" "${DMG_DIR}/"
    
    # 创建 Applications 链接
    ln -s /Applications "${DMG_DIR}/Applications"
    
    # 创建 DMG
    hdiutil create -volname "${PROJECT_NAME}" \
        -srcfolder "${DMG_DIR}" \
        -ov -format UDZO \
        "${BUILD_DIR}/${DMG_NAME}" \
        > /dev/null 2>&1
    
    DMG_SIZE=$(du -sh "${BUILD_DIR}/${DMG_NAME}" | cut -f1)
    echo -e "${GREEN}✓ DMG 已创建: ${BUILD_DIR}/${DMG_NAME} (${DMG_SIZE})${NC}"
else
    echo -e "${YELLOW}[5/5] 跳过 DMG 创建${NC}"
fi

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✅ 打包完成!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${BLUE}应用位置:${NC}"
echo -e "  ${ARCHIVE_DIR}/${APP_NAME}"
echo ""
if [ -f "${BUILD_DIR}/${DMG_NAME}" ]; then
    echo -e "${BLUE}DMG 位置:${NC}"
    echo -e "  ${BUILD_DIR}/${DMG_NAME}"
    echo ""
fi
echo -e "${YELLOW}提示:${NC}"
echo -e "  - 可以直接运行 .app 文件"
echo -e "  - 或拖拽到 Applications 文件夹安装"
echo ""



