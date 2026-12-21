# Junk 'n' Trunk

A selective autoloot addon and gold-per-hour tracker for **World of Warcraft: Forever**.

Set **Leave Under** to 1g and a stack worth 90s stays on the corpse. Three items worth 40s each go in your bags. The filter compares the whole stack, so a price exactly equal to your limit stays behind.

## Install

Copy the [JunkNTrunk](JunkNTrunk) folder into `_forever_/Interface/AddOns/`. Check that the manifest is at `AddOns/JunkNTrunk/JunkNTrunk.toc`. If you downloaded the source from GitHub, extract the outer folder first.

Start the game and type `/jnt show` to open the window. Auctionator is optional.

## Start a session

1. Enter a price such as `50s` or `1g20s` in **Leave Under** and press Enter.
2. Press **Start Tracking** in **Trunk**. The hourly estimate appears after one active minute.
3. Click the bottom strip to switch to **Junk** and see skipped items. Right-click an item to change its loot rule.
4. Pause Trunk to reset a session. **Clear** in Junk only clears skipped items.

Each character keeps its own threshold, Junk history and Trunk session. Item rules, filter settings and window layout are shared.

## What gets picked up?

- By default, the filter uses the higher available vendor or Auctionator price. Grey items use vendor prices only.
- Money, quest items, rare or better items and unpriced drops normally bypass the price limit. Recognized gathering nodes also bypass item rules.
- Free-for-All uses normal filtering. Rolls, master-loot assignments and locked items keep the loot window open.
- Hold the autoloot modifier (Shift by default) to take everything once. Use `/jnt off` to disable filtering and restore Blizzard Auto Loot.

**Gold per hour** includes your looted coins, party shares and the estimated value of collected items. Trunk uses the higher available price even when you change the filter’s price source. Actual sales may differ.

## Useful commands

| Command | Action |
| --- | --- |
| `/jnt` | Show settings and all commands |
| `/jnt show` | Toggle the window |
| `/jnt 50s` | Set this character’s threshold |
| `/jnt rules` | Manage Always Loot and Never Loot |
| `/jnt source max` | Use the higher price for filtering. Also accepts `vendor` or `ah` |
| `/jnt compat` | Check for competing loot settings |

See [loot behavior and limitations](FEATURES.md), [testing](BACKLOG.md) and the [UI style guide](STYLE.md).
