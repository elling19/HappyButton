local L = LibStub("AceLocale-3.0"):NewLocale("HappyButton", "enUS", true)

L["Version"] = true
L["Welcome to use HappyButton."] = true
L["Can not register Bar: must be a callback function."] = true
L["You cannot use this in combat."] = true
L["Settings"] = true
L["Teleport"] = true
L["Class"] = true
L["Profession"] = true
L["Mail"] = true
L["Bank"] = true
L["Merchant"] = true
L["Others"] = true
L["Yes"] = true
L["No"] = true
L["Cancel"] = true
L["Please copy the configuration to the clipboard."] = true
L["Error"] = true
L["Items Bar"] = true
L["Default"] = true
L["Title"] = true
L["Icon"] = true
L["New"] = true
L["Delete"] = true
L["Copy"] = true
L["Move"] = true
L["Mode"] = true
L["Select items to display"] = true
L["Macro"] = true
L["Export"] = true
L["Import Configuration"] = true
L["Configuration string"] = true
L["Whether to overwrite the existing configuration."]= true
L["Whether to import keybind settings."] = true
L["Import failed: Invalid configuration string."] = true
L["Import successful."] = true
L["Detected existing configuration, overwrite it?"] = true
L["Import"] = true
L["Add Item"] = true
L["Item Type"] = true
L["Alias"] = true
L["Item name or item id"] = true
L["Please select item type."] = true
L["Unable to get the id, please check the input."] = true
L["Unable to get the name, please check the input."] = true
L["Unable to get the icon, please check the input."] = true
L["Item data is not ready yet, please try again."] = true
L["Please confirm item input first."] = true
L["Invalid item input, please check and re-enter."] = true
L["Modify"] = true
L["ID"] = true
L["Name"] = true
L["Type"] = true
L["Configuration String Edit Box"] = true
L["Import/Export Configuration"] = true
L["General Settings"] = true
L["Window Position X"] = true
L["Window Position Y"] = true
L["Display one item, randomly selected."] = true
L["Display one item, selected sequentially."] = true
L["Item"] = true
L["Equipment"] = true
L["Toy"] = true
L["Spell"] = true
L["Mount"] = true
L["Pet"] = true
L["Display"] = true
L["ITEM_GROUP"] = "ItemsGroup"
L["Whether to display text."] = true
L["Illegal value."] = true
L["Whether to show the bar menu when the mouse enter."] = true
L["Hidden"] = true
L["Display as alone items bar"] = true
L["Append to the main frame"] = true
L["Toggle Edit Mode"] = true
L["Main frame"] = true
L["Left-click to drag and move, right-click to exit edit mode."] = true
L["Element Settings"] = true
L["Bar Elements"] = true
L["Configuration List"] = true
L["Bar"] = true
L["ItemGroup"] = true
L["New Bar"] = "New Button Bar"
L["New ItemGroup"] = true
L["New Item"] = true
L["New Macro"] = true
L["Select type"] = true
L["Element Title"] = true
L["Element Icon ID or Path"] = true
L["Open Icon Picker"] = true
L["Open Icon Picker::Desc"] = "Choose an icon from the picker, or keep using manual input for custom texture paths."
L["Icon Picker"] = true
L["All"] = true
L["Grid Layout"] = true
L["Drawer Layout"] = true
L["Flyout"] = true
L["Auto collapse flyout after button click"] = true
L["Direction of elements growth"] = true
L["Horizontal"] = true
L["Vertical"] = true
L["Icon Width"] = true
L["Icon Height"] = true
L["Show Item Quality Color"] = true
L["Display Rule"] = true
L["Not Owned"] = true
L["Not Usable"] = true
L["Load"] = true
L["Load Rule"] = true
L["Add Child Elements"] = true
L["Create from item name or id, one step."] = true
L["Create Item"] = true
L["Create Other Element"] = true
L["Create"] = true
L["Item List"] = true
L["List"] = true
L["Element"] = true
L["Position"] = true
L["Display"] = true
L["Text"] = true
L["Actions"] = true
L["Basic"] = true
L["Children Elements"] = true
L["No elements"] = true
L["Delete This Bar"] = true
L["Select an element from the left tree to edit its settings."] = true
L["Edit Child Elements"] = true
L["Select Item"] = true

