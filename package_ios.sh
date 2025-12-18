#!/bin/bash

# XJ Music iOS IPA 打包脚本
# 用于创建可分发的 iOS 应用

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
VERSION="1.1"
PROJECT_FILE="${PROJECT_NAME}.xcodeproj/project.pbxproj"
ORIGINAL_BUNDLE_ID="com.xiaojieyahu.Xjmusic"
RESTORE_BUNDLE_ID=false

# 证书配置
CERT_FILE="J6I1IP_证书文件（密码1）.p12"
PROVISION_FILE="J6I1IP_描述文件.mobileprovision"
CERT_PASSWORD="1"
KEYCHAIN_NAME="temp_keychain_$$"
KEYCHAIN_PASSWORD="temp_password_$$"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}XJ Music iOS IPA 打包${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# 检查证书文件
if [ ! -f "$CERT_FILE" ]; then
    echo -e "${RED}❌ 错误: 未找到证书文件 $CERT_FILE${NC}"
    exit 1
fi

if [ ! -f "$PROVISION_FILE" ]; then
    echo -e "${RED}❌ 错误: 未找到描述文件 $PROVISION_FILE${NC}"
    exit 1
fi

echo -e "${GREEN}✓ 找到证书文件: $CERT_FILE${NC}"
echo -e "${GREEN}✓ 找到描述文件: $PROVISION_FILE${NC}"

# 获取描述文件信息
echo -e "${YELLOW}[1/7] 解析描述文件...${NC}"
PROVISION_BUNDLE_ID=$(security cms -D -i "$PROVISION_FILE" 2>/dev/null | plutil -extract Entitlements.application-identifier raw - 2>/dev/null)
PROVISION_UUID=$(security cms -D -i "$PROVISION_FILE" 2>/dev/null | plutil -extract UUID raw - 2>/dev/null)
if [ -z "$PROVISION_UUID" ]; then
    PROVISION_UUID=$(grep -aA1 UUID "$PROVISION_FILE" | grep -o "[-A-Z0-9]\{36\}" | head -1)
fi
TEAM_ID=$(security cms -D -i "$PROVISION_FILE" 2>/dev/null | plutil -extract ApplicationIdentifierPrefix.0 raw - 2>/dev/null)

echo -e "${GREEN}✓ 描述文件 Bundle ID: $PROVISION_BUNDLE_ID${NC}"
echo -e "${GREEN}✓ Team ID: $TEAM_ID${NC}"
echo -e "${GREEN}✓ Provision UUID: $PROVISION_UUID${NC}"

# 强制修改 Bundle ID 以匹配描述文件
PROJECT_BUNDLE_ID="xiaojieyahu.Xjmusic"
PROVISION_BUNDLE_ID_SHORT=$(echo "$PROVISION_BUNDLE_ID" | sed "s/^$TEAM_ID\.//")

if [ "$PROVISION_BUNDLE_ID" != "$TEAM_ID.$PROJECT_BUNDLE_ID" ] && [ "$PROVISION_BUNDLE_ID" != "$PROJECT_BUNDLE_ID" ]; then
    echo -e "${YELLOW}⚠️  Bundle ID 不匹配，强制修改以匹配描述文件${NC}"
    echo -e "  原项目 Bundle ID: $PROJECT_BUNDLE_ID"
    echo -e "  描述文件 Bundle ID: $PROVISION_BUNDLE_ID"
    echo -e "  修改为: $PROVISION_BUNDLE_ID_SHORT"
    
    # 备份项目文件
    cp "$PROJECT_FILE" "${PROJECT_FILE}.backup"
    
    # 强制修改项目文件中的 Bundle ID
    sed -i '' "s/PRODUCT_BUNDLE_IDENTIFIER = com\.xiaojieyahu\.Xjmusic;/PRODUCT_BUNDLE_IDENTIFIER = $PROVISION_BUNDLE_ID_SHORT;/g" "$PROJECT_FILE"
    echo -e "${GREEN}✓ 已强制修改项目 Bundle ID${NC}"
    PROJECT_BUNDLE_ID="$PROVISION_BUNDLE_ID_SHORT"
    RESTORE_BUNDLE_ID=true
fi

# 创建临时钥匙串
echo -e "${YELLOW}[2/7] 设置证书和钥匙串...${NC}"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_NAME" 2>/dev/null || true
security set-keychain-settings -lut 21600 "$KEYCHAIN_NAME"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_NAME"

# 导入证书
echo -e "${YELLOW}导入证书...${NC}"
security import "$CERT_FILE" -k "$KEYCHAIN_NAME" -P "$CERT_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security 2>/dev/null || true
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN_NAME" 2>/dev/null || true

# 获取证书名称
CERT_IDENTITY=$(security find-identity -v -p codesigning "$KEYCHAIN_NAME" | grep "iPhone" | head -1 | sed 's/.*"\(.*\)".*/\1/')

if [ -z "$CERT_IDENTITY" ]; then
    echo -e "${YELLOW}尝试查找其他证书...${NC}"
    CERT_IDENTITY=$(security find-identity -v -p codesigning "$KEYCHAIN_NAME" | head -1 | sed 's/.*"\(.*\)".*/\1/')
fi

if [ -z "$CERT_IDENTITY" ]; then
    echo -e "${RED}❌ 错误: 无法找到有效的代码签名证书${NC}"
    security delete-keychain "$KEYCHAIN_NAME" 2>/dev/null || true
    exit 1
fi

echo -e "${GREEN}✓ 找到证书: $CERT_IDENTITY${NC}"

# 安装描述文件
echo -e "${YELLOW}[3/7] 安装描述文件...${NC}"
PROVISION_DIR="$HOME/Library/MobileDevice/Provisioning Profiles"
mkdir -p "$PROVISION_DIR"
PROVISION_PATH="$PROVISION_DIR/$PROVISION_UUID.mobileprovision"
cp "$PROVISION_FILE" "$PROVISION_PATH"
chmod 644 "$PROVISION_PATH"
echo -e "${GREEN}✓ 描述文件已安装到: $PROVISION_PATH${NC}"

# 清理之前的构建
echo -e "${YELLOW}[4/7] 清理之前的构建...${NC}"
rm -rf "${BUILD_DIR}/DerivedData"
rm -rf "${ARCHIVE_DIR}"
mkdir -p "${ARCHIVE_DIR}"

# 构建 Archive
echo -e "${YELLOW}[5/7] 构建 Archive...${NC}"
ARCHIVE_PATH="${BUILD_DIR}/Xjmusic.xcarchive"

echo -e "${YELLOW}开始构建 Archive...${NC}"
xcodebuild archive \
    -project "${PROJECT_NAME}.xcodeproj" \
    -scheme "${SCHEME_NAME}" \
    -configuration "${CONFIGURATION}" \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    CODE_SIGN_IDENTITY="$CERT_IDENTITY" \
    CODE_SIGN_STYLE=Manual \
    PROVISIONING_PROFILE_SPECIFIER="$PROVISION_UUID" \
    PROVISIONING_PROFILE="$PROVISION_PATH" \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    PRODUCT_BUNDLE_IDENTIFIER="$PROVISION_BUNDLE_ID_SHORT" \
    CODE_SIGNING_ALLOWED=YES \
    2>&1 | tee "${BUILD_DIR}/archive.log" > /dev/null

# 检查构建结果
if grep -q "ARCHIVE SUCCEEDED" "${BUILD_DIR}/archive.log"; then
    echo -e "${GREEN}✓ Archive 构建成功${NC}"
elif grep -q "CodeSign.*failed\|Command CodeSign failed" "${BUILD_DIR}/archive.log"; then
    echo -e "${RED}❌ 代码签名失败，查看详细错误:${NC}"
    grep -A 10 "CodeSign\|codesign" "${BUILD_DIR}/archive.log" | tail -30
    echo -e "${YELLOW}尝试查看完整错误信息...${NC}"
    tail -50 "${BUILD_DIR}/archive.log" | grep -B 5 -A 10 "error\|Error\|failed\|Failed"
fi

if [ ! -d "$ARCHIVE_PATH" ]; then
    echo -e "${RED}❌ Archive 构建失败${NC}"
    echo -e "${YELLOW}尝试使用自动签名...${NC}"
    
    xcodebuild archive \
        -project "${PROJECT_NAME}.xcodeproj" \
        -scheme "${SCHEME_NAME}" \
        -configuration "${CONFIGURATION}" \
        -destination "generic/platform=iOS" \
        -archivePath "$ARCHIVE_PATH" \
        -derivedDataPath "${BUILD_DIR}/DerivedData" \
        CODE_SIGN_STYLE=Automatic \
        DEVELOPMENT_TEAM="$TEAM_ID" \
        2>&1 | grep -E "(error|warning|Archive Succeeded|BUILD)" | tail -20
fi

if [ ! -d "$ARCHIVE_PATH" ]; then
    echo -e "${RED}❌ Archive 构建失败，请检查:${NC}"
    echo -e "  1. Bundle ID 是否匹配"
    echo -e "  2. 证书是否有效"
    echo -e "  3. 描述文件是否匹配"
    # 恢复 Bundle ID
    if [ "$RESTORE_BUNDLE_ID" = true ] && [ -f "${PROJECT_FILE}.backup" ]; then
        mv "${PROJECT_FILE}.backup" "$PROJECT_FILE"
    fi
    security delete-keychain "$KEYCHAIN_NAME" 2>/dev/null || true
    exit 1
fi

echo -e "${GREEN}✓ Archive 构建成功${NC}"

# 导出 IPA
echo -e "${YELLOW}[6/7] 导出 IPA...${NC}"
EXPORT_DIR="${BUILD_DIR}/export"
rm -rf "$EXPORT_DIR"
mkdir -p "$EXPORT_DIR"

# 创建 ExportOptions.plist
cat > "${EXPORT_DIR}/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>ad-hoc</string>
    <key>teamID</key>
    <string>$TEAM_ID</string>
    <key>signingStyle</key>
    <string>manual</string>
    <key>signingCertificate</key>
    <string>$CERT_IDENTITY</string>
    <key>provisioningProfiles</key>
    <dict>
        <key>$PROVISION_BUNDLE_ID_SHORT</key>
        <string>$PROVISION_UUID</string>
    </dict>
</dict>
</plist>
EOF

echo -e "${YELLOW}ExportOptions.plist 配置:${NC}"
echo -e "  Bundle ID: $PROVISION_BUNDLE_ID_SHORT"
echo -e "  Provision UUID: $PROVISION_UUID"
echo -e "  Certificate: $CERT_IDENTITY"

xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_DIR" \
    -exportOptionsPlist "${EXPORT_DIR}/ExportOptions.plist" \
    2>&1 | grep -E "(error|warning|Export Succeeded|exportArchive)" | tail -20

IPA_PATH=$(find "$EXPORT_DIR" -name "*.ipa" | head -1)

if [ -z "$IPA_PATH" ]; then
    echo -e "${YELLOW}尝试使用自动签名导出...${NC}"
    
    cat > "${EXPORT_DIR}/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>ad-hoc</string>
    <key>teamID</key>
    <string>$TEAM_ID</string>
    <key>signingStyle</key>
    <string>automatic</string>
</dict>
</plist>
EOF
    
    xcodebuild -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportPath "$EXPORT_DIR" \
        -exportOptionsPlist "${EXPORT_DIR}/ExportOptions.plist" \
        2>&1 | tail -30
    
    IPA_PATH=$(find "$EXPORT_DIR" -name "*.ipa" | head -1)
fi

if [ -z "$IPA_PATH" ]; then
    echo -e "${RED}❌ IPA 导出失败${NC}"
    echo -e "${YELLOW}请检查:${NC}"
    echo -e "  1. Bundle ID 是否与描述文件匹配"
    echo -e "  2. 证书和描述文件是否匹配"
    echo -e "  3. 查看上面的错误信息"
    # 恢复 Bundle ID
    if [ "$RESTORE_BUNDLE_ID" = true ] && [ -f "${PROJECT_FILE}.backup" ]; then
        mv "${PROJECT_FILE}.backup" "$PROJECT_FILE"
    fi
    security delete-keychain "$KEYCHAIN_NAME" 2>/dev/null || true
    exit 1
fi

# 复制 IPA 到归档目录
echo -e "${YELLOW}[7/7] 复制 IPA...${NC}"
IPA_NAME="${PROJECT_NAME}-iOS-v${VERSION}.ipa"
cp "$IPA_PATH" "${ARCHIVE_DIR}/${IPA_NAME}"
IPA_SIZE=$(du -sh "${ARCHIVE_DIR}/${IPA_NAME}" | cut -f1)
echo -e "${GREEN}✓ IPA 已创建: ${ARCHIVE_DIR}/${IPA_NAME} (${IPA_SIZE})${NC}"

# 恢复 Bundle ID（如果修改过）
if [ "$RESTORE_BUNDLE_ID" = true ]; then
    echo -e "${YELLOW}恢复项目 Bundle ID...${NC}"
    if [ -f "${PROJECT_FILE}.backup" ]; then
        mv "${PROJECT_FILE}.backup" "$PROJECT_FILE"
        echo -e "${GREEN}✓ Bundle ID 已恢复${NC}"
    fi
fi

# 清理临时钥匙串
echo -e "${YELLOW}清理临时文件...${NC}"
security delete-keychain "$KEYCHAIN_NAME" 2>/dev/null || true
echo -e "${GREEN}✓ 清理完成${NC}"

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✅ IPA 打包完成!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${BLUE}IPA 位置:${NC}"
echo -e "  ${ARCHIVE_DIR}/${IPA_NAME}"
echo ""
echo -e "${YELLOW}安装方式:${NC}"
echo -e "  1. 使用 Finder (macOS Catalina+): 连接设备后，在 Finder 中选择设备，拖拽 IPA 安装"
echo -e "  2. 使用 Xcode: Window > Devices and Simulators > 选择设备 > 点击 + 号安装"
echo -e "  3. 使用第三方工具: 如爱思助手、3uTools 等"
echo -e "  4. 使用 AltStore/AltServer 安装"
echo ""
