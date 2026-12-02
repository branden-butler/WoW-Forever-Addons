# Class tradeskill progress bars

Secondary Professions now supports Rogue Poisons and Mage Comprehension alongside Lockpicking. Skills appear only when reported by the character API with a real rank and positive cap, independently of the weapon-skills toggle. Standard GetProfessions scanning accepts all returned slots, including nil holes, instead of truncating to six. Modern/legacy skill lists supplement class tradeskills. Lockpicking (633) and Poisons (40) support direct skill-line lookup for collapsed skill headers; Comprehension uses reported profession/skill-list metadata rather than a guessed ID.

Class crafting bars open OpenTradeSkill with a reported skill-line ID (Poisons has the known skill-line fallback); otherwise the native profession book remains the fallback. Normal combat spell schools and pet utility abilities are not invented as profession bars. Existing sorting, visibility, styling and saved setups apply.

This change adds progress tracking, not a bundled Poisons/Comprehension recipe catalog or guessed spell ownership. Recipe Finder continues to require independently established per-spell profession membership.

Blizzard confirms Mage Comprehension as a minor tradeskill: https://worldofwarcraft.blizzard.com/en-us/news/24302097/world-of-warcraft-forever-class-deep-dives-mage-and-shaman

Automated coverage: extended profession slot responses, nil slots, Rogue/Mage lists, collapsed-header Poisons lookup, zero rank, absence on other characters, legacy tuples and category placement. In game verify on a Rogue with learned Poisons and Mage with learned Comprehension; check progress changes, reload and native profession opening.
