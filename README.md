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

Find dungeon players and groups from the regular Group Finder window. See who is
near the dungeons you chose, compare group composition, and create your own
listing from the same panel.

<p align="center">
  <a href="#installation">Install</a>
  · <a href="#getting-started">Quick setup</a>
  · <a href="#features">Features</a>
  · <a href="#help-and-feedback">Help</a>
</p>

| Players | Groups | Your listing |
|---|---|---|
| Class columns, role filters and nearby players first. | Group roles, class colors, and open slots that match your roles. | Pick your roles, list yourself or your party, and unlist with one click. |

The screenshots show the original release. See [Features](#features) for the current controls.

![Player search with class columns, nearby markers and invite buttons](screenshots/players.png)

<details>
<summary>Group search, class filters, and settings</summary>

![Group search with role icons and class-colored bars](screenshots/groups.png)
![Player search on a second page with classes excluded](screenshots/player-classes.png)
![Settings for automatic dungeon selection, whispers and listing comments](screenshots/settings.png)

</details>

## Installation

Install through [CurseForge](https://www.curseforge.com/wow/addons/party-finder-forever).
For a manual install, download the packaged ZIP under **Assets** in the
[latest release](https://github.com/Antrakt92/LFGPartyFinder/releases/latest).
Extract the `PartyFinderForever` folder into `Interface/AddOns` in your WoW Forever
client. The addon is standalone and is built for WoW Forever 1.60.1.

## Getting started

1. Press **I**, the default Group Finder binding, or type `/pff`. The map button
   beside Group Finder opens the same panel.
2. Select one or more dungeons and click **Search**. The first recommended dungeon
   is selected automatically until you choose dungeons by hand or turn that setting off.
3. Switch between **Players** and **Groups**. Click a class icon to include or
   exclude it in both views, or use **Languages** to narrow the search languages.
   If class or role filters hide all results, click **Reset filters** to see them again.
4. Click **+** to invite a player or contact a group leader. Right-click a card for
   **Send Message** and other actions.

## Features

- **Players.** Browse by class and role. Players in or near the selected dungeon
  appear first in each class column. Hover for the full name, location, activities,
  and specialization when the game supplies it.
- **Groups.** See the playstyle, class colors, and open roles when available. In a
  standard dungeon lineup, slots appear in tank, healer, and damage order. Gray
  icons show open slots. **Fits me** starts enabled and shows groups with an opening
  for any selected role. Click it to see other groups that match your filters. The
  setting is saved per character. Hover to see the roster and any listing comment.
- **Listing.** Choose one or more roles and use **List Me** or **List Party**. The flag
  marks a listing as **New Player Friendly**. Listing options include playstyle and
  voice chat. To publish with a comment, type in the WoW field in Settings and use
  the listing button below it.
- **Messages.** Customize invite and join whispers in Settings. With an empty
  join-message template, the addon uses WoW's request-invite action.
- **Search languages.** All supported languages are enabled by default. The search
  uses the listings available in your WoW session.

## Help and feedback

- `/pff` opens LFG Party Finder.
- `/pff settings` opens Settings.
- Report a problem in [GitHub Issues](https://github.com/Antrakt92/LFGPartyFinder/issues).
- See [LICENSE](LICENSE) for reuse terms.
