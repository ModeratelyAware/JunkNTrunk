# Testing

Run from the repository root with Lua 5.1.

```sh
for file in tests/*.lua; do lua5.1 "$file" || exit 1; done
lua5.1 tools/profile.lua
```

The tests simulate client events and UI controls. The benchmark checks totals and measures Lua processing and memory for up to 50,000 sources. It excludes game rendering.

## In-game checks before release

- [ ] Race another player for a Free-for-All stack. Only the recipient should get Trunk credit.
- [ ] Verify a lost roll and a master-loot assignment stay accessible while ordinary items filter normally.
- [ ] Compare solo and party coin receipts with Trunk. Check that unrelated income is excluded.
- [ ] Loot an uncached stack during Auctionator startup and check its final value.
- [ ] Reopen a corpse after `/reload` and check for duplicate Junk entries.
- [ ] Gather green and rare drops, interrupt a gather, then try Pick Pocket followed by an unrelated corpse.
- [ ] Check `/jnt compat` with Gargul and Leatrix Plus.
- [ ] Switch characters and check thresholds and Blizzard Auto Loot restoration.
- [ ] Inspect long names and large totals at minimum width in both panes, paused and collapsed, at all four text sizes.
