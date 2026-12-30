# 简记 JianJi

一个给自己用的本地记账 App。打开就能记一笔，月底翻一翻钱花哪儿了，账目拍在手机里，不联网，没有账号，也没有广告。

日常开销用它记着挺顺手：**打开 → 点「记一笔」→ 点分类 → 敲数字 → 保存**，中间不跳页面、不弹广告、不用登录。下面几张图是它实际的样子。

## 界面预览

| 明细首页 | 记一笔 | 统计 | 深色模式 |
| :---: | :---: | :---: | :---: |
| ![明细首页](preview/screenshots/home.png) | ![记一笔](preview/screenshots/record.png) | ![统计](preview/screenshots/stats.png) | ![深色模式](preview/screenshots/home-dark.png) |

| 我的 | 分类管理 |
| :---: | :---: |
| ![我的](preview/screenshots/me.png) | ![分类管理](preview/screenshots/categories.png) |

> 截图来自 `preview/index.html`——一个可交互的网页版界面预览，布局和配色跟手机上的 SwiftUI 版一致（分类图标在真机上用 SF Symbols，预览里先用 emoji 代替）。双击打开就能直接点「记一笔」敲数字、切深色、翻月份。想改配色，改完刷新就能看到。

## 功能

**记账**

- 花销 / 收入一键切换，分类在顶部横着滑，点一下就选中
- 自带数字键盘，顺手能按 `+` `-` 算一笔（比如 `32.5 + 18`，按 `=` 出结果）
- 支持补记昨天、前几天的账，写备注，保存即回首页

**看账**

- 首页按日分组，每天花了多少、收了多少一目了然；点一条记录可以改，长按删掉
- 顶部按「当日 / 本月」看结余，能往前翻历史月份
- 统计页：本月 / 上月 / 今年，支出 / 收入都能切；环形图看分类占比、排行榜看谁最费钱、柱状图看每天的走势
- 分类可以自己加、改、删，名称、图标、颜色随便配；有账目引用的分类会被拦住，删不坏

**数据**

- 所有内容以 JSON 存在手机里（`Application Support/JianJi/ledger.json`），不出手机、不上传
- 可以导出 CSV，调起系统分享发给微信或存到文件
- 支持跟随系统 / 浅色 / 深色
- 首次打开会放几条「示例」账目方便体验，一键移除

## 下载

未签名的 IPA 放在 **Releases** 里：[v1.0.0](https://github.com/muriqianshang/jianji/releases/tag/v1.0.0)

> 没有签名，装到手机上需要用 Apple ID 自签（Sideloadly / AltStore 这类工具都行，免费账号可用，7 天续一次）。这里不展开步骤，需要的话开个 issue 问我。

## 工程说明

| 项目 | 值 |
| --- | --- |
| 显示名称 | 简记 |
| 工程 / Target / Scheme | `JianJi` |
| 工程路径 | `JianJi/JianJi.xcodeproj` |
| Bundle ID | `com.jianji.ledger` |
| 最低系统 | iOS 16.0（仅 iPhone） |
| 版本 | 1.0.0 (1) |
| 技术栈 | SwiftUI、Swift 5.0、SwiftUI 生命周期 |

纯 SwiftUI，没有第三方依赖，也没用 SwiftData / `@Observable` 这类新 API，Xcode 16 + iOS 16 就能编。仓库里带了 `.github/workflows/build-ipa.yml`，推代码自动在 macOS runner 上打未签名 IPA。

### 目录

```text
jianji/
├── README.md
├── .github/workflows/build-ipa.yml     # 推代码自动构建未签名 IPA
├── JianJi/
│   ├── JianJi.xcodeproj/               # Xcode 工程（共享 scheme：JianJi）
│   └── JianJi/                         # 源码与资源
│       ├── JianJiApp.swift             # 入口
│       ├── Models.swift                # 数据模型、金额/日期工具
│       ├── LedgerStore.swift           # 本地存储、增删改查、统计
│       ├── Theme.swift                 # 颜色、外观模式、触感
│       ├── Components.swift            # 环形图、柱状图、空状态等
│       ├── RootView.swift              # 根视图与底部导航
│       ├── HomeView.swift              # 明细首页
│       ├── RecordView.swift            # 记一笔
│       ├── StatsView.swift             # 统计
│       ├── ProfileView.swift           # 我的 + 分类管理
│       ├── Info.plist
│       └── Assets.xcassets/            # 图标与主色
├── preview/                            # 网页预览与截图
└── tools/                              # 生成工程、图标和自检的脚本
```

### 本地跑起来

```bash
python3 tools/make_project.py     # 重新生成 xcodeproj（改了源文件列表才需要）
python3 tools/validate_project.py # 离线自检：工程引用、scheme、Info.plist 等
open JianJi/JianJi.xcodeproj      # 或直接双击
```

在 Xcode 里给 target 选一个 Team，连上 iPhone 就能跑真机；`Product → Archive` 可以自己出包。CI 构建出来的就是 `JianJi-unsigned.ipa`。

---

用着有哪里别扭、想加什么，欢迎提 issue，或者直接改完提 PR。
