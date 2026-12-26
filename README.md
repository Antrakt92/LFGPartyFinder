<p align="center">
  <img src="screenshots/logo.png" alt="LFG Party Finder map and compass logo" width="112" height="112">
</p>

<h1 align="center">LFG Party Finder</h1>

<p align="center">
  Dungeon LFG for the World of Warcraft: Forever Group Finder.
</p>

<p align="center">
  <a href="https://github.com/Antrakt92/LFGPartyFinder/releases/latest"><strong>Download for Forever</strong></a>
  · <a href="https://www.curseforge.com/wow/addons/party-finder-forever"><strong>CurseForge</strong></a>
  · <a href="CHANGELOG.md"><strong>Changelog</strong></a>
</p>

<p align="center">
  <a href="https://github.com/Antrakt92/LFGPartyFinder/releases"><img src="https://img.shields.io/github/v/release/Antrakt92/LFGPartyFinder?label=release&amp;color=22c55e" alt="Latest stable release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-3b82f6" alt="WoW: Forever">
</p>

Press **I** as usual. LFG Party Finder filters the dungeon listings in WoW
Forever's built-in Group Finder. Other players don't need the addon to show up.

- **Lost another `/roll` for that robe?** If you're playing a mage, switch off
  Mage, Priest, and Warlock on **Groups** to hide parties with other cloth
  wearers. Want a tank already in the group? Click the shield under **Has roles**.
- **Three DPS and a dream?** On **Players**, turn on **Missing** and click the
  nearby count. You'll see tanks and healers already in or near your dungeon.
- **Healing tonight?** Pick only Healer under **My roles** and leave **Fits me**
  on. Four-player groups that just need a healer go to the top.

<p align="center">
  <a href="#installation">Install</a>
  · <a href="#getting-started">Quick setup</a>
  · <a href="#features">Features</a>
  · <a href="#help-and-feedback">Help</a>
</p>

The screenshots use example listings.

![Player search with class columns, the nearby toggle and time since the last search](screenshots/players.png)

<details>
<summary>Group search, class filters, and settings</summary>

![Group search with open roles, leader zones and New Player Friendly flags](screenshots/groups.png)
![The second page of player classes with Nearby only enabled](screenshots/player-classes.png)
![Settings with invite and join messages and the listing comment editor](screenshots/settings.png)

</details>

## Installation

Install through [CurseForge](https://www.curseforge.com/wow/addons/party-finder-forever).
For a manual install, download the packaged ZIP under **Assets** in the
[latest release](https://github.com/Antrakt92/LFGPartyFinder/releases/latest).
Extract the `PartyFinderForever` folder into `Interface/AddOns` in your WoW Forever
client. The CurseForge app also installs
[Antrakt Fonts for Forever](https://www.curseforge.com/wow/addons/antrakt-fonts).
For a manual install, add Antrakt Fonts 1.3.0 or later for the shared font
collection and broader multilingual coverage. LFG runs with Blizzard fonts
when Antrakt Fonts is absent or disabled.

## Getting started

1. Press **I**, the default Group Finder binding, or type `/pff`. The map button
   beside Group Finder opens the same panel.
2. Select one or more dungeons and click **Search**. The first recommended dungeon
   is selected automatically until you choose dungeons by hand or turn that setting off.
   If a previous search is still finishing, wait for the refresh prompt and click
   **Search** again. The addon checks for late results without retrying from a timer.
3. Switch between **Players** and **Groups**. Click a class icon to include or
   exclude it in both views, or use **Search languages** to narrow the results.
   If class or role filters hide all results, click **Reset filters** to see them again.
4. Hover over **+** to see whether it invites a player, suggests an invite to your
   party leader, or contacts a group. Right-click a card for **Send Message** and
   other actions.

## Features

- **Dungeons.** Star a dungeon to pin it within the current level range the next
  time you open the menu. Pins are saved per character and never change which
  dungeons you search. After a complete search, each selected dungeon shows its
  player and group counts with your filters applied.
- **Players.** Browse by class and role. Players in or near the selected dungeon
  appear first in each class column. Click the nearby count to show just those
  players. Hover for the full name, location, activities, and specialization when
  the game supplies it.
- **Your party.** On **Players**, turn on **Missing** to find players for the gray
  slots in your party. With three damage dealers, for example, you'll see tanks
  and healers. This optional filter remembers your choice per character, works
  alongside manual role filters and pauses when the party's roles are unclear.
- **Groups.** Filter by playstyle without changing your own listing. In a
  standard dungeon lineup, slots appear in tank, healer, and damage order. Gray
  icons show open slots and colored bars show classes. **Fits me** starts enabled
  and puts groups you can complete first. A question mark at the end of the list
  means WoW couldn't confirm an opening for your roles. Turn the filter off to
  see other groups. The setting is saved per character. The card shows the
  leader's zone and a flag for listings that welcome new players.
- **New matches.** Repeat a search with the same dungeons and languages. A green
  line marks new listings for 15 seconds. **New match sound** in Settings is off
  by default. Turn it on for one sound when new matches appear on the current tab.
  The results status shows how long ago the last complete search finished.
- **Cards.** Hover over a card with a chat icon to read the comment. A check mark
  on **+** indicates a previous action. Hover to see what you did and when.
  Right-click a card to **Hide until reload**. Click the arrow beside the results
  count to bring back hidden cards. A group can be recognized by its party ID or
  its leader. Solo listings are tracked separately. Both the history and hidden
  list clear when you reload the UI or log out.
- **Listing.** Choose one or more roles and use **List Me** or **List Party**. The flag
  marks a listing as **New Player Friendly**. Listing options include playstyle and
  voice chat. To publish with a comment, type in the WoW field in Settings and use
  the listing button below it.
- **Messages.** Customize invite and join whispers in Settings. The group action
  is **Send join message** when the template produces a message or **Request Invite**
  when it is empty.
- **Search languages.** All supported languages are enabled by default. The search
  uses the listings available in your WoW session.
- **Interface language.** Settings follows the game language by default. You can
  preview another language by hovering over it and click to save the choice
  without changing search filters. Dungeon
  names, player names, and other game data are displayed as supplied by WoW.
- **Fonts.** Automatic uses Blizzard fonts. The addon uses the shared Antrakt UI
  Sans for multilingual names and comments and when the selected interface
  language needs a different script and Antrakt Fonts supplies the shared face.
  Hover over a compatible font to preview it across the addon.
  Move away to restore your saved font, or click to keep the previewed font.
  If **Antrakt Fonts...** appears in the menu, open it to search and compare
  two fonts. **Apply** selects font B. **Close** leaves your choice alone.
  Antrakt Fonts includes the [font's license notices and source recipe](https://github.com/Antrakt92/AntraktFonts/tree/3bcd777c20a2b0d01ec7631fb58a1cd578a73124/baseline).

## Help and feedback

- `/pff` opens LFG Party Finder.
- `/pff settings` opens Settings.
- Report a problem in [GitHub Issues](https://github.com/Antrakt92/LFGPartyFinder/issues).
- See [LICENSE](LICENSE) for reuse terms.
