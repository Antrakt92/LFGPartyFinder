# Changelog

## 1.7.2 - 01-Jan-2027 — Search, party actions and listing drafts

### Finding a group

- Opening the finder during an interrupted search now recovers more reliably. Late replies and equivalent dungeon or language selections no longer leave the search in the wrong state.
- **Fits me** and missing role indicators now check each dungeon's capacity and avoid counting the leader twice when the roster is incomplete. New match alerts wait for enough information to confirm a match.
- Manual role choices stay consistent when WoW returns partial talent information.
- **+** checks the current result, party and role request before inviting, suggesting a player or asking to join. If the card changed during the click, you can review it before trying again.
- Contact times now update while you keep the tooltip open. Reused cards release details from previous results.

### Posting a listing

- **List Me**, **List Party** and **Unlist** now check that the action still matches what you clicked, including the selected dungeons, roles and party.
- Comments and selections survive more interruptions when you reopen the form, switch Blizzard tabs, return from an instance group or visit Settings during combat. Reusing the editor no longer treats a replacement comment as already posted.
- The addon checks restored options before enabling **Post**, limits retries if the Blizzard form is unavailable and follows the game's Discord voice chat availability.

### Readability and controls

- Long names, zones, search hints and translated menu labels fit better on narrow cards and beside paging controls. Wide custom fonts fall back when a shorter rendering improves readability.
- Font and language previews end when you leave the menu. Temporarily unavailable fonts can recover, and language labels refresh even if the menu was closed.
- You can click translated checkbox labels more easily. Settings headings, listing buttons and open menus adjust when the window or UI scale changes.

## 1.7.1 - 27-Dec-2026 — Group matches, invitations and listing drafts

### Finding players and groups

- **Fits me** no longer puts a four-player group at the top or plays a sound if WoW reports two openings for the last slot. You can still see the confirmed members while the roster updates.
- Role filters no longer count an unassigned player as a tank, healer or damage dealer based on conflicting totals. Class filters also account for the leader when the member list is incomplete.
- Hidden groups and contact marks stay in place when WoW temporarily omits the leader's name or the party ID and the other identifier still matches.
- A listing that briefly loses its details no longer looks new when it returns. If the only new match disappears during the same update, the alert stays silent.
- The dungeon menu skips duplicate entries and no longer shows a missing upper level limit as an open-ended range. Clearing the last dungeon now prompts you to choose one, even after a late reply or combat.
- Clicking **+** checks party membership, invite permissions and available space again. If WoW gives conflicting answers, the addon waits for a new click. Party members can still suggest a player to their leader.

### Listings and comments

- **List Party** waits for a confirmed party size and dungeon capacity before posting.
- If WoW immediately blocks a listing, you can retry without waiting for the timeout. A brief interruption during the click no longer clears your comment or dungeon selection.
- Closing Settings or returning from a failed post leaves newer edits in Blizzard's form intact, even if the new draft has the same text. The addon restores only the options it changed.
- The editor leaves Blizzard's form alone when it can't read the original options. It stops retrying after a blocked restore or repeated failures. Saved comments and whisper templates keep their previous text when WoW temporarily prevents reading the field.

### Fonts and layout

- Font and language menus refresh when Antrakt Fonts loads or the interface language changes. The font gallery now waits for the switch to finish so **Apply** works with the current choices.
- Font previews recover when WoW loads the original font late. Comments, message templates and tooltips can use your selected font for symbols missing from the shared font when Antrakt Fonts confirms support.
- Without the shared font, language menus use readable fallback names for other writing systems so you can switch back to **Game language**.
- Adjusted translated role labels, search filters, result messages and Settings buttons to give longer text more room.

### Guide and packaging

- The quick guide now shows how to avoid competing for cloth drops, find missing roles nearby and spot a group you can complete as a healer.
- The ZIP builder now checks the version, game interface, project ID when present and first changelog entry against the CurseForge upload requirements.

## 1.7.0 - 26-Dec-2026 — Missing roles, new matches and favorite dungeons

### Finding players and groups

