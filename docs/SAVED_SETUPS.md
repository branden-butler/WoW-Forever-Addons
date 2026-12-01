# Saved display setups

Open /profbar > Saved Setups. Enter a name and click Save Current to create or update an account-wide snapshot. Select a setup from the dropdown and Load to copy it to the current character. Delete removes that snapshot and disables its shared-login selection if needed; already applied character settings stay intact.

Use this setup on all characters marks the selected saved snapshot as the account's login default and applies it to the current character immediately. Other characters apply it the next time they log in. Uncheck to retain each character's existing settings on future logins. Changes are not continuously synchronized: Save Current again with the same name to update the shared setup.

Snapshots copy only an explicit display whitelist: mode, fonts/casing/colors, texture palette, background, sizes/opacity, title/category options, skill visibility, order, bar positions, locking, gain feedback and minimap preferences. Recipe knowledge, character skill values, vendor observations and catalog data are excluded. Tables are copied so editing one character cannot mutate a saved setup or another character. Existing per-character settings remain the default until the user opts in.

Validation: automated tests cover save/load, same-name update, shared login, disabling/removing a shared setup, nested-copy isolation and exclusion of game data. In game save a setup, load it on an alt, enable shared login, verify after reload, then disable and verify local settings persist.
