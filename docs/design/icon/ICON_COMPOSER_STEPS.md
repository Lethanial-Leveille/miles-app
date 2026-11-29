# Nova app icon: Icon Composer steps

Design: Icon2 option 1, "The bar". One lit cyan bar on a graphite background. Icon Composer and iOS supply the rounded shape, glass, specular highlight, shadow, and the Dark and Tinted variants. Do not draw any of those yourself.

Tool: Icon Composer 1.4 (build 97), at /Applications/Xcode.app/Contents/Applications/Icon Composer.app.

Menu and inspector names below are from memory. Where I am not sure of an exact label I say so with "(label may differ)".

## Files in this folder

All layer files are 1024 x 1024, with transparency where empty. Each exists as SVG and PNG.

| File | What it is |
| --- | --- |
| 01-bar | The lit bar alone. Solid #9AF1FF, no glow baked in. |
| 02-glow | The cyan ellipse glow plus the bar's soft halo. No bar. |
| 00-background | The graphite gradient as an image. Fallback only. |
| preview.png | Composite with a rounded square mask. A PREVIEW for comparing with the mockup. It is NOT a layer. Do not import it. |

Prefer the SVG files when Icon Composer accepts them (it keeps them sharp). Use the PNG if an SVG import misbehaves.

## Background fill values

Use this on the icon background, not an image, unless noted in step 4.

- Type: linear gradient
- Angle: 165 degrees, CSS style (0 degrees points up, turning clockwise). The light end is top left of centre, the dark end bottom right, almost straight down with a slight lean.
- Stop 1, at 0 percent: #2A2E33
- Stop 2, at 50 percent: #16191C
- Stop 3, at 100 percent: #0A0C0E

Icon Composer's own gradient control may only offer two colours and a direction. If so, see step 4 (fallback).

## Steps

1. Open Icon Composer. Choose File, New (label may differ). A blank icon document opens with a canvas and a layer panel.
2. Save it at once as Nova.icon. Use File, Save and name it Nova. Save it in your Downloads or on the Desktop for now. Step 12 says where it finally goes.
3. Select the icon background (the Background entry in the layer panel, label may differ). In the inspector, look for a Fill control (label may differ).
4. Set the fill to a gradient with the three stops and the 165 degree angle above. Type each hex value in the colour field.
   - If Icon Composer only supports two stops: set the top colour to #2A2E33 and the bottom to #0A0C0E. You lose the middle stop, which is a small change.
   - If you want the exact three stop gradient, or the gradient will not set: drag 00-background.svg (or .png) onto the canvas instead and use it as the bottom layer. Note that an image layer can get glass effects applied. Turn glass off for that layer.
5. Drag 02-glow.svg onto the canvas, or use the add layer or add image button (label may differ). It must be the lower layer.
6. Drag 01-bar.svg onto the canvas. It must sit above the glow in the layer list. Top of the list is the front.
7. Check the position. Both layers are full 1024 canvas files, so leave them at their default size and position. The bar should be centred left to right, a little below the middle.
8. Grouping. Use two groups, one per layer: glow in the lower group, bar in the upper group. Reason: Icon Composer applies glass, shadow and specular per group. Separate groups let the bar get its own glass while the glow stays soft. If your version makes grouping awkward, one group still works, but you lose the per layer control. Try two groups first.
9. Per layer settings to try. Select a layer, then use the inspector (label may differ for each item).
   - Bar layer: Liquid Glass ON. This gives the bar a lit, raised, glassy edge and a specular line. Blend mode Normal. Opacity 100 percent. If the glass looks too heavy and dulls the cyan, lower the specular or try glass off.
   - Glow layer: Liquid Glass OFF. A soft blurred shape has no edge, so glass would add nothing useful, and it can add a visible outline. Blend mode: try Normal first, then Screen or Plus Lighter (if offered) if you want it to glow more. Opacity: start at 100 percent. Lower it to 60 or 70 percent if the glow washes out the background.
   - Optional: add Icon Composer's own glow or shadow to the bar group only if the bar looks flat. Keep it subtle. The glow layer already supplies the halo.
10. Check the appearances. Use the appearance switcher in the toolbar or inspector (label may differ). Look at each:
    - Default (light): the graphite and cyan bar should match preview.png.
    - Dark: usually close to Default, since the art is already dark. Check the background does not turn to pure black and lose the gradient. You can set a separate dark fill for the background if needed.
    - Tinted, also called Mono (label may differ): iOS turns the icon into one tint colour on a tinted background. Icon Composer converts layers to greyscale and the system tints them. Check the bar stays clearly visible against the background. A pale bar on a dark background normally holds up well.
    - If the bar disappears or looks dim in Tinted: raise the bar's brightness or make sure it is the lightest element. Keep the bar on its own layer with glass on. Lower the glow layer opacity so it does not fill in the contrast around the bar. If your version has a per appearance override for layers or fills (label may differ), use it to make the Tinted background darker and the bar lighter.
    - Also check the small preview sizes. The bar must still read at the smallest size. If it gets thin, that is a design decision for us, so tell me.
11. Save with File, Save (Command S).
12. Put the file here: docs/design/icon/Nova.icon in the main design worktree, ~/PersonalProjects/MILES-dev/worktrees/nova-design-d. Nova.icon is a folder (a package), so copy the whole thing. Do not open it into the Xcode project yourself.

## After you save (done by us, not you)

We add Nova.icon to the Nova target and point the build setting ASSETCATALOG_COMPILER_APPICON_NAME (or the equivalent for .icon files) at it, replacing AppIcon. Assets.xcassets is not touched until then.

## Mockup proportions, for comparison

Mockup is 168 px. This canvas is 1024 px, scale 6.095.

- Bar: left 32, width 104, right margin 32, so centred. Top 80, height 9. At 1024 that is x 195 to 829, y 488 to 543.
- Glow ellipse: left 16, right 16, top 60, height 47. At 1024 that is x 98 to 926, y 366 to 653.
- Bar halo: 18 px blur in the mockup, Gaussian standard deviation 9. At 1024 it is 55.
