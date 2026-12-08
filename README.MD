# HappyButton

<img src="./Media/Logo64.png" alt="HappyButton" width="64" height="64">


[中文README](README_CN.MD)


Welcome to the **HappyButton** plugin! This is a **World of Warcraft** plugin that primarily provides custom item bar functionality, making it easier to manage items, equip items, skills, mounts, toys, and pets.

## Features
- **Custom Item Bars**: You can create item bars in the settings interface and add items, item groups, macros, and built-in lists to them.
- **Custom Settings**: You can add settings to your defined item bars, including key binding，frame attachment, position, load conditions, and display conditions.
- **Bar display**: Choose always visible, show on hover, or flyout under Appearance. The former hover and flyout switches are not migrated; existing bars default to always visible and can be reconfigured.
- **Button defaults**: Set built-in flyout direction, quality borders, and text on the bar; each button can inherit or customize these settings and override rules individually.
- **Built-in load conditions**: Supported built-in lists can be added in settings regardless of load conditions, but load only when both their built-in and user-defined conditions are met. For example, drinks load only for mana-using classes, and experience foods only below the level cap.
- **Built-in settings**: Built-in buttons with custom options have a Built-in tab. Experience and buff foods default to showing when a food buff is missing or has less than 30 seconds remaining; this rule can be disabled. Changes during combat are applied after combat.
- **Paladin auras (Forever)**: The main button displays the active aura, or a highlighted missing-aura icon when none is active. Choose a default in the Built-in settings; otherwise the first stance is used. Click the main button to toggle the default, or hover to choose another aura.
- **Configuration Strings**: You can share the item bars you create with other players in the form of strings.

## Installation
1. Download the plugin files.
2. Extract them to the Addons directory: `Interface/Addons`.
3. Reload the game.

## Usage
### Open the Settings Interface
Use the command `/hb` to open the settings interface.
### Settings
Once the settings interface is open, you will see three settings menus in the left sidebar:
- **Basic Settings**: Includes `Edit Mode`.
- **Element Settings**: Includes settings for `Bar`, `ItemGroup`, `Item`, `Macro`, and `Built-in` elements.

Use the item, spell, macro, or built-in tabs beside the bar preview to enter or select what to add. You can also drag items from your bags or spells from your spellbook into the preview.


## Logo
- **Source**: The logo was created using AI.
- **BLP File Creation**: The BLP file was created using the tool [BLP Lab v0.5.0](https://www.hiveworkshop.com/threads/blp-lab-v0-5-0.137599/).

## Feedback
If you have any suggestions, please provide feedback on GitHub or submit an issue.