- **Players** now shows your party's five slots in tank, healer and damage order for standard dungeons. Gray icons show which roles you still need.
- Turn on **Missing** to see players who can fill a gray slot. If your party already has three damage dealers, you'll see tanks and healers. Your manual role filters still apply. The setting starts off, is saved per character and pauses when WoW can't confirm the party's roles.
- **Fits me** puts groups you can complete with one of your roles first. Groups with unconfirmed openings appear last with a question mark. Full groups stay hidden while the filter is on.
- Filter **Groups** by Learning, Relaxed, Competitive or Expert without changing the playstyle on your own listing. **Reset filters** also clears the new filter for the current tab.
- Star a dungeon to pin it within your level range the next time you open the menu. Favorites are saved per character. Pinning leaves your selection and automatic recommendation alone.
- After a complete search, the menu shows filtered player and group counts for each selected dungeon without running another search. **Nearby only** checks each dungeon separately, so a player near one entrance no longer counts as nearby for every dungeon they selected.

### New matches and contact history

- Repeat a search with the same dungeons and search languages to see a green line on new listings for 15 seconds. Changing the order of the same dungeons keeps the comparison intact.
- Enable **New match sound** in Settings for one alert per refresh on the current tab. It's off by default. The first search, incomplete results, filter changes, previously contacted listings and groups with uncertain openings stay silent.
- A chat icon marks listings with a comment. Hover over the card to read it.
- A check mark on **+** shows that you invited the player, suggested them to your leader, requested an invite or sent a join message. Hover to see your last action and how long ago it happened. Clicking again too soon explains the two-second wait.
- Right-click a card to **Hide until reload**. The arrow beside the results count brings hidden cards back. Hidden cards stay hidden through refreshes.
- A party can be recognized by its group ID or its leader, so changing leaders or relisting can preserve the hidden state and the latest contact mark. Solo listings are tracked separately. Both lists clear on UI reload or logout.

### Search and listing fixes

- If the first search comes back empty and you change languages, a late reply can no longer fill the new search with the previous results. Duplicate error messages from an earlier search no longer interrupt a new search in Blizzard's browser.
- A temporarily missing player or group identity no longer causes false new-match alerts when the details return. The search prompt also updates when leveling makes a recommended dungeon available.
- Long result lists now respond to the mouse wheel as soon as the scroll range changes. The scrollbar clears when the results fit again.
- If your party or listing status changes while you hold the listing button, releasing it cancels the click. **List Me** can no longer turn into an unintended **Unlist** on that click.
- The addon rechecks your permissions, roles, dungeons and listing options before posting. If WoW blocks a request to unlist, the button recovers without waiting for a timeout.
- Opening and closing the comment editor preserves newer changes in Blizzard's form, even when dungeon or role information arrives late or WoW refuses part of the selection. Switching to a different listing in Blizzard's form no longer replaces your saved comment with the other listing's text.
- More invisible characters are treated as blank in comments and join messages. An empty join message requests an invite directly. Invalid saved templates revert to translated defaults, and deliberately empty templates stay empty.

### Fonts, languages and layout

- When available, choose **Antrakt Fonts...** in the font menu to search and compare two fonts side by side. **Apply** selects font B. **Close** keeps your current choice. The addon still works with Blizzard fonts if Antrakt Fonts is disabled.
- Font previews and menus now check that WoW applied the requested face, size and style. Text can recover from a temporary font failure. The menu no longer asks you to install Antrakt Fonts when its base font is already available.
- Added translations for the new controls and tooltips in all supported interface languages. An unsupported saved language falls back to the game language.
- Adjusted menu labels, role controls and listing buttons to fit longer translations. Shortened two Russian settings labels to prevent clipping. **Search** stays in place when you join a party.
- Fixed a difference in line endings that could produce different ZIP files from the same source on Windows and Linux.

## 1.6.9 - 20-Dec-2026 — Search, listing comments and language previews