-- 宏设置
L["Macro Statement Settings"] = true
L["Temporary Targeting"] = true
L["Boolean Conditions"] = true

-- 位置
L["TOPLEFT"] = true
L["TOPRIGHT"] = true
L["BOTTOMLEFT"] = true
L["BOTTOMRIGHT"] = true
L["LEFTTOP"] = true
L["LEFTBOTTOM"] = true
L["RIGHTTOP"] = true
L["RIGHTBOTTOM"] = true
L["TOP"] = true
L["BOTTOM"] = true
L["LEFT"] = true
L["RIGHT"] = true
L["CENTER"] = true
L["Relative X-Offset"] = true
L["Relative Y-Offset"] = true
-- 依附框体
L["UIParent"] = true  -- 主屏幕
L["GameMenuFrame"] = true  -- 游戏菜单
L["Minimap"] = true  -- 小地图
L["ProfessionsBookFrame"] = true  -- 专业
L["WorldMapFrame"] = true  -- 世界地图
L["CollectionsJournal"] = true  -- 收集箱
L["PVEFrame"] = true -- 地下城和团队副本
L["CharacterFrame"] = true -- 角色框体
L["ObjectiveTrackerFrame"] = true -- 追踪框体


L["Position Settings"] = true
L["Element Anchor Position"] = true
L["AttachFrame"] = true
L["AttachFrame Anchor Position"] = true
L["Preset"] = true


L["Combat Load Condition"] = true
L["Load when out of combat"] = true
L["Load when in combat"] = true
L["Bindkey Help Content"] = "This bindkey works through override binding. \n\nIf the bindkey causes action bar buttons to stop working, try enabling Combat Load Condition and set it to load when out of combat.\n\nIt is not recommended to use bindkey in flyout mode unless you clearly understand how it works."

L["AttachFrame Load Condition"] = true
L["Load when attach frame hide"] = true
L["Load when attach frame show"] = true
L["Not working when in combat"] = true

L["Text Settings"] = true
L["Use root element settings"] = true
L["Item Count"] = true
L["Add Text"] = true
L["Select Text"] = true

L["Trigger"] = true
L["Trigger Settings"] = true
L["New Trigger"] = true
L["Trigger Title"] = true
L["Select Trigger"] = true
L["Select Target"] = true
L["Select Trigger Type"] = true

L["Self Trigger"] = true
L["Count/Charge"] = true
L["Is Learned"] = true
L["Is Cooldown"] = true

L["Aura Trigger"] = true
L["Aura ID"] = true
L["Aura Remaining Time"] = true
L["Select Aura Type"] = true
L["Player"] = true
L["Target"] = true
L["Buff"] = true
L["Debuff"] = true

L["Item Trigger"] = true
L["Select Item"] = true

L["Condition Group Settings"] = true
L["Condition Settings"] = true
L["Condition Group"] = true
L["Condition"] = true
L["New Condition Group"] = true
L["New Condition"] = true
L["No Trigger"] = true
L["Left Value Settings"] = true
L["Operate"] = true
L["Right Value Settings"] = true
L["True"] = true
L["False"] = true
L["Expression Settings"] = true
L["Effect Settings"] = true

-- 触发器表达式
L["Cond1"] = true
L["Cond1 and Cond2"] = true
L["Cond1 or Cond2"] = true
L["Cond1 and Cond2 and Cond3"] = true
L["Cond1 or Cond2 or Cond3"] = true
L["(Cond1 and Cond2) or Cond3"] = true
L["(Cond1 or Cond2) and Cond3"] = true


-- 触发器条件列表
L["count"] = "Count"
L["isLearned"] = "Is Learned"
L["isUsable"] = "Is Usable"
L["isCooldown"] = "Is Cooldown"
L["remainingTime"] = "Remaining Time"
L["targetIsEnemy"] = "Target Is Enemy"
L["targetCanAttack"] = "target Can Attack"
L["exist"] = true

-- 触发器效果
L["Border Glow"] = true
L["Btn Hide"] = true
L["Btn Desaturate"] = true
L["Btn Vertex Red Color"] = true
L["Btn Alpha"] = true

L["Open"] = true
L["Close"] = true
L["Hide"] = true
L["Gray"] = true

