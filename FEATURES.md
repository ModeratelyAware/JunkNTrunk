# Loot behavior and limitations

## Filtering

The addon checks eligibility before applying item rules. An item reserved for a roll or master-loot assignment stays available even if it is on Always Loot. Ordinary items on the same corpse still use the filter.

Recognized nodes bypass price and item rules. For ordinary drops, Never Loot and Always Loot take precedence over quality and price. Quest items on Never Loot stay open for a manual decision.

Changing a loot rule or threshold leaves the current window under manual control. New decisions start with the next window. A request already sent to the game can still complete.

## Other loot addons

Type `/jnt compat` to see detected settings. The addon warns about overlaps and leaves other addons’ settings unchanged.

- **Gargul PackMule** can pick up skipped items through its solo and group auto-confirm options. Disable those options to enforce Junk rules. Disable Auto loot gold to avoid duplicate requests.
- **Leatrix Plus** can accelerate Blizzard autoloot or suppress binding prompts. Check Faster auto loot and Disable loot warnings if you see unexpected pickups. The report reads saved preferences.

## Tracking accuracy

| Situation | What to expect |
| --- | --- |
| Grouped pickup | Trunk checks for a full stack increase in your bags within two seconds. Rapid consumption or another pickup of the same item can affect attribution. |
| Coins | Only recognized personal and party loot receipts count. A delayed receipt belongs to the session running when it arrives. Missing receipts can undercount earnings. |
| Reopened corpse | Junk remembers up to 1,000 skipped stacks per character for 15 minutes across reloads. Missing source IDs or expired entries can produce repeats. |
| Missing item data | A price-dependent item waits up to one second for client data. Unresolved items stay available for manual pickup. |
| Gathering and Pick Pocket | The addon matches a cast to one window. Without a readable target or source, the next window can be misidentified. |
| Locked or ambiguous loot | The addon leaves these slots open. Manual awards may be missing from Trunk. |

## Blizzard Auto Loot

Filtering temporarily disables Blizzard Auto Loot. Turning filtering off restores this character’s saved preference. Other characters restore theirs on their next login while filtering remains off.

If you see an upgrade warning about an older shared backup, check Blizzard Auto Loot on each affected character with filtering off. The old backup did not identify its owner.