- An empty opening search now checks for late results without sending a second protected request from a timer. If another search is still running, wait for the prompt and click **Search** to refresh.
- Leaving combat restores the status of an ongoing search. After a timeout, the retry prompt waits until the previous search has cleared.
- Listings with blank or invisible leader names no longer offer an invite or whisper. A visible member name can still be displayed.
- Invisible formatting alone no longer creates a listing comment or sends a join whisper. Formatting in messages with visible text is preserved.
- Duplicate results from an earlier search no longer start an automatic search while Blizzard is still searching. If Blizzard replies immediately, you can click **Search** again without waiting for the timeout.
- Repeated failure notifications and queued replies from an earlier search no longer end a newer search prematurely.
- Automatic role selection recovers when talent data becomes available again. Your manual role choices stay unchanged.
- You can reopen the comment field once WoW enables it again. Posting stays disabled if the dungeon list disappears while the form opens. Losing party leadership during a refresh no longer causes a Lua error.
- The language and font selectors keep their labels readable while you preview a different writing system.
- Your typed comment stays in the Blizzard field while the dungeon list reloads. Posting becomes available again once both the list and the field are ready.
- Settings checks the dungeon, category, roles and party permissions again when Blizzard refreshes the form. If the selection changes, you can review it in Blizzard's form before posting.
- Switching straight from a language preview to **Players** or **Groups** restores the saved language on result labels and buttons.

## 1.6.8 - 15-Dec-2026 — Search retries and listing drafts

- Clicking **Search** cancels an older automatic retry even while WoW is loading dungeon information.
- Opening Settings preserves a different draft that Blizzard restores as its listing form opens. If the post button disappears during a refresh, the editor restores your earlier selections and waits for a new button.
- If you lose party leadership while hovering over the listing button, the tooltip now explains why the button became unavailable.
- A join message containing only spaces and invisible formatting characters now requests an invite directly. Empty comments no longer leave a marker or a blank saved draft. Messages with visible text keep their formatting characters.

## 1.6.7 - 14-Dec-2026 — Group actions and translated controls

- When WoW temporarily hides a group's identity, the card stays visible and pauses invites, join requests and whispers. Actions return when WoW provides the details again.
- If Blizzard replaces the listing buttons while you wait for a response, **Unlist** now prevents duplicate requests and the buttons recover their normal state when the wait ends.
- Long translations of **Find roles** and **Has roles** leave room for **My roles** when the window changes width.
- Previewing another language keeps the original text of your invite and join messages readable, including Cyrillic and Chinese templates.

## 1.6.6 - 13-Dec-2026 — Invitations, comments and menus

- If WoW blocks a party invite, the addon no longer whispers that the invite went through. Player and group cards also report blocked suggestions, join requests and whispers.
- The comment editor recovers when Blizzard loads or replaces its listing controls. You can reopen the field when it becomes available, and reusing the same button no longer registers extra clicks.
- After you toggle **Show all levels**, the dungeon list stays closed if you switch to another menu and quickly close it.
- Tooltips reapply the appropriate font when WoW reuses a line, keeping names and comments readable as you move between cards.

## 1.6.5 - 12-Dec-2026 — Search, comments and language previews

- Clicking **Search** during combat cancels an older automatic retry. You can start a fresh search after combat.
- When WoW cannot confirm your solo listing roles, invite messages show the number of open spots without guessing which roles the group needs.
- Keep Settings usable while Blizzard's comment field loads. If WoW replaces the field, the addon follows the current editor and leaves the new draft intact. **Open Blizzard form** waits until combat ends for you to click again.
- Language previews now use the same font coverage checks as the saved language. Hovering over a compatible language restores your preferred font.
- Hide tooltips when their controls disappear and keep the current tooltip visible when the mouse leaves a previous control.

## 1.6.4 - 11-Dec-2026 — Search and listing maintenance

- Keep manual searches out of the automatic retry queue. If an earlier Blizzard search is still settling, click **Search** again once it has finished.
- Calculate player counts and class columns in one pass. Paging through classes and resizing the window reuse the filtered results.
- Simplify the Settings controls and separate the native listing comment editor from the main window code. Added regression coverage for search timing, player paging, and package load order.

## 1.6.3 - 10-Dec-2026 — Smaller download and shared fonts