L["Move Up"] = true
L["Move Down"] = true
L["Move Top Level"] = true
L["Move Down Level"] = true

-- 事件监听设置
L["Event Settings"] = true
L["Event"] = true
L["Enable Event Listening"] = true

-- 职业
L["Enable Class Settings"] = true
L["Warrior"] = true
L["Paladin"] = true
L["Hunter"] = true
L["Rogue"] = true
L["Priest"] = true
L["Death Knight"] = true
L["Shaman"] = true
L["Mage"] = true
L["Warlock"] = true
L["Monk"] = true
L["Druid"] = true
L["Demon Hunter"] = true
L["Evoker"] = true

-- 按键绑定设置
L["Bindkey Settings"] = true
L["Key Binding"] = true
L["Bindkey"] = true
L["Bind For Account"] = true
L["Bind For Current Character"] = true
L["Bind For Current Class"] = true
L["The newly created button do not immediately respond to key bindings and require executing the /reload command."] = true

-- 宏错误提示
L["Macro Error"] = true
L["Macro Error: Invalid equipment slot: %s"] = true
L["Macro Error: Can not find this identifier: %s"] = true
L["Add Button"] = true
L["Add to bar"] = "Add to: %s"
L["No built-in types available"] = "No built-in types available"
L["Enter macro content."] = "Enter macro content."
L["Spell name or spell id"] = true

-- 配置即时预览
L["Live Preview"] = true
L["Preview uses sample values; actions are disabled."] = "Click a preview button to edit its settings. Values are examples; actions are disabled."

-- 展示规则说明与动作名称
L["Hide Button"] = "Hide Button"
L["Desaturate Icon"] = "Desaturate Icon"
L["Display Rule Explanation"] = "Not owned: the spell is not learned or the item is absent from your bags. Equipment also checks equipped items; toys and mounts check collection status.\nNot usable: the game reports that the action cannot currently be used, for example due to insufficient resources or unmet requirements. This rule does not separately check cooldowns or target range.\nRules apply to the spell or item currently shown by the button. Not owned takes priority when both rules match. Defaults when enabled: hide when not owned; desaturate when not usable."

-- 玩家视角的配置导航
L["Button Bar"] = "Button Bar"
L["Button Content"] = "Content"
L["Appearance and Rules"] = "Appearance and Rules"
L["Advanced Events"] = "Advanced Events"

-- 展示规则问号提示
L["Not Owned Rule Help"] = "Applies to the spell or item shown: an unlearned spell, an item absent from bags (equipment also checks equipped items), or an uncollected toy or mount. Takes priority over not usable. Hides the button by default when enabled."
L["Not Usable Rule Help"] = "Uses game-reported usability, such as insufficient resources or unmet requirements. Does not separately check cooldowns or target range. Applies to the spell or item shown. Desaturates the icon by default when enabled; not owned takes priority."

L["Enter a button title before applying content."] = true

-- 分组预览导航
L["Button Bar Previews"] = true
L["Preview Navigation Help"] = "Click to edit, drag to reorder, or drop onto another button bar in the left list to move it. Right-click to manage."
L["Select a preview group or button to edit its settings."] = true

L["Button Bar List"] = true
L["Button Bar Icon Help"] = "Click to select; double-click to choose the icon. Drag to reorder, or right-click to manage the button bar."
L["Button Bar Title Help"] = "Click to select; double-click to edit the title. Drag to reorder, or right-click to manage the button bar."
L["Button Bar Load Help"] = "Click to enable or disable this button bar."

L["Preview Interaction Help"] = "Click an icon to edit, hover for its name, and drag to reorder or move to another bar in the left list. Right-click to manage or delete, use the add area on the right, and scroll to view more entries. You can also drag items or spells into the preview. Preview does not execute actions; dynamic values are examples."

