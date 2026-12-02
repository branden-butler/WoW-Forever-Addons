# Modern recipe browsing windows

Recipe Finder and Client Catalog now match the settings window: dark opaque surfaces, thin borders, flat buttons, muted details panels and current-character class-colored dividers/highlights. Finder group headings and recipe titles use class accents; Known/Missing status colors retain their meanings. Existing filters, searches, sorting, grouped recipe rows, selection, scrolling, saved character views and catalog warnings remain intact.

Client Catalog uses reusable PBFModernUI chrome helpers declared in CatalogUI.lua (loaded before the main addon). Its row selection remains highlighted after mouse leave. Native popup dropdowns and details-scroll controls retain Blizzard behavior.

Automated mock integration exercises the production catalog's creation, class colors, filtering, row selection/details and close/reopen. Existing grouping, recipe data, profile and settings tests remain enabled. Verify both browsing windows visually in game.
