# MapUtils by D4KiR

## [v1.10.40](https://github.com/d4kir92/MapUtils/tree/v1.10.40) (2026-12-12)
[Full Changelog](https://github.com/d4kir92/MapUtils/compare/v1.10.39...v1.10.40) [Previous Releases](https://github.com/d4kir92/MapUtils/releases)

- v1.10.40  
- Maraudon & Desolace Pin Updates  
    - Added all 4 Vyletongue Corruption (7029 / 7041) objective pins on Maraudon Caverns, replacing the placeholder 93016 pin, and updated shared instance pin quest metadata  
    - Added Filled Cerulean Vial (17696) pin on Desolace with usage hint and updated Vial of Earth Song Water (258296) coordinates on Maraudon Zaetar's Grave  
- Maraudon & Desolace Pins & Objective Pin Support  
    - Updated Maraudon Caverns pins (Gem of the Fourth/Fifth Khan patrol hints, A Brief History Lesson objective), added Desolace pins for Gems 1-3, and added Vial of Earth Song Water (258296) on Maraudon Zaetar's Grave  
    - Linked Filled Cerulean Vial (17696), outside Khan gems (17757, 17761-17763), and Vial of Earth Song Water (258296) to their quests in shared instance pin tracking  
    - Enabled objective pin rows in instance pin loading so quest-linked objective pins display on instance maps  
- Hide city labels in Map Only and fade in from 80% city terrain  
    - Hide city district labels whenever City Map Style is set to Map Only, regardless of zone map style or One Map state  
    - Ensure embedded cities obey custom city terrain fade sliders even when City Map Style is still on its default value, and stop city labels from reading zone terrain alpha  
    - Fade city district labels in between 80% and 100% city terrain opacity so they no longer overlap painted map labels during transitions  
- Stop resetting saved quest nameplate setting on update  
    - Remove one-time QUESTNAMEPLATES\_OPTIN\_V1 migration so existing users keep their saved QUESTNAMEPLATES setting while new installs still default to off  
- Show quest giver quests and turn-ins in 3D NPC tooltips  
    - Show available quests, ready turn-ins (with follow-ups), and active turn-ins when hovering quest giver NPCs in the world  
    - Add "Show quests in NPC tooltips" option under Quests settings (enabled by default) with all 11 locales  
    - Add Maraudon quest item pins (Gem of the Fourth/Fifth Khan) and shared objective marker pin support on instance maps  
