---@class ItemAttr
---@field type ItemType | nil
---@field id integer | nil
---@field icon integer | string | nil
---@field name string | nil

---@class ItemGroupAttr
---@field mode ItemsGroupMode
---@field configSelectedItemIndex number 编辑子元素的时候选中的下标

---@class BuiltinAttr
---@field builtinId string | nil 内置分类标识；存在时使用插件内置逻辑
---@field settings table<string, boolean> | nil 各内置实例独立保存的自定义设置

---@class BuiltinFlyoutConfig
---@field direction BuiltinFlyoutDirection | nil 固定方向或独立自动；nil 默认继承按钮栏
---@field inherit boolean | nil true 时保留自定义值但使用按钮栏方向

---@class DisplayRuleConfig
---@field unlearned "hide" | "gray" | "none" | nil  -- 未拥有时的展示规则
---@field unusable "hide" | "gray" | "none" | nil  -- 不可用时的展示规则
---@field uncooled "hide" | "gray" | nil  -- 未冷却时的展示规则（技能在战斗中无效）

---@class MacroAttr
---@field macro string | nil -- 宏脚本
---@field ast MacroAst | nil -- 宏语法树


---@class ElementConfig
---@field id string
---@field displayMode string | nil 按钮栏展示方式，nil 表示正常展示
---@field iconWidth number | nil
---@field iconHeight number | nil
---@field isShowQualityBorder boolean | nil --是否显示边框染色（默认不染色）
---@field title string
---@field type ElementType
---@field extraAttr any | nil
---@field elements ElementConfig[]
---@field icon string | number | nil
---@field childFlyoutDirection BuiltinFlyoutDirection | nil 子按钮默认飞出方向
---@field qualityBorderOverride boolean | nil 子按钮自定义品质边框
---@field qualityBorderInherit boolean | nil true 时保留自定义值但使用按钮栏设置
---@field displayRuleInherit table<string, boolean> | nil 子按钮规则继承标记
---@field anchorPos string  --锚点位置
---@field attachFrame string  --依附框体
---@field attachFrameAnchorPos string -- 依附框体锚点位置
---@field posX number | nil -- X轴位置
---@field posY number | nil  -- Y轴位置
---@field elesGrowth Growth --子元素生长方向
---@field loadCond LoadConditionConfig  -- 加载条件
---@field displayRule DisplayRuleConfig | nil -- 展示规则
---@field isUseRootTexts boolean -- 是否使用根元素文本的设置
---@field textInherit table<string, boolean> | nil 各项文字设置的继承状态
---@field overlayText table | nil 快捷键及数量文字的锚点（字号与边距随图标大小自动计算）；keybind.show=false 表示隐藏快捷键文字
---@field texts TextConfig[]  -- 文本设置
---@field configSelectedTextIndex number -- 编辑文本的时候选中的下标
---@field triggers TriggerConfig[]  -- 触发器设置
---@field configSelectedTriggerIndex number -- 编辑触发器的时候选中的下标
---@field condGroups ConditionGroupConfig[]  -- 触发器条件组
---@field configSelectedCondGroupIndex number -- 编辑条件设置的时候选中的下标
---@field configSelectedCondIndex number
---@field listenEvents table<EventString, {}> | nil -- 自定义监听事件，key为事件名称，value为事件参数的列表，暂时定位`{}`，后续需要优化的时候改成payload列表
---@field bindKey BindKeyConfig | nil -- 自定义按键绑定
local ElementConfig = {}


---@class ItemConfig: ElementConfig
---@field extraAttr ItemAttr
local ItemConfig = {}

---@class BuiltinConfig: ElementConfig
---@field extraAttr BuiltinAttr
---@field builtinFlyout BuiltinFlyoutConfig | nil
local BuiltinConfig = {}

---@class MacroConfig: ElementConfig
---@field extraAttr MacroAttr
local MacroConfig = {}

---@class ItemGroupConfig: ElementConfig
---@field extraAttr ItemGroupAttr
local ItemGroupConfig = {}


---@class BarConfig: ElementConfig
---@field displayMode string | nil -- 按钮栏展示方式
local BarConfig = {}

