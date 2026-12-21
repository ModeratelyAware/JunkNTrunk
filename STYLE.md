# Junk 'n' Trunk UI style guide

Keep the window easy to read while playing. A glance should tell the player which pane is open, whether tracking is running, and what the numbers mean.

## Choose the wording by its job

| What the player sees | Style | Examples |
|---|---|---|
| Button, menu action, or action tooltip | Title Case, no period. Lead with a verb. | Start Tracking · Pause Session · Resume Session · Clear Junk List |
| Pane or menu heading | Title Case | Junk · Trunk · Loot Rules · Text Size |
| Inline pane actions | Compact rectangular buttons with a subtle background and gold hover highlight. | Clear · Reset |
| Short status or inline field label | lowercase, no period | not tracking · nothing yet · on · leave under |
| Helper text or empty pane explanation | Sentence case with punctuation | Your loot and gold per hour. · Items left behind appear here. |
| Confirmation | Ask a direct question. Explain the consequence in one sentence. | Clear the Junk list? This clears the history of items left behind. |

Use **Junk 'n' Trunk** for the addon, **Junk** for items left behind and **Trunk** for collected loot. Preserve game item names, key names and slash commands exactly.

### The same state gets the same words

- Pair **Start Tracking** with **Your loot and gold per hour.** The header says **not tracking** until the session starts.
- Use **nothing yet** in both the empty Junk header and the folded Junk strip. When items have no known value, show the count. Keep the centered explanation to one thought.
- Share action text between buttons, tooltips and menus. Keep display strings separate from internal state keys.

## Layout and visuals

- Use the shared dimensions in `Window.lua`. Aim for 8 UI units between a glyph and its label and between neighboring controls. Within pane headers and strips, use 4 units between the title and its actions, 4 between actions, and 4 on each side of button text. Account for transparent icon margins. Scale dimensions with `Z()`.
- At normal size, rows and the folded strip are 20 units high. The header is 22. Align names left and totals right. Drop extra strip icons before they crowd the text. At minimum width, shorten coin displays before hiding the clock. Keep action buttons accessible. The normal minimum size is 240 × 170 UI units.
- Use the addon's scaled copies of WoW fonts. Keep the four sizes at 90%, 100%, 120% and 140%. Keep the primary action more prominent than its explanation.
- Use thin gold strokes for navigation, a dark translucent background, and muted text for secondary information. Keep item quality colors. Pair rule colors with words such as **always** and **never**.
- Actions follow their pane between the header and the strip. Trunk owns tracking, elapsed time, Reset and gold per hour. Junk owns Clear and its item totals. The footer holds filtering settings.
- Clicking a strip action affects only that action. Clicking elsewhere on the strip swaps panes. Clear and Reset ask for confirmation.
- Use the same thin gold chevron for navigation and window height. Point it up to collapse the window or raise the folded pane, and down to expand the window.

| Element | Idle opacity | Hover or threshold focus |
|---|---:|---:|
| Background | 45% | 85% |
| Border | 35% | 90% |
| Large play button | 45% | 100% |
| Close, collapse, footer, resize grip and scrollbar | 0% | 100% |

## Before shipping a UI change

1. Keep calculations in Core or Presentation. Send user actions through Actions. Keep layout and labels in the views.
2. Check idle, running and paused states, both pane positions, collapsed mode, empty lists and unpriced items.
3. Check minimum width and all text sizes. Look for clipped totals, overlapping controls and labels that move on hover.
4. Run the [Lua tests](README.md#architecture). Check appearance in WoW separately. Mock frames verify behavior and wording but cannot measure rendered text.
