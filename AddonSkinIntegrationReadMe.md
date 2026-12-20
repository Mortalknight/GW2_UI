# GW2_UI — Skin API (for Addon Authors)

Other addons can give their windows the GW2_UI look with the same functions GW2_UI uses for its own skins.
Everything below is reached through the global `GW2_ADDON` and stays stable: these names and their parameters
are not renamed or removed. Anything else on `GW2_ADDON` is internal and may change with any release.

Load your skin after GW2_UI (`## OptionalDeps: GW2_UI`) and check that it is loaded:

```lua
if not C_AddOns.IsAddOnLoaded("GW2_UI") or not GW2_ADDON then return end
local GW = GW2_ADDON
```

---

## Settings

- ``GW.GetSetting(path)`` / ``GW.SetSetting(path, value)``

  Reads and writes a setting of the active profile, e.g. ``GW.GetSetting("skins.achievement.enabled")``.
  The old flat keys (``"ACHIEVEMENT_SKIN_ENABLED"``, ``"BAG_SHOW_ILVL"``, ...) keep working and are mapped to their
  new path. ``GW.settings`` can also be read and written directly, but only with the new paths
  (``GW.settings.bags.items.showItemLevel``): a value written under an old key only takes effect after the next login.

## Windows and Lists

| Function | Use |
|---|---|
| ``GW.HandlePortraitFrame(frame, createBackdrop)`` | A Blizzard style portrait window |
| ``GW.CreateFrameHeaderWithBody(frame, titleText, icon, detailBackgrounds, detailBackgroundsXOffset, addLeftSidePanel, addFrameOpenAnimation)`` | The GW2_UI window header with its body art |
| ``GW.HandleTabs(tab, direction, textures, setDesaturated)`` | Window tabs |
| ``GW.SkinSideTabButton(button, iconTexture, tooltipText)`` | A side tab with an icon |
| ``GW.HandleTrimScrollBar(bar)`` | A modern (MinimalScrollBar / WowTrimScrollBar) scroll bar |
| ``GW.HandleScrollControls(frame, scrollBarKey)`` | The scroll bar of a frame, ``frame[scrollBarKey]`` or ``frame.ScrollBar`` |
| ``GW.HandleSrollBoxHeaders(list)`` | The column headers of a list |
| ``GW.HandleItemListScrollBoxHover(scrollBox)`` | The hover of item list rows |
| ``GW.HandleNextPrevButton(button, arrowDir, noBackdrop)`` | An arrow button |
| ``GW.SkinTextBox(middle, left, right)`` | An edit box, pass its three border textures |
| ``GW.TriggerButtonHoverAnimation(button, hover, to, duration)`` | The hover animation of GW2_UI's menu buttons |

## Bags

| Function | Use |
|---|---|
| ``GW.SkinBagItemButton(button, iconSize)`` | An item button |
| ``GW.SetBagItemButtonQualitySkin(button, quality, itemIDOrLink, suppressOverlays)`` | The quality border and overlays of an item button |
| ``GW.SkinBagSearchBox(searchBox)`` | The bag search box |

## Alerts

| Function | Use |
|---|---|
| ``GW.AddFlareAnimationToObject(frame, flareFrame, offsetX, offsetY)`` | The rotating flare behind an alert icon, it plays with the alert's intro animation |
| ``GW.ForceAlpha(frame, alpha, forced)`` | Hook it to ``SetAlpha`` so a frame stays fully visible |

## Achievements (Retail)

- ``GW.AchievementFrameSkinFunction`` — ``SetTitleText(fontString)``, ``SetNormalText(fontString)``,
  ``SetSmallText(fontString)``, ``BarColors`` and ``AchievementBackgroundTextures``
- ``GW.AchievementFrameFilterDropDownDummy`` — the frame the filter dropdown of the skinned achievement window sits on

## Frame Methods

Every frame, texture and font string gets these methods:

``GwCreateBackdrop(template, isBorder, xOffset, yOffset, xShift, yShift)``, ``GwStripTextures(kill, alpha)``,
``GwKill()``, ``GwSetInside(anchor, xOffset, yOffset)``, ``GwSetOutside(anchor, xOffset, yOffset)``,
``GwSkinButton(isXButton, setTextColor, onlyHover, noHover, strip, transparent, desaturatedIcon)``,
``GwSkinCheckButton(isRadio, size, artOnly)``, ``GwSkinSliderFrame()``,
``GwHandleDropDownBox(backdropTemplate, hookLayout, dropdownTag, width)``

## Backdrops

Pass one of these to ``GwCreateBackdrop`` or ``GwHandleDropDownBox``:

``GW.BackdropTemplates.Default``, ``DefaultNoBorder``, ``DefaultWithSmallBorder``, ``DefaultWithColorableBorder``,
``OnlyBorder``, ``ColorableBorderOnly``, ``StatusBar``, ``DopwDown``, ``AlertFrame``, ``LevelUpAlertFrame``

## Other

- ``GW.HiddenFrame`` — a hidden frame to park Blizzard art on

## Textures

The files under ``Interface/AddOns/GW2_UI/textures/`` that your skin uses are part of this API as well. Tell us which
ones you use, so they are not removed.
