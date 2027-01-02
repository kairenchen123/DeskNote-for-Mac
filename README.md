<p align="center">
  <img src="Docs/Assets/cover.png" width="100%" alt="DeskNote for Mac · 把想法，随手贴在桌面上。两张示例便签展示了周末旅行清单和随手记。">
</p>

<p align="center">
  <strong>macOS 14+</strong>　·　Swift 原生　·　Markdown　·　离线可用
</p>
<p align="center">
  <a href="https://kairenchen123.github.io/DeskNote-for-Mac/"><strong>访问官网 · 试用便签</strong></a>　 ·　 <a href="https://github.com/kairenchen123/DeskNote-for-Mac/releases/download/v0.2.5/DeskNote.dmg"><strong>↓ 下载 DeskNote v0.2.5</strong></a>　 ·　 <a href="https://github.com/kairenchen123/DeskNote-for-Mac/releases/tag/v0.2.5">版本说明与校验值</a>
</p>
<p align="center">
  <a href="#install">安装指南</a>　 /　 <a href="#start">从源码构建</a>　 /　 <a href="#write">写第一张便签</a>　 /　 <a href="#widget">桌面小组件</a>　 /　 <a href="Docs/Guide.md">使用手册</a>　 /　 <a href="Docs/Development.md">开发指南</a>
</p>

# DeskNote for Mac

正查着周末的车票，突然想起相机还没充电。按下 <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd>，写下 `[] 给相机充电`，一条可以勾选的待办就留在了桌面上。

DeskNote 是一款常驻 Mac 菜单栏的便签应用。点一下便签就能写，离开时自动保存。下次登录，便签还能回到你放它的地方。

| 贴在桌面 | 始终置顶 | 留到以后 |
| :-- | :-- | :-- |
| 把购物清单留在桌角。打开其他窗口时，它安静地待在后面。 | 点一下图钉，让采访提纲或参考资料留在手边，边看边写。 | 用完就归档。想找回那句话，按 `⌘ F` 搜标题或正文。 |

### [v0.2.5 更新](https://github.com/kairenchen123/DeskNote-for-Mac/releases/tag/v0.2.5)

- **做完一件，清单就短一行。** 勾选 3 秒后，复选框和整条文字一起淡出，后面的待办自动上移。点右下角的进度就能找回已完成事项。
- **选择便签出现在哪个桌面。** 默认仅在当前桌面显示，减少从全屏应用切回时的闪烁。需要跨桌面查看时，在菜单栏选择「在所有桌面显示」。

<a id="install"></a>

## 安装到 Mac

**[下载 DeskNote.dmg · v0.2.5](https://github.com/kairenchen123/DeskNote-for-Mac/releases/download/v0.2.5/DeskNote.dmg)** · macOS 14 及以上 · Apple 芯片与 Intel 通用

1. 打开下载的 `DeskNote.dmg`，把 **DeskNote** 拖到 **Applications（应用程序）**。升级前先退出旧版。
2. 推出磁盘映像，从「应用程序」打开 DeskNote。屏幕右上角的便签图标就是菜单入口。
3. 按 <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd> 新建第一张便签。

**登录时自动启动、恢复上次可见的便签和全局快捷键**默认开启，都可以在菜单栏关闭。首次注册登录项时，macOS 可能需要你在系统设置中允许。

> **首次打开时的安全提示**
>
> 当前安装包使用 ad hoc 临时签名，未使用 Developer ID 签名，也未经过 Apple 公证。macOS 可能阻止打开。请先核对下载来源和校验值，阅读 [Apple 的安全说明](https://support.apple.com/zh-cn/102445)。如果无法确认文件安全，请勿打开。

<details>
<summary>如何核对安装包的 SHA-256？</summary>

下载 [DeskNote.dmg.sha256](https://github.com/kairenchen123/DeskNote-for-Mac/releases/download/v0.2.5/DeskNote.dmg.sha256)，将它与 `DeskNote.dmg` 放在同一目录。在该目录打开终端执行以下命令。

```sh
shasum -a 256 -c DeskNote.dmg.sha256
```

看到 `DeskNote.dmg: OK` 表示文件与该版本提供的校验值一致。若不一致，请停止安装。

</details>

<a id="start"></a>

## 从源码构建

准备一台运行 macOS 14 或更新版本的 Mac，安装带有 Swift 5.10+ 和 macOS SDK 的 Xcode 或 Command Line Tools。项目没有第三方依赖。

```sh
git clone https://github.com/kairenchen123/DeskNote-for-Mac.git
cd DeskNote-for-Mac
./build.command
open DeskNote.app
```

脚本按当前 Mac 的架构编译并签名应用和小组件。重新构建前请先退出旧版。通用安装包的构建方式见[开发指南](Docs/Development.md#dmg)。

<a id="write"></a>

## 写第一张便签

把这几行粘进一张新便签，试试勾选、拖动排序，再看右下角的完成进度。

```markdown
# 周末出逃计划
- [x] 订好车票
- [x] 下载离线地图
- [ ] 给相机充电
- [ ] 带上一本书
```

- **想换个格式？** 行首输入 `/`，挑选标题、列表或引用。选中文字可以加粗、加删除线或设为行内代码。
- **想给清单排个序？** 拖动段落左侧的六点手柄。按 `⌘ ↩` 可以把当前行变成待办，或切换完成状态。
- **想让不同的事一眼就分开？** 从奶油黄、薄荷绿、雾霾蓝、丁香紫、樱花粉和素白中挑一种。六种纸色都适配深色模式。

<a id="widget"></a>

## 桌面小组件

想在桌面上直接打字，用上面的**可编辑便签**。想把同一份清单放进系统的小组件布局，可以试试内置的 **WidgetKit 扩展**。

1. 运行一次完整的 `DeskNote.app`，右键桌面空白处，选择「编辑小组件」，搜索 **DeskNote**。
2. 添加小、中或大号组件。在目标便签中选择「⋯ → 显示在小组件」。
3. 点击正文回到应用编辑。点击复选框会唤起应用切换待办状态，刷新时间由 macOS 决定。

当前多个组件共用一张便签。本地签名版本已验证扩展构建和样例渲染，系统图库添加与点击回传仍需实机确认。[查看小组件排查步骤](Docs/Development.md#widget-check)

## 便签存在哪里？

无需账号，无云同步。便签以**本机明文**保存在 `~/Library/Application Support/DeskNote/`。可以导入和导出 Markdown，也可以备份整个数据目录。请勿用便签保存密码或密钥。

[快捷键与 Markdown 语法](Docs/Guide.md#editor) · [备份与恢复](Docs/Guide.md#backup) · [项目结构与测试](Docs/Development.md) · [反馈问题](https://github.com/kairenchen123/DeskNote-for-Mac/issues)
