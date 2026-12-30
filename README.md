<p align="center">
  <img src="Docs/Assets/cover.png" width="100%" alt="DeskNote for Mac · 把想法，随手贴在桌面上。两张示例便签展示了周末旅行清单和随手记。">
</p>

<p align="center">
  <strong>macOS 14+</strong>　·　Swift 原生　·　Markdown　·　离线可用
</p>
<p align="center">
  <a href="#start">从源码安装</a>　 /　 <a href="#write">写第一张便签</a>　 /　 <a href="#widget">桌面小组件</a>　 /　 <a href="Docs/Guide.md">使用手册</a>　 /　 <a href="Docs/Development.md">开发指南</a>
</p>

# DeskNote for Mac

正查着周末的车票，突然想起相机还没充电。按下 <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd>，写下 `[] 给相机充电`，一条可以勾选的待办就留在了桌面上。

DeskNote 是一款常驻 Mac 菜单栏的便签应用。点一下便签就能写，离开时自动保存。下次登录，便签还能回到你放它的地方。

| 贴在桌面 | 始终置顶 | 留到以后 |
| :-- | :-- | :-- |
| 把购物清单留在桌角。打开其他窗口时，它安静地待在后面。 | 点一下图钉，让采访提纲或参考资料留在手边，边看边写。 | 用完就归档。想找回那句话，按 `⌘ F` 搜标题或正文。 |

<a id="start"></a>

## 从源码安装

准备一台运行 macOS 14 或更新版本的 Mac，安装带有 Swift 5.10+ 和 macOS SDK 的 Xcode 或 Command Line Tools。项目没有第三方依赖。

```sh
git clone https://github.com/kairenchen123/DeskNote-for-Mac.git
cd DeskNote-for-Mac
./build.command
open DeskNote.app
```

运行后在屏幕右上角找到便签图标。**登录时自动启动、恢复上次可见的便签和全局快捷键**默认开启，都可以从这里关闭。首次注册登录项时，macOS 可能需要你在系统设置中允许。

> 仓库提供源码。构建脚本会在本机编译并签名应用和小组件，生成的应用未经 Apple 发行公证。重新构建前请先退出旧版。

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
