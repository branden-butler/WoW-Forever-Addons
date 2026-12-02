# Hide bars in combat

General > Hide profession bars in combat is off by default. When enabled, entering combat hides the compact panel, category labels and individual bars; leaving combat redraws using current visibility and mode preferences. Combat state is also checked on every redraw, including periodic scans and login/reload in combat, so refreshes cannot make bars reappear while fighting.

The option is saved per character and included in newly saved display setups. Existing setups missing it retain the default off after loading. No hidden-bar flags or positions are rewritten. Recipe Finder, Client Catalog, settings and minimap launcher stay available. Tooltips owned by the hidden bars/panel are dismissed without hiding another addon's tooltip.

Automated tests cover enable/disable, compact/individual modes, combat events, state-query fallback, tooltip ownership, unchanged visibility flags and saved setup loading. Verify enter/exit combat and reload while fighting in game.
