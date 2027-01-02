[← 返回 DeskNote](../README.md)

# 开发指南

主应用使用 Swift、AppKit 和 TextKit 2，搜索与归档界面使用 SwiftUI。桌面小组件是单独编译的 WidgetKit 扩展。两个目标共享便签模型、Markdown 解析、配色和预览格式。

## 目录

```text
DeskNote-for-Mac/
├── Package.swift             SwiftPM 主程序入口配置
├── Sources/DeskNote/
│   ├── main.swift            应用生命周期、菜单栏和 URL 路由
│   ├── App/                  登录项、启动偏好和全局快捷键
│   ├── Desktop/              便签窗口、资料库与删除确认
│   ├── Editor/               TextKit 2 编辑器和格式工具
│   └── Shared/               主应用和扩展共用的 Swift 源码
├── Widget/                   WidgetKit 入口、扩展配置和沙盒权限
├── Resources/                主应用图标和 Info.plist
├── Scripts/                  图标生成、扩展构建和专项测试
├── Tests/                    应用、全屏切换和小组件测试
├── Website/                  官网静态页面和插画
├── Docs/                     使用手册、开发指南和示例图片
├── build.command             编译、嵌入扩展并签名
└── test.command              本地检查入口
```

## 构建

在 macOS 14+ 上准备 Swift 5.10+、macOS SDK 和系统命令行开发工具。进入仓库根目录执行以下命令。

```sh
./build.command
codesign --verify --deep --strict DeskNote.app
open DeskNote.app
```

脚本按当前机器架构生成应用，先签名内嵌扩展，再对整个应用做本地 ad hoc 签名。无需开发者证书。单独执行 `swift run` 只运行主程序，无法验证小组件或登录项。

更新已运行的版本前请先退出 DeskNote。只想检查构建时，可以使用 `./build.command --stage`，产物位于 `.build/packaged/DeskNote.app`，不会覆盖根目录中的应用。

<a id="dmg"></a>

## 构建通用 DMG

在仓库根目录执行 `./Scripts/package-dmg.sh`。需要能同时编译 arm64 和 x86_64 的 macOS SDK。脚本独立构建主程序与扩展，合并架构并临时签名。输出目录为 `dist/`，包含 `DeskNote.dmg` 和 `DeskNote.dmg.sha256`，不会替换开发中的应用。

发布前确认主程序和扩展的版本号、构建号与最低系统版本一致。推送形如 `v0.2.2` 的版本标签会触发 [GitHub Actions](../.github/workflows/release.yml) 运行测试、构建通用安装包并创建同名 Release。标签必须与应用版本匹配。发布使用仓库自带的临时令牌，无需在项目中配置个人令牌。下载链接依赖固定的附件名 `DeskNote.dmg`。

## 验证

| 命令 | 范围 |
| --- | --- |
| `./test.command` | Markdown、存储、备份、归档、导入导出与预览链接 |
| `./test.command --ui` | 加测临时窗口、编辑交互、偏好和窗口层级，需要图形会话 |
| `./Scripts/test-widget.sh` | 在 `.build/` 渲染三份 SwiftUI 示例，便于目视检查 |
| `./Scripts/test-spaces.sh` | 临时窗口短暂进入并退出全屏，对照不同窗口配置下的状态 |

应用测试使用临时便签和独立存储。全屏测试会切换桌面空间，运行前请先结束演示或屏幕共享。它记录系统通知、窗口编号和层级，不能替代触控板滑动时的视觉检查。

<a id="widget-check"></a>

## 小组件排查

先启动完整应用，再运行以下命令，确认注册条目指向当前构建的应用包。

```sh
pluginkit -m -A -D -vv -i local.desknote.mac.widget
```

接着在桌面「编辑小组件」中搜索 DeskNote。添加组件后，选一张示例便签，依次检查预览、点击正文、勾选待办和取消展示。可以通过菜单栏「桌面小组件 → 刷新小组件」请求刷新。扩展注册成功只能证明系统识别了扩展，图库可见性和桌面交互需要分别确认。

扩展开启 App Sandbox，通过只读文件例外读取 `~/Library/Application Support/DeskNote/Widget/`。主程序将手动选中的一张便签写成有限行预览。涉及复选框的 URL 带有预览版本，主程序会核对最新内容，避免更新错误的行。

## 更新官网

[官网](https://kairenchen123.github.io/DeskNote-for-Mac/)的 HTML、CSS、JavaScript 和插画都在 `Website/`。直接打开 `Website/index.html` 可以离线预览。资源使用相对路径，无需安装依赖。发布新版应用时，同步更新 README 和官网中的版本号、DMG 直链、版本说明及校验文件链接，确保它们指向同一版本。

在 `main` 提交网页修改后，从仓库根目录执行以下命令，同步静态文件到 GitHub Pages 的 `gh-pages` 分支。请保留 `.nojekyll`。

```sh
git push origin main
git subtree push --prefix Website origin gh-pages
```

## 提交前检查

使用示例数据生成图片和测试用例。请勿提交本机便签、导出文件、个人路径、凭据、描述文件或签名证书。应用和构建缓存由脚本生成。`.gitignore` 只能过滤匹配的文件名，仍需检查实际提交内容。

```sh
git status --short
git diff --cached --stat
git diff --cached --check
```
