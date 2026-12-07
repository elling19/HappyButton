# WowDevTools

独立的 WoW 开发工具插件，当前只提供无限服物品数据库扫描。

## 数据结构

```lua
WowDevToolsDB = {
    settings = {
        item = {},
    },
    scandb = {
        item = {
            meta = {},
            scan = {},
            items = {},
            failedItems = {},
        },
    },
}
```

未来技能扫描使用 `WowDevToolsDB.scandb.spell`，不会与物品数据混放。

## 使用

- `/wdt`：打开暴雪原生开发工具界面。
- `/wdt reload`：直接 Reload UI。
- 扫描器登录后始终停止，只有点击“开始/继续”或“清空并重扫”才运行。
- SavedVariables 文件：`WTF/Account/<账号>/SavedVariables/WowDevTools.lua`，其中顶层变量为 `WowDevToolsDB`。
