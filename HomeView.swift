name: Build unsigned IPA

# 触发方式：
#   1) 手动：Actions -> Build unsigned IPA -> Run workflow
#   2) 推送：改动 JianJi/**、tools/** 或 workflow 本身时自动构建。
#      说明：paths 过滤不限制分支，默认分支（网页新建仓库时首次 push 也会命中）
#      只要包含这些路径就会触发；若只希望主分支触发，可在 push 下追加
#      branches: [main]（注意有的仓库默认分支叫 master）。
on:
  workflow_dispatch:
  push:
    paths:
      - 'JianJi/**'
      - 'tools/**'
      - '.github/workflows/**'

# 同一分支重复推送时取消旧构建，避免浪费 macOS 分钟数
concurrency:
  group: "build-ipa-${{ github.ref }}"
  cancel-in-progress: true

permissions:
  contents: read

jobs:
  build:
    name: Build JianJi (Release, unsigned)
    # 说明：macos-15 自带 Xcode 16.x，可构建 iOS 16.0 部署目标的 SwiftUI 工程。
    # 如遇镜像变更，可改为 macos-14（Xcode 15.x）；两者都支持 objectVersion 56。
    runs-on: macos-15
    timeout-minutes: 30

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Select Xcode and show version
        run: |
          set -euo pipefail
          echo "Available Xcode installations:"
          ls -d /Applications/Xcode*.app || true
          if [ -d /Applications/Xcode.app ]; then
            sudo xcode-select -s /Applications/Xcode.app
          else
            # 回退：选版本号最高的正式版 Xcode（排除 beta）
            LATEST_XCODE="$(ls -d /Applications/Xcode*.app 2>/dev/null | grep -v -i beta | sort -V | tail -n 1 || true)"
            if [ -n "$LATEST_XCODE" ]; then
              echo "::warning::/Applications/Xcode.app not found; selecting $LATEST_XCODE"
              sudo xcode-select -s "$LATEST_XCODE"
            else
              echo "::warning::No Xcode found under /Applications; keeping $(xcode-select -p)"
            fi
          fi
          echo "xcode-select -p => $(xcode-select -p)"
          xcodebuild -version
          sw_vers || true

      - name: Show project schemes (debug info)
        run: |
          set -euo pipefail
          xcodebuild -list -project JianJi/JianJi.xcodeproj

      - name: Build unsigned Release app
        run: |
          set -euo pipefail
          xcodebuild \
            -project JianJi/JianJi.xcodeproj \
            -scheme JianJi \
            -configuration Release \
            -sdk iphoneos \
            -destination 'generic/platform=iOS' \
            -derivedDataPath build \
            CODE_SIGNING_ALLOWED=NO \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGN_ENTITLEMENTS="" \
            build

      - name: Package Payload/JianJi.app into JianJi-unsigned.ipa
        run: |
          set -euo pipefail
          APP="build/Build/Products/Release-iphoneos/JianJi.app"
          if [ ! -d "$APP" ]; then
            echo "::error::Built app not found at $APP"
            find build/Build/Products -maxdepth 3 -type d 2>/dev/null || true
            exit 1
          fi
          rm -rf Payload
          mkdir -p Payload
          cp -R "$APP" Payload/
          rm -f JianJi-unsigned.ipa
          zip -r -y JianJi-unsigned.ipa Payload
          echo "--- IPA contents (first lines) ---"
          # sed reads the whole stream so `set -o pipefail` cannot trip on a
          # SIGPIPE from an early-exiting head.
          unzip -l JianJi-unsigned.ipa | sed -n '1,60p'
          ls -la JianJi-unsigned.ipa

      - name: Upload unsigned IPA artifact
        uses: actions/upload-artifact@v4
        with:
          name: JianJi-unsigned-ipa
          path: JianJi-unsigned.ipa
          if-no-files-found: error
          retention-days: 30

# ---------------------------------------------------------------------------
# 可选：生成可安装到真机的已签名 IPA（需要 Apple 开发者账号；当前未启用）
# ---------------------------------------------------------------------------
# 未签名 IPA 只能用于自签工具（AltStore / Sideloadly / TrollStore 等）或越狱环境，
# 不能直接安装到未越狱的 iPhone。若希望 CI 产出已签名包，可把下面的步骤追加到
# "Upload unsigned IPA artifact" 之前，并在仓库 Secrets 中配置：
#   BUILD_CERTIFICATE_BASE64   -> 导出的 .p12 证书（base64）
#   P12_PASSWORD               -> .p12 密码
#   BUILD_PROVISION_PROFILE_BASE64 -> .mobileprovision（base64）
#   KEYCHAIN_PASSWORD          -> 临时 keychain 密码
# 然后去掉 build 步骤里的 CODE_SIGNING_ALLOWED=NO 等覆盖，改为：
#   xcodebuild ... -allowProvisioningUpdates \
#     CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=<TEAM_ID> \
#     PROVISIONING_PROFILE_SPECIFIER=<PROFILE_NAME> build
# 产物位于 build/Build/Products/Release-iphoneos/JianJi.app，再按同样方式封装为
# Payload/JianJi.app 并 zip 成 IPA（签名必须发生在打包进 IPA 之前，即先签名再 zip）。
