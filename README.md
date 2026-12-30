# 简记 JianJi

一款轻量的本地记账 iOS App：记下每天的收入与支出，按月、按年看清钱花在了哪里。数据只保存在手机本地，不联网、无账号、无广告。

## 功能

- **明细首页**：按月汇总收入 / 支出 / 结余，可在「当日 / 本月」间切换；支持切换月份查看历史；账目按日分组展示，点击记录进入编辑，长按（或右键菜单）可删除。
- **快捷记账**：支出 / 收入切换、金额显示区、分类快选（横向滑动）、自定义数字键盘（数字、`.`、退格、`C`、`+`、`-`、`=`，支持连续加减运算）、日期选择、备注，一键保存。
- **统计**：本月 / 上月 / 今年切换，支出 / 收入切换；环形图展示分类占比、分类排行榜、每日（今年按月）收支趋势柱状图（跟随支出 / 收入切换）；无数据时显示空状态。
- **分类管理**：增删改支出 / 收入分类（名称、图标、颜色）；已有关联账目的分类不可删除；可从底部「分类」页或「我的」页进入。
- **我的**：数据概览（累计记录、累计收支、本月结余、分类数）、CSV 导出并调用系统分享、清空数据、移除示例数据、隐私说明与版本信息。
- **外观**：跟随系统 / 浅色 / 深色三选一，默认跟随系统。
- **首次启动**：自带少量「示例」账目和预设分类，方便直接体验，可随时移除示例数据。

## 隐私与数据

- 所有数据以 JSON 保存在 App 沙盒内 `Application Support/JianJi/ledger.json`，**纯本地存储**，不上传云端。
- App 不联网、无账号体系、无广告、无第三方统计 SDK。
- 卸载 App 会同时删除本机数据，重要账单请先在「我的 → 导出账单（CSV）」备份；CSV 文件名为 `简记-账单-<yyyyMMdd-HHmm>.csv`，表头为 `日期,类型,分类,金额,备注`。

## 工程信息

| 项目 | 值 |
| --- | --- |
| 显示名称 | 简记 |
| 工程 / Target / Scheme | `JianJi` |
| 工程路径 | `JianJi/JianJi.xcodeproj` |
| Bundle ID | `com.jianji.ledger` |
| 最低系统 | iOS 16.0（仅 iPhone） |
| 版本 | 1.0.0 (1) |
| 技术栈 | SwiftUI、Swift 5.0、SwiftUI 生命周期 |
| 数据文件 | App 沙盒 `Application Support/JianJi/ledger.json` |

> 说明：交付物**不包含已签名 IPA**；仓库附 `.github/workflows/build-ipa.yml` 未签名构建配置，如需在真机运行可自行用 Xcode 或自签工具处理，本文不展开安装步骤。

## 工程结构

```text
jianji/
├── README.md
├── .github/workflows/build-ipa.yml     # GitHub Actions：构建未签名 IPA
├── JianJi/
│   ├── JianJi.xcodeproj/               # Xcode 工程（含共享 scheme：JianJi）
│   └── JianJi/                         # App 源码与资源
│       ├── JianJiApp.swift             # App 入口
│       ├── Models.swift                # 数据模型与金额/日期工具
│       ├── LedgerStore.swift           # 本地存储、增删改查与统计
│       ├── Theme.swift                 # 颜色、外观模式、触感反馈
│       ├── Components.swift            # 通用组件：环形图、柱状图、空状态等
│       ├── RootView.swift              # 根视图与底部导航
│       ├── HomeView.swift              # 明细首页
│       ├── RecordView.swift            # 快捷记账页
│       ├── StatsView.swift             # 统计页
│       ├── ProfileView.swift           # 我的页 + 分类管理
│       ├── Info.plist                  # 应用配置
│       └── Assets.xcassets/            # AppIcon 与 AccentColor
├── preview/                            # 图标预览图
└── tools/                              # 工程维护脚本
    ├── make_icon.py                    # 生成 App 图标
    ├── make_project.py                 # 生成 xcodeproj 与 scheme
    └── validate_project.py             # 工程与流水线静态自检
```