- Use Antrakt UI Sans from Antrakt Fonts for multilingual names, comments and interface text that needs broader character coverage. The LFG download no longer includes a separate copy of the font.
- Keep the Blizzard font as the automatic choice and preserve saved font selections when updating.
- CurseForge installs Antrakt Fonts automatically. If it is absent or disabled in WoW, LFG still opens with Blizzard fonts. Manual installs can add the Forever build of Antrakt Fonts 1.3.0 or later for the shared fonts.

## 1.6.2 - 10-Dec-2026 — Slow search responses

- Wait up to 30 seconds for Group Finder results so slow replies still populate the Players and Groups tabs.
- Keep repeated clicks from sending another request while the current search is running. When an earlier Blizzard search is still settling, click **Search** again after it finishes.

## 1.6.1 - 10-Dec-2026 — Search protection hotfix

- Stop waiting immediately when WoW blocks a Group Finder search. After a block, the addon stops sending background searches for the rest of the session. You can still click **Search** when ready.
- Keep **Antrakt Fonts** as a required CurseForge dependency.

## 1.6.0 - 10-Dec-2026 — Localized interface and live font previews

### New

- The interface follows the game language by default. Choose a language in Settings and hover to preview it before saving. There are 11 locale choices, including both Chinese variants, Korean, and Russian. Search languages have a separate control.
- Choose a font for the interface in Settings and preview it across the addon by hovering. Click to keep the preview or move away to restore the saved font.
- Antrakt Fonts is a required CurseForge dependency for this release. The CurseForge app installs the Forever font pack with LFG Party Finder. The addon includes Antrakt UI Sans for multilingual text and keeps a usable font when the separate pack is unavailable.

### Improved

- Localize the default invite and ask-to-join messages, including defaults saved by older versions. Keep custom messages, intentionally empty templates, and saved comments.
- Keep names, locations, and comments with mixed scripts readable when a decorative font is selected. Preserve the selected font for ordinary interface text and preview samples.
- Give role labels and checkmarks room beside their icons. Widen the search language selector and keep the plus button, page arrows, and comment indicator readable when changing fonts.

### Fixed

- Restore fonts and language previews safely when leaving or closing their menus. Rapid hover changes no longer use the edit-box font operation that caused a client crash.
- Update listing comment hints when previewing another language. Show a delayed listing refusal in the saved interface language.
- Keep partial search rows when Blizzard has yet to supply dungeon IDs or a valid member count. Show the listing when its details arrive without another search.
- Treat templates and comments made only of Unicode whitespace as blank. The join button uses the native invite request for a blank template, and meaningful text keeps its original Unicode spacing.
- Check the bundled font's integrity before packaging.

## 1.5.0 - 10-Dec-2026 — Nearby filtering and clearer group actions

### New

- Click the nearby count in Players to show only players in or near the selected dungeons. The setting is saved per character. Counts, class columns, and pages update without running another search.
- See how long ago the latest complete search reply arrived. The timer survives local filters and tab switches, and stays hidden for partial or stale results.
- Group cards identify the leader's zone and show a New Player Friendly flag alongside the playstyle when that group welcomes beginners.

### Improved

- Hover over the plus button or right-click a listing to see the action it will take. Player cards offer Invite to Party or Suggest Invite. Group cards offer Send join message or Request Invite, depending on the message template.
- If a listing changes before you click, Party Finder asks you to search again. If the action changes before you click, it asks you to try again. A rejected stale action leaves the next valid action available.
- Show an error if WoW cannot open the manual whisper field. If an invite was requested and the follow-up whisper failed, report both outcomes.
- Prompt for a new search when dungeon or language selections change. Explain when actions are paused while dungeon information loads, then restore them once the selection can be verified.
- Update the search-status tooltip while the pointer stays over it. Long or filtered status messages can show the last search time in the tooltip.

### Fixed

- Keep the correct receipt time when results follow an empty first reply. Keep delayed Blizzard replies out of a newer Party Finder search, including searches for the same dungeon and after a filter change.
- Keep the comment editor usable and preserve the draft when WoW refuses scripted focus during opening, closing, or handoff to the Blizzard form.

### Documentation

- Updated the guide and all four screenshots to show the current Players, Groups, and Settings views.

