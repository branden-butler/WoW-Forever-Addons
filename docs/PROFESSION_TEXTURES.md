# Native profession bar textures

Fonts & Colors > Bar colors > Profession Textures selects the client's native Skillbar_Fill_Flipbook profession artwork, including Leatherworking and Skinning when those atlases are present. The artwork is sampled as a static first frame (2 columns, 34px frame height), matching the native rank bar atlas layout without playing a continuous animation. A modest dark tint helps light text remain readable.

Unsupported skills or missing client artwork use Dark Profession fills. Switching to a flat palette resets texture coordinates. This uses existing game assets, needs no external files, and saves per character.

Source reference for the atlas format/layout: https://github.com/Ketho/wow-ui-source-forever/blob/forever/Interface/AddOns/Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRankBar.lua

In-game testing should compare Leatherworking and Skinning with their native profession windows, check weapon fallback, and switch back to a flat palette. Automated checks cover first-frame UV cropping and missing/error responses.