-- 内置物品列表分类。
L["Built-in"] = "Built-in"
L["Paladin Auras"] = "Paladin Auras"
L["Default Aura"] = "Default Aura"
L["Default Aura Help"] = "The main button toggles this aura. If unavailable, the first available aura is used."
L["First Available Aura"] = "First available aura"
L["Paladin Aura Tooltip Primary"] = "Left-click: Toggle the default aura"
L["Paladin Aura Tooltip Extra"] = "Left-click: Toggle this aura and close the list"
L["Paladin Aura Tooltip Flyout"] = "Hover: Show available auras"
L["Paladin Aura Spell Load Failed"] = "Failed to load paladin aura spell %s."
L["Show when food buff is missing or expiring"] = "Show when food buff is missing or expiring"
L["Food buff visibility help"] = "Shows this button when the food buff is missing or has less than 30 seconds remaining. It remains visible while eating or when the buff state cannot be read. Changes during combat apply after combat."
L["Buff Foods"] = "Food (Buff)"
L["Experience Foods"] = "Experience Foods"
L["Foods"] = "Foods"
L["Drinks"] = "Drinks"
L["Food & Drink"] = "Food & Drink"
L["Flyout Direction"] = "Flyout Direction"
L["Automatic"] = "Automatic"
L["Up"] = "Up"
L["Down"] = "Down"
L["Left"] = "Left"
L["Right"] = "Right"
L["Healthstones"] = "Healthstones"
L["Bandages"] = "Bandages"
L["Scrolls"] = "Scrolls"
L["Potions"] = "Potions"

-- 图标覆盖文字的位置设置。
L["Shortcut Text Position"] = "Shortcut Text Position"
L["Count / Charges Position"] = "Count / Charges Position"

-- 按内容、外观和显示规则划分配置页。
L["Appearance"] = "Appearance"
L["Display Rules"] = "Display Rules"
L["Rules"] = "Rules"
L["Button Settings"] = "Button Settings"
L["Buttons"] = "Buttons"
L["Bar Display Mode"] = "Display Mode"
L["Normal Display"] = "Always Visible"
L["Hover Display"] = "Show on Hover"
L["Flyout Display"] = "Flyout"
L["Follow Button Bar"] = "Follow Bar"
L["Custom"] = "Custom"
L["No Action"] = "No Action"
L["Action"] = "Action"
L["Quality Border"] = "Quality Border"
L["Direction"] = "Direction"
L["Class Settings"] = "Class Settings"
L["All Classes"] = "All Classes"
L["No Limit"] = "No Limit"
L["Specified Classes"] = "Specified Classes"
L["Button Combat Condition Locked"] = "The button bar already has a combat load condition, so button-level settings do not apply."
L["Config Opens After Combat"] = "You are in combat. The settings window will open after combat."
L["Shortcut Text Settings"] = "Shortcut Text Settings"
L["Count / Charges Text Settings"] = "Count / Charges Text Settings"
L["Show Shortcut Text"] = "Show Shortcut Text"
L["Button Enable Help"] = "Turn this button on or off. Disabled buttons are not loaded."
L["Show Count / Charges Text"] = "Show Count / Charges Text"
L["Shown"] = "Shown"

-- 中文注释：来源分组换行后的续接标记。
L["Preview Continued"] = " (continued)"

-- 中文注释：内置消耗品分类名称。
L["Healing Potions"] = "Potion (Health)"
L["Mana Potions"] = "Potion (Mana)"
L["Flasks"] = "Flasks"

-- Runtime tooltip for built-in buttons.
L["Built-in Tooltip Title"] = "Built-in: %s"
L["Built-in Tooltip Use Primary"] = "Left-click: Use the current item"
L["Built-in Tooltip Open Flyout"] = "Hover: Show other matching items"
L["Built-in Tooltip Use Extra"] = "Left-click: Use this item and close the list"
L["Drinking"] = "Drinking"
L["Drink Mana Regen Tooltip"] = "Shows mana percentage, drinking status, and five-second-rule regeneration."

-- 预览卡片固定标题。
L["Preview"] = "Preview"
L["Add Item Preview Help"] = "Click to enter an item name or ID, or drag an item from your bags into the preview."
L["Add Spell"] = "Add Spell"
L["Add Macro"] = "Add Macro"
L["Add Built-in"] = "Add Built-in"
L["Add Spell Preview Help"] = "Click to enter a spell name or ID, or drag a spell from the spellbook or action bar into the preview."
L["Add Macro Preview Help"] = "Click to enter a macro name and body."
L["Add Built-in Preview Help"] = "Click to open the list of built-in buttons supported by this game version."