## 1.4.10 - 09-Dec-2026 — Reliable search and listing drafts

- Keep overlapping Blizzard searches from replacing newer Party Finder results.
- Save a recovered comment when opening the Blizzard listing form.
- Wait for dungeon data before restoring the previous listing form, and show when the dungeon picker is still loading.

## 1.4.9 - 08-Dec-2026 — Readable comments and reliable search

- Show listing comments as readable text. Highlight comments and their card markers in turquoise.
- Save a listing comment once WoW makes the text readable again, including after Settings closes when the addon still owns the draft.
- Keep late replies from Blizzard's search out of a newer Party Finder search for the same dungeon.
- Check that the release archive preserves visible, unique changelog headings.

## 1.4.8 - 05-Dec-2026 — Listing draft protection

- Keep the Blizzard listing draft untouched when WoW cannot read the comment field. Review the draft before trying List Me or List Party again.

## 1.4.7 - 03-Dec-2026 — Group actions and listing role recovery

- Block join requests and whispers from stale group cards when the group changes after a search.
- Restore temporary listing roles and form settings at logout or `/reload` when the game allows it. Saved listing comments are preserved.

## 1.4.6 - 03-Dec-2026 — Search results and listing recovery

- Keep the right status when searches overlap or resume after combat. Mark partial results and keep reported listings out of the results.
- Update dungeon capacity and nearby marks when WoW's data arrives, without running a new search.
- Protect unsent listing comments and recover the original roles after a refused listing. Wait for WoW to finish unlisting when you use its queue menu.
- Recover invalid saved listing preferences and explain when combat blocks an invite or join request.
- Check that the packaged changelog keeps previous release headings visible.

## 1.4.5 - 29-Nov-2026 — Search status and listing drafts

- Keep search status visible when results update or a reported listing is removed. Clear the loading message when dungeon data is ready, even before the first search.
- Wait for Blizzard's previous listing form to be restored before reopening the comment editor. Preserve newer drafts and role choices.
- Keep long status messages clear of the class headers at larger font sizes. Hover over a shortened message to read the full text.
- Verify that previous release headings are retained in the packaged changelog.

## 1.4.4 - 28-Nov-2026 — Nearby zones and roster fixes

- Nearby recognizes more dungeon entrance areas, including Moonbrook for Deadmines and Dun Morogh for Hall of Thanes.
- Search and listing wait for the complete dungeon selection. Existing results and typed listing comments survive temporary data gaps.
- Group cards keep known class colors when individual roles are unavailable. Class exclusions use aggregate counts only when they agree with the visible roster.

## 1.4.3 - 27-Nov-2026 — City of Dalaran proximity

- When searching for City of Dalaran, players in Dalaran and Hillsbrad Foothills now appear as nearby. Players in Dalaran itself get the highest priority.

## 1.4.2 - 26-Nov-2026 — Search and listing fixes

- The first search can retry once after combat if it returned no players or groups and the search is still open.
- The dungeon picker refreshes when eligibility changes, so older entries can no longer change your selection.
- If WoW rejects a listing, you can retry from the same form with your comment intact.
- The built-in Group Finder opens correctly from the queue status icon and Friends list while the addon tab is visible.
- Release archives reject duplicate version entries in the changelog.

## 1.4.1 - 24-Nov-2026 — Full-width Group Finder tabs

- Players, Groups and Settings now share the full width of the tab row with equal spacing on both sides.

## 1.4.0 - 24-Nov-2026 — Group cards and search filters

- Group cards show tank, healer and damage slots in a consistent order. Gray icons mark confirmed openings. The listing's playstyle appears when WoW provides it.
- **Fits me** starts enabled and remembers your choice per character. Groups follow WoW's result order. Nearby players still appear first in their class columns.
- Dungeon and language menus share a compact design. Dungeon level ranges are aligned, selected languages appear on the button, and the Group Finder portrait stays visible.
- Keep saved dungeon choices while WoW loads the catalog. Keep card text, comments and extra dungeon counts readable with larger client fonts.
- Keep invite and suggest actions tied to the option you selected. Send the configured invite whisper when the listing role is temporarily unavailable, and recover cleanly after an uncertain listing attempt.
- Make completed ZIP files available without exposing a partial archive or overwriting an existing build.

## 1.3.0 - 24-Nov-2026 — Suggest Invite

- Use the plus button or **Suggest Invite** on a player card to suggest that player to your party leader.
- Keep dungeon search results while the details of an active listing are loading. Card actions resume when the selection can be verified.
- Build the ZIP from the same TOC and changelog bytes that were validated.

## 1.2.5 - 23-Nov-2026 — Unlist and dungeon search fixes

- Prevent duplicate unlist requests while WoW is processing a removal from the built-in Group Finder.
- Keep search results when dungeon availability is temporarily unreadable. Actions resume once the selection can be verified.
- Check that release ZIPs retain the full changelog.

## 1.2.4 - 22-Nov-2026 — Join roles and search recovery

- Join requests sent with a blank whisper template now include your selected roles. Clear all role selections to request an invite without specifying a role.
- Search results return automatically when WoW lifts its chat restriction. Reported listings stay hidden.
- The ZIP builder rejects release versions with leading zeros.

## 1.2.3 - 20-Nov-2026 — Packaging maintenance

- Fixed an issue where an interrupted ZIP write could block the next build. In-game behavior remains the same as in 1.2.2.

## 1.2.2 - 19-Nov-2026 — Listing and search recovery

- Keep Blizzard's Post button disabled while a listing request is pending. Restore its normal availability when the request settles and combat restrictions permit it.
- Retry automatic search on the next open after a search error or timeout.

## 1.2.1 - 18-Nov-2026 — Listing and filter fixes

- Wait for a listing submitted through Blizzard's window before allowing List Me to post again.
- Recover the first automatic search when Blizzard's search interrupts it.
- Keep Reset filters available when a search status message appears above retained results.
- Show all levels leaves dungeon selection empty when no dungeon is recommended. You can still select one manually.

## 1.2.0 - 17-Nov-2026 — Reset search filters

- Reset class and role filters when they hide all results, without changing the selected dungeons or search languages.

## 1.1.1 - 16-Nov-2026 — Listing and search fixes

- Wait for WoW to finish posting a listing with a comment before allowing another listing. If WoW immediately refuses the post, the comment editor stays open for a retry.
- Restore the comment controls after combat and show the full saved draft when you hover over it in Settings.
- Keep the dungeon menu closed after switching tabs or closing the window.
- Remove listings that WoW hides after a successful report and handle a search that WoW refuses immediately.

## 1.1.0 - 15-Nov-2026 — Listing comments in Settings

- Write a listing comment in WoW's own field inside Settings and publish from there. Your draft is saved for reference between sessions.
- Use List Me or List Party for a quick listing without a comment. List Party checks whether your party has room for the selected dungeons.
- Preserve existing Blizzard drafts and let you reopen the comment editor after WoW refreshes the form or a listing ends.
- Recover the first automatic search when the dungeon list is still loading, and keep equally ranked groups in WoW's result order.

## 1.0.2 - 15-Nov-2026 — Group roles and search fixes

- See which roles Room for me uses while in a party or listed solo.
- Show why only the party leader can list or unlist, and refresh the button when leadership changes.
- Give dungeon names their own row on group cards.
- Restore your previous roles when WoW immediately refuses to create a listing.
- Reduce stale results after overlapping searches, and resume queued searches after combat.

## 1.0.1 - 15-Nov-2026 — LFG Party Finder

- Party Finder Forever is now LFG Party Finder. Your settings and /pff command carry over.

## 1.0.0 - 15-Nov-2026 — First public release

- Open Party Finder Forever from the standard Group Finder binding or its map tab.
- Search multiple dungeons and browse players by class, with nearby players first.
- Review group composition and filter by filled roles or room for one of your roles.
- Share class exclusions and language preferences across the Players and Groups tabs.
- List yourself or your party with saved roles, playstyle, voice preferences and a New Player Friendly flag.
- Customize invite and join whispers and save a listing comment between sessions.
- Turning off automatic dungeon selection keeps only manually selected dungeons.
