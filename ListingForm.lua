local _, addon = ...
local read, isReadable, L = addon.Read, addon.IsReadable, addon.Translate

function addon.CreateListingForm(ui)
    local form, parts = {}, {}
    local nativeDraft, inlineComposer
    local observedPosts, observedListings = {}, {}
    local editRevisions, observedViews = addon.nativeEditRevisions, {}
    -- A refresh can swap controls and later reuse the ones we disabled.
    local pendingButtons = setmetatable({}, { __mode = "k" })
    local deferredNativeDraft, deferredComposer, restoringComposer
    local OpenListingDetails, RefreshCommentEditor, ReleaseDetachedDraft, RestoreDeferredComposer
    local Tooltip, ShowTooltip, HideTooltip = ui.tooltip, ui.showTooltip, ui.hideTooltip
    local button, text, SetContentText = ui.button, ui.text, ui.setContentText

    local function PaintCommentHint()
        local hint = parts.commentHint
        if not hint then return end
        local value = hint.detail and L(hint.key, hint.detail) or L(hint.key) or ""
        addon.PaintContentFont(hint, hint.detail)
        hint:SetText(value)
    end

    local function SetCommentHint(key, detail)
        parts.commentHint.key, parts.commentHint.detail = key, detail
        PaintCommentHint()
    end


    local function NativePartyActivitiesReadable(listing)
        local activities = read(listing.activities, "table")
        if not activities then return false end
        for id, selected in pairs(activities) do
            local checked = read(selected, "boolean")
            if checked == nil then return false end
            if checked then
                local activityID = read(id, "number")
                local info = activityID and read(C_LFGList.GetActivityInfoTable(activityID), "table")
                if not info or read(info.maxNumPlayers, "number") == nil then return false end
            end
        end
        return true
    end

    local function LayoutBlocked(listing)
        if not deferredComposer then return false end
        local comment = listing.ActivityView and listing.ActivityView.Comment
        for _, original in ipairs(deferredComposer.frames) do
            if not original.restored and (original.frame == listing.PostButton or original.frame == comment) then
                return true
            end
        end
        return false
    end

    local function LockButton(control)
        if pendingButtons[control] and control.IsEnabled and read(control:IsEnabled(), "boolean") == false then return end
        pendingButtons[control] = true
        control:SetEnabled(false)
    end

    local function RefreshNativePostPending()
        local listing = LFGListingFrame
        if not listing or not observedListings[listing] or InCombatLockdown() then return end
        local post = listing.PostButton
        local grouped, active, waiting = addon.ListingState()
        local loading = inlineComposer and inlineComposer.dungeonsLoading and nativeDraft and nativeDraft.listing == listing
        local blocked = waiting or loading or LayoutBlocked(listing)
        if post and not blocked and pendingButtons[post] then
            blocked = not isReadable(listing.dirty)
                or (grouped ~= false and listing.dirty and not NativePartyActivitiesReadable(listing))
            if not blocked then
                pendingButtons[post] = nil
                -- Recompute native permissions, comment validity and dirty state.
                listing:UpdatePostButtonEnableState()
            end
        end
        if post and blocked and type(post.SetEnabled) == "function" then
            LockButton(post)
        end
        local back = listing.UpdateBackButtonEnableState and listing.BackButton
        if waiting and active == true and back then
            LockButton(back)
        elseif back and pendingButtons[back] then
            pendingButtons[back] = nil
            listing:UpdateBackButtonEnableState()
        end
    end


    local function RestorePendingNativeForm()
        RestoreDeferredComposer()
        if deferredNativeDraft and not deferredComposer then ReleaseDetachedDraft(deferredNativeDraft) end
    end


    local function CommentAnchorsMatch(frame, points)
        if read(frame:GetNumPoints(), "number") ~= #points then return false end
        for _, expected in ipairs(points) do
            local point, relative, relativePoint, x, y = frame:GetPointByName(expected[1])
            if read(point, "string") ~= expected[1] or not isReadable(relative) or relative ~= expected[2]
                or read(relativePoint, "string") ~= expected[3]
                or read(x, "number") ~= expected[4] or read(y, "number") ~= expected[5] then return false end
        end
        return true
    end

    local function SetCommentAnchors(frame, points)
        if CommentAnchorsMatch(frame, points) then return end
        frame:ClearAllPoints()
        for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
        if not CommentAnchorsMatch(frame, points) then error("Native frame could not be anchored") end
    end

    local restoreLimit = 5
    local function LayersMatch(original)
        local frame = original.frame
        return read(frame:GetFrameStrata(), "string") == original.strata
            and read(frame:GetFrameLevel(), "number") == original.level
    end

    RestoreDeferredComposer = function()
        local composer = deferredComposer
        if not composer or restoringComposer then return end
        restoringComposer = true
        local anchored, restored = true, true
        for _, original in ipairs(composer.frames) do
            if not original.restored then
                local frame = original.frame
                if not composer.stopped then
                    pcall(SetCommentAnchors, frame, original.points)
                    pcall(frame.SetFrameStrata, frame, original.strata)
                    pcall(frame.SetFrameLevel, frame, original.level)
                end
                -- A setter can succeed before a later stock callback raises.
                local readable, matches = pcall(CommentAnchorsMatch, frame, original.points)
                local checked, layers = pcall(LayersMatch, original)
                original.restored = readable and matches and checked and layers
                anchored = anchored and readable and matches
                restored = restored and original.restored
            end
        end
        restoringComposer = nil
        if not restored and not composer.stopped and not InCombatLockdown() then
            composer.attempts = (composer.attempts or 0) + 1
            composer.stopped = composer.attempts >= restoreLimit
        end
        -- After repeated failures, wait for the stock anchors without more writes.
        if restored or (anchored and composer.stopped) then deferredComposer = nil end
    end

    local function CloseInlineComposer()
        local composer = inlineComposer
        if not composer then return end
        inlineComposer = nil
        if Tooltip():GetOwner() == parts.commentReferenceOwner then HideTooltip() end
        parts.commentComposer:Hide()
        parts.commentFallback:Hide()
        parts.commentHint:Show()
        deferredComposer = composer
        RestoreDeferredComposer()
        if deferredComposer then RefreshNativePostPending() end
    end

    local function NativeDraftMatches(listing, data, allowUnreadable, partialCount)
        local complete = true
        local function differs(actual, expected)
            if actual == nil then complete = false end
            return actual ~= expected and (not allowUnreadable or actual ~= nil)
        end
        local count = partialCount or #data.activityIDs
        if differs(read(listing:GetCategorySelection(), "number"), addon.dungeonCategory)
            or differs(read(listing.selectedActivities, "number"), count) then return false end
        if not partialCount then
            local view = listing.ActivityView
            local friendly = listing.NewPlayerFriendlyButton and listing.NewPlayerFriendlyButton.CheckButton
            local friendlyEnabled
            if friendly then friendlyEnabled = read(friendly:GetChecked(), "boolean") end
            if differs(read(view.generalPlaystyle, "number"), data.generalPlaystyle)
                or differs(read(listing.voiceMode, "number"), data.voiceMode)
                or differs(friendlyEnabled, data.newPlayerFriendly) then return false end
        end
        for i = 1, count do
            if differs(read(listing:IsActivitySelected(data.activityIDs[i]), "boolean"), true) then return false end
        end
        if allowUnreadable then
            for key, selected in pairs(read(listing.activities, "table") or {}) do
                local id = read(key, "number")
                if id and read(selected, "boolean") == true then
                    local expected = false
                    for i = 1, count do
                        if id == data.activityIDs[i] then expected = true; break end
                    end
                    if not expected then return false end
                end
            end
        end
        return true, complete
    end

    local function NativeDraftRolesMatch(roles, allowUnreadable)
        if not roles then return true, true end
        local native = addon.NativeListingRoles()
        if not native then return allowUnreadable, false end
        return addon.ListingRolesMatch(roles, native), true
    end

    local function NativeControls(listing)
        local view = listing and listing.ActivityView
        local edit = view and view.Comment and view.Comment.EditBox
        local post = listing and listing.PostButton
        if edit and (type(edit.GetText) ~= "function" or type(edit.IsEnabled) ~= "function"
            or type(edit.HookScript) ~= "function") then edit = nil end
        if post and (type(post.HookScript) ~= "function" or type(post.SetEnabled) ~= "function") then post = nil end
        return edit, post, view
    end

    local function EditorEnabled(edit)
        return read(edit:IsEnabled(), "boolean") == true
    end

    local function IsCurrentEditor(listing, edit)
        return listing == LFGListingFrame and edit and NativeControls(listing) == edit
    end

    local function IsCurrentComposer(draft, restoring)
        local listing = draft.listing
        if not IsCurrentEditor(listing, draft.edit) then return false end
        if draft.partyRevision ~= addon.partyRevision then return false end
        -- A later edit owns the native form, even if it ended with the same text.
        if draft.detachedRevision and draft.detachedRevision ~= editRevisions[draft.edit] then return false end
        -- A failed preparation can lose Post before the editor ever opens.
        -- Once mounted, the same EditBox and text can belong to a replacement form.
        if restoring and not draft.wasMounted then return true end
        if listing.ActivityView.Comment ~= draft.commentFrame then return false end
        return listing.PostButton == draft.post
            or (restoring and not listing.PostButton and draft.text == "" and not draft.unreadableUserEdit)
    end

    local function InlinePendingPost(draft, waiting)
        if inlineComposer and draft == nativeDraft and waiting and waiting.kind == "create" and waiting.onRefused
            and waiting.onRefused == draft.onRefused then return waiting end
    end

    local function NativeDraftContextMatches(draft)
        if not IsCurrentComposer(draft) then return false end
        local grouped, active, waiting = addon.ListingState()
        local ownPending = InlinePendingPost(draft, waiting)
        local matches, readable = NativeDraftMatches(draft.listing, draft.data, true)
        local rolesMatch, rolesReadable = NativeDraftRolesMatch(draft.roles, true)
        if not matches or not rolesMatch or active == true or (grouped ~= nil and grouped ~= draft.grouped) then
            return false
        end
        if grouped == draft.grouped and active == false and readable and rolesReadable
            and addon.CanCreateListing(draft.activities, true, ownPending) then return true, ownPending end
    end

    local function RecoverNativeDraftComment(draft)
        if not draft or not draft.unreadableUserEdit then return end
        local matches, ownPending = NativeDraftContextMatches(draft)
        if not matches or (draft.postAttempted and not ownPending) then return end
        local value = addon.NativeListingComment()
        if value == nil then return end
        draft.unreadableUserEdit = nil
        draft.text = value
        addon.ObserveNativeListingComment(draft.edit, true, value)
        return value
    end

    -- A different draft (nil) ends cleanup. Incomplete reads (false) defer it.
    local function ReadNativeDraftRestoreState(draft)
        local listing = draft.listing
        if not IsCurrentComposer(draft, true) or (nativeDraft and nativeDraft ~= draft) then return end
        if InCombatLockdown() then return false end
        local grouped, active, waiting = addon.ListingState()
        -- A newer accepted post owns the native form even before its active entry arrives.
        if waiting or active == true or (grouped ~= nil and grouped ~= draft.grouped) then return end
        if grouped then
            local leader = read(UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME), "boolean")
            if leader == nil then return false end
            if not leader then return end
        end
        -- Once SetDirty(false) was confirmed, a new edit owns the selection.
        local dirtyReadable = isReadable(listing.dirty)
        if (draft.selectionAttempts or draft.emptyForm) and dirtyReadable and listing.dirty then return end
        local complete = active ~= nil and grouped ~= nil and dirtyReadable
            and not addon.HasUnreadableListingRoleDraft(draft.roleChange)
        local rawCategory = listing:GetCategorySelection()
        local category = read(rawCategory, "number")
        -- Clearing checks keeps the table. Returning to the original category
        -- replaces it once. A new empty form at the same category is not ours.
        if draft.clearingTable then
            local current = read(listing.activities, "table")
            if not current or not isReadable(rawCategory) then return false end
            local empty = draft.emptyForm
            if empty and empty.categoryAttempts and empty.category ~= rawCategory and rawCategory == draft.original.category then
                empty.category, draft.clearingTable = rawCategory, current
            elseif current ~= draft.clearingTable then
                return
            end
        end
        if draft.selectionAttempts and not draft.emptyForm and category == addon.dungeonCategory
            and read(listing:IsAnyActivitySelected(), "boolean") == false then
            draft.emptyForm = { category = category }
        end
        if draft.emptyForm then
            local selected = read(listing:IsAnyActivitySelected(), "boolean")
            local comment = addon.NativeListingComment()
            local rolesMatch, rolesReadable = NativeDraftRolesMatch(draft.roles, true)
            if not rolesMatch or selected or (comment and comment ~= "")
                or (isReadable(rawCategory) and rawCategory ~= draft.emptyForm.category) then return end
            return complete and rolesReadable and isReadable(rawCategory) and selected == false and comment == "",
                category, comment
        end
        if category and category ~= addon.dungeonCategory then return end
        local clearedCategory = isReadable(rawCategory) and rawCategory == nil
        if clearedCategory then
            local selected = read(listing:IsAnyActivitySelected(), "boolean")
            if selected == true then return end
            if selected == nil or (draft.prepared and read(listing.selectedActivities, "number") == nil) then
                complete = false
            end
        elseif not category then
            complete = false
        end
        if (draft.prepared or draft.partialCount) and category then
            local matches, optionsReadable = NativeDraftMatches(listing, draft.data, true, draft.partialCount)
            if not matches then return end
            complete = complete and optionsReadable
            if draft.prepared then
                local rolesMatch, rolesReadable = NativeDraftRolesMatch(draft.roles, true)
                if not rolesMatch then return end
                complete = complete and rolesReadable
            end
        end
        local comment = addon.NativeListingComment()
        if comment ~= nil and comment ~= draft.text
            and (comment ~= "" or not (clearedCategory or draft.clearAttempted)) then
            if draft.unreadableUserEdit and not complete then return false end
            return
        end
        return complete and comment ~= nil, category, comment
    end

    -- Count actual writes, including a refused setter whose next read is
    -- unavailable. The caller verifies the effect before deciding to retry.
    local function StopRestoring(state, key, refusal)
        state[key] = refusal ~= addon.nativeRestoreRefusal and restoreLimit or (state[key] or 0) + 1
        return state[key] >= restoreLimit
    end

    local function AttemptRestore(state, key, setter, ...)
        if (state[key] or 0) >= restoreLimit then return true end
        local refusal = addon.nativeRestoreRefusal
        local ok = pcall(setter, ...)
        return StopRestoring(state, key, refusal), ok
    end

    local function RestoreNativeDraftOptions(draft)
        local listing, before, empty = draft.listing, draft.original, draft.emptyForm
        local ready = ReadNativeDraftRestoreState(draft)
        if not ready then return ready == nil end
        if empty.category and before.category ~= empty.category then
            local exhausted
            if before.category then
                exhausted = AttemptRestore(empty, "categoryAttempts", listing.SetCategorySelection, listing, before.category)
            else
                exhausted = AttemptRestore(empty, "categoryAttempts", listing.ClearCategorySelection, listing)
            end
            ready = ReadNativeDraftRestoreState(draft)
            if not ready then return ready == nil end
            if empty.category ~= before.category and not exhausted then return false end
        end
        -- Only return an option while it still has the value we wrote.
        local view, applied = listing.ActivityView, draft.data
        if draft.wrotePlaystyle then
            if not isReadable(view.generalPlaystyle) then return false end
            if view.generalPlaystyle == applied.generalPlaystyle then
                local exhausted = AttemptRestore(empty, "styleAttempts", LFGListingActivityView_OnPlayStyleSelectedInternal,
                    view, before.playstyle)
                ready = ReadNativeDraftRestoreState(draft)
                if not ready then return ready == nil end
                if not isReadable(view.generalPlaystyle) then return false end
                if not exhausted and view.generalPlaystyle == applied.generalPlaystyle
                    and before.playstyle ~= applied.generalPlaystyle then return false end
                draft.wrotePlaystyle = nil
                if view.PlayStyleDropdown then
                    pcall(view.PlayStyleDropdown.GenerateMenu, view.PlayStyleDropdown)
                    ready = ReadNativeDraftRestoreState(draft)
                    if not ready then return ready == nil end
                end
            end
        end
        if draft.wroteVoice and not isReadable(listing.voiceMode) then return false end
        if draft.wroteVoice and listing.voiceMode == applied.voiceMode then
            draft.wroteVoice = nil
            listing.voiceMode = before.voice
            if view.VoiceChatDropdown then
                pcall(view.VoiceChatDropdown.GenerateMenu, view.VoiceChatDropdown)
                ready = ReadNativeDraftRestoreState(draft)
                if not ready then return ready == nil end
            end
        end
        local friendly = listing.NewPlayerFriendlyButton and listing.NewPlayerFriendlyButton.CheckButton
        if draft.wroteFriendly and friendly and before.friendly ~= nil then
            local checked = read(friendly:GetChecked(), "boolean")
            if checked == nil then return false end
            if checked == applied.newPlayerFriendly and checked ~= before.friendly then
                local exhausted = AttemptRestore(empty, "friendlyAttempts", friendly.SetChecked, friendly, before.friendly)
                return exhausted or read(friendly:GetChecked(), "boolean") == before.friendly
            end
        end
        return true
    end

    -- Stock clears one activity before refreshing Post. An exception there
    -- can leave a strict subset of our selection. Record it only at the
    -- interruption, in the same clean table, never from a later refresh.
    local function RememberPartialClear(draft)
        local listing, ids = draft.listing, draft.data.activityIDs
        local owned = draft.clearingTable
        if read(listing.activities, "table") ~= owned or read(listing.dirty, "boolean") ~= false then return end
        local count = read(listing.selectedActivities, "number")
        local expected = draft.partialCount or #ids
        if not count or count < 1 or count >= expected then return end
        local remaining = {}
        for i = 1, expected do
            local selected = read(owned[ids[i]], "boolean")
            if selected == nil then return end
            if selected then remaining[#remaining + 1] = ids[i] end
        end
        if #remaining ~= count then return end
        draft.data.activityIDs = remaining
        if draft.partialCount then draft.partialCount = count end
    end

    local function RestoreNativeDraft(draft, category, comment)
        local listing, before = draft.listing, draft.original
        if draft.emptyForm then return RestoreNativeDraftOptions(draft) end
        -- Native setters can synchronously load a different draft before the next write.
        local ready
        if comment ~= "" then
            -- A clear can affect the edit box even if the operation refuses or the readback is delayed.
            draft.clearAttempted = true
            local refusal = addon.nativeRestoreRefusal
            local cleared, result = pcall(C_LFGList.ClearCreationTextFields)
            if draft.detachedRevision ~= editRevisions[draft.edit] then
                -- Clear can fire OnTextChanged before it returns. Only an empty
                -- field still belongs to this cleanup, including on a later retry.
                draft.detachedRevision = editRevisions[draft.edit]
                draft.text = ""
            end
            if not cleared or read(result, "boolean") == false or addon.NativeListingComment() ~= "" then
                return StopRestoring(draft, "clearFailures", refusal)
            end
            draft.text = ""
            ready, category = ReadNativeDraftRestoreState(draft)
            if not ready then return ready == nil end
        end
        if draft.roleChange then
            local refusal = addon.nativeRestoreRefusal
            local restored, unreadable = addon.RestoreListingRoleDraft(draft.roleChange)
            if unreadable then return false end
            if restored == false then return StopRestoring(draft, "roleFailures", refusal) end
            if restored then draft.roles = draft.roleChange.prior end
            draft.roleChange = nil
            ready, category = ReadNativeDraftRestoreState(draft)
            if not ready then return ready == nil end
        end
        if not category and (not draft.prepared or read(listing.selectedActivities, "number") ~= #draft.data.activityIDs) then
            return true
        end
        -- Stock checks each selected activity while dirty, even when removing
        -- one that has just disappeared from the catalog.
        if not draft.dirtyAttempts or listing.dirty then
            local exhausted = AttemptRestore(draft, "dirtyAttempts", listing.SetDirty, listing, false)
            ready, category = ReadNativeDraftRestoreState(draft)
            if not ready then return ready == nil end
            if listing.dirty then return exhausted end
        end
        if not category then
            -- Blizzard can discard the selection table without releasing its count.
            if draft.prepared and read(listing.selectedActivities, "number") == #draft.data.activityIDs then
                listing.selectedActivities = before.count
                draft.emptyForm = {}
                return RestoreNativeDraftOptions(draft)
            end
            return true
        end
        draft.clearingTable = read(listing.activities, "table")
        if not draft.clearingTable then return false end
        local exhausted, ok = AttemptRestore(draft, "selectionAttempts", listing.SetAllActivities, listing, false)
        if ok == false then RememberPartialClear(draft) end
        ready = ReadNativeDraftRestoreState(draft)
        if not ready then return ready == nil end
        if not draft.emptyForm then return exhausted end
        return RestoreNativeDraftOptions(draft)
    end

    local function AvailableNativeCategoryActivities(category, group)
        local ok, rawAvailable = pcall(LFGUtil_GetFilteredActivities, category, group)
        local available = ok and read(rawAvailable, "table")
        if not available then return end
        for _, value in ipairs(available) do
            local id = read(value, "number")
            if not id then return end
            if group ~= nil then
                local info = read(C_LFGList.GetActivityInfoTable(id), "table")
                if not info or not read(info.minLevelSuggestion, "number") or not read(info.maxLevelSuggestion, "number")
                    or not read(info.orderIndex, "number") then return end
                local shortName = info.shortName
                if not isReadable(shortName) then return end
                local name = shortName and shortName ~= "" and shortName or info.fullName
                if not isReadable(name) or type(name) ~= "string" then return end
            end
        end
        return available
    end

    local function CanRestoreNativeCategory(category)
        if not category or category == addon.dungeonCategory then return true end
        if not read(C_LFGList.GetLfgCategoryInfo(category), "table") or not AvailableNativeCategoryActivities(category)
            or not AvailableNativeCategoryActivities(category, 0) then return false end
        -- Showing a newly restored category also builds and sorts the stock grouped activity view.
        local groups = read(C_LFGList.GetAvailableActivityGroups(category), "table")
        if not groups then return false end
        for _, value in ipairs(groups) do
            local group = read(value, "number")
            local available = group and AvailableNativeCategoryActivities(category, group)
            if not available then return false end
            if #available > 0 then
                local name, order = C_LFGList.GetActivityGroupInfo(group)
                if not isReadable(name) or type(name) ~= "string" or not read(order, "number") then return false end
            end
        end
        return true
    end

    local function ReleaseNativeDraft(draft)
        if not draft.original or draft.postAttempted then return end
        -- Retire the borrowed anchors before restoring the form that owns them.
        if not deferredComposer and not InCombatLockdown() then
            local complete, category, comment = ReadNativeDraftRestoreState(draft)
            if complete == nil then return end
            if complete and (not category or CanRestoreNativeCategory(draft.original.category))
                and RestoreNativeDraft(draft, category, comment) then return end
        end
        draft.detachedRevision = draft.detachedRevision or editRevisions[draft.edit]
        deferredNativeDraft = draft
    end

    ReleaseDetachedDraft = function(draft)
        deferredNativeDraft = nil
        local comment = RecoverNativeDraftComment(draft)
        ReleaseNativeDraft(draft)
        if comment ~= nil then addon.SaveListingComment(comment) end
    end

    function addon.EndNativeDraft()
        local draft = nativeDraft
        -- Check ownership of the pending Post while the original editor is still mounted.
        local comment = draft and RecoverNativeDraftComment(draft)
        if draft then draft.detachedRevision = draft.inputRevision or editRevisions[draft.edit] end
        nativeDraft = nil
        if inlineComposer then
            CloseInlineComposer()
            local _, active = addon.ListingState()
            if active == true then
                parts.commentBlocked = true
                SetCommentHint("Unlist before writing a new comment.")
            end
        end
        if draft then
            -- WoW may refuse scripted focus changes while the draft still needs cleanup.
            pcall(draft.edit.ClearFocus, draft.edit)
            ReleaseNativeDraft(draft)
            if comment ~= nil then addon.SaveListingComment(comment) end
        end
    end

    local function PositionCommentControls(composer)
        local pane = parts.commentComposer
        local comment, post = composer.frames[1].frame, composer.frames[2].frame
        SetCommentAnchors(comment, {
            { "TOPLEFT", pane, "TOPLEFT", 0, 0 },
            { "TOPRIGHT", pane, "TOPRIGHT", 0, 0 },
        })
        SetCommentAnchors(post, { { "TOPRIGHT", pane, "TOPRIGHT", 0, -55 } })
    end

    local function ShowInlineComposer(comment, post)
        local pane = parts.commentComposer
        if not pane or not ui.isSettingsVisible() or not post or not post:IsVisible() then return false end
        local composer = { frames = {} }
        local ok = pcall(function()
            for _, frame in ipairs({ comment, post }) do
                local strata = read(frame:GetFrameStrata(), "string")
                local level = read(frame:GetFrameLevel(), "number")
                if not strata or not level then error("Native frame layer unavailable") end
                local points = {}
                local pointCount = read(frame:GetNumPoints(), "number")
                if not pointCount then error("Native frame anchors unavailable") end
                for index = 1, pointCount do
                    local point, relative, relativePoint, x, y = frame:GetPoint(index)
                    if not read(point, "string") or not isReadable(relative) or not relative
                        or not read(relativePoint, "string") or not read(x, "number") or not read(y, "number") then
                        error("Native frame anchor unavailable")
                    end
                    points[index] = { point, relative, relativePoint, x, y }
                end
                composer.frames[#composer.frames + 1] = { frame = frame, strata = strata, level = level, points = points }
            end
            local strata, level = ui.getWindow():GetFrameStrata(), pane:GetFrameLevel() + 2
            for _, entry in ipairs(composer.frames) do
                local frame = entry.frame
                frame:SetFrameStrata(strata)
                frame:SetFrameLevel(level)
                local actualLevel = read(frame:GetFrameLevel(), "number")
                if read(frame:GetFrameStrata(), "string") ~= strata or not actualLevel or actualLevel < level then
                    error("Native frame could not be raised")
                end
            end
            PositionCommentControls(composer)
        end)
        if #composer.frames > 0 then inlineComposer = composer end
        -- Native layout callbacks can leave Settings while the controls are moving.
        if not ok or not ui.isSettingsVisible() then
            CloseInlineComposer()
            return false
        end

        local saved = read(addon.db.listingComment, "string")
        SetContentText(parts.commentReference, saved and saved:gsub("|", "||") or "", true)
        parts.commentHint:Hide()
        pane:Show()
        parts.commentFallback:Show()
        return inlineComposer == composer
    end

    local function ListingError(reason)
        UIErrorsFrame:AddMessage(L(reason), 1, 0.32, 0.24)
    end

    local function ObserveListing(listing)
        if observedListings[listing] then return end
        observedListings[listing] = true
        if type(listing.LoadActiveEntry) == "function" then
            hooksecurefunc(listing, "LoadActiveEntry", function()
                if listing ~= LFGListingFrame then return end
                local field = NativeControls(listing)
                if field then addon.ObserveNativeListingComment(field, false) end
            end)
        end
        hooksecurefunc(listing, "UpdatePostButtonEnableState", function(self)
            RefreshNativePostPending()
            if nativeDraft and nativeDraft.listing == self and inlineComposer then
                RefreshCommentEditor()
            end
        end)
        if type(listing.UpdateBackButtonEnableState) == "function" then
            hooksecurefunc(listing, "UpdateBackButtonEnableState", RefreshNativePostPending)
        end
        if type(listing.RemoveListing) == "function" then
            hooksecurefunc(listing, "RemoveListing", function()
                if listing == LFGListingFrame then addon.ObserveNativeListingPost(nil, "remove") end
            end)
        end
    end

    local function TrackNativeListingPost(listing)
        local edit, post = NativeControls(listing)
        if not post then
            RefreshNativePostPending()
            return
        end
        if edit and not editRevisions[edit] then
            editRevisions[edit] = 0
            addon.ObserveNativeListingComment(edit, false)
            edit:HookScript("OnTextChanged", function(self, fromUser)
                editRevisions[self] = editRevisions[self] + 1
                local current = LFGListingFrame
                if not current or not IsCurrentEditor(current, self) then return end
                local draft = nativeDraft and nativeDraft.edit == self and nativeDraft
                if read(fromUser, "boolean") ~= true then
                    if draft then draft.unreadableUserEdit = nil end
                    return
                end
                local value = addon.NativeListingComment()
                addon.ObserveNativeListingComment(self, true, value)
                if not draft or draft.listing ~= current or not current.ActivityView:IsVisible() then return end
                -- WoW can reuse the same field before the listing or roster update arrives.
                local matches = NativeDraftContextMatches(draft)
                if matches ~= false then draft.inputRevision = editRevisions[self] end
                if not matches then
                    draft.unreadableUserEdit = inlineComposer and matches == nil or nil
                    if inlineComposer then
                        RefreshCommentEditor()
                    elseif matches == false then
                        nativeDraft = nil
                    end
                    return
                end
                draft.unreadableUserEdit = value == nil or nil
                if value ~= nil then
                    draft.text = value
                    addon.SaveListingComment(value)
                end
            end)
        end
        ObserveListing(listing)
        RefreshNativePostPending()
        if observedPosts[post] then return end
        observedPosts[post] = true
        local hasPreClick = read(post:HasScript("PreClick"), "boolean") == true
        local failureRevision, submissionKind
        if hasPreClick then
            post:HookScript("PreClick", function()
                failureRevision, submissionKind = nil, nil
                local listing = LFGListingFrame
                if not listing or listing.PostButton ~= post then return end
                local _, active = addon.ListingState()
                if isReadable(listing.dirty) and listing.dirty then
                    local selected = listing:IsAnyActivitySelected()
                    if not isReadable(selected) then return end
                    if active == false and selected then
                        failureRevision, submissionKind = addon.ListingFailureRevision(), "create"
                        local draft = nativeDraft
                        if draft and draft.post == post then
                            -- Stock can disable its editor and refresh Post before
                            -- our OnClick hook gets to reserve the submission.
                            draft.submitting = true
                            C_Timer.After(0, function()
                                if draft.submitting and nativeDraft == draft then
                                    draft.submitting = nil
                                    RefreshCommentEditor()
                                end
                            end)
                        end
                    elseif active == true and not selected then
                        submissionKind = "remove"
                    end
                end
            end)
        end
        post:HookScript("OnClick", function()
            local revision, kind = failureRevision, submissionKind
            failureRevision, submissionKind = nil, nil
            local listing = LFGListingFrame
            if not listing or listing.PostButton ~= post then return end
            local current = nativeDraft
            if current and current.listing ~= listing then current = nil end
            if kind == nil and (hasPreClick or not current) then return end
            local onRefused
            if current then
                current.submitting = nil
                local attempted = current.postAttempted
                current.postAttempted = true
                onRefused = function()
                    current.postAttempted, current.onRefused = attempted, nil
                    -- An already detached editor has no later close to undo its draft.
                    if not nativeDraft and (not deferredNativeDraft or deferredNativeDraft == current) then
                        ReleaseDetachedDraft(current)
                    end
                end
                current.onRefused = onRefused
            end
            local ok, reason = addon.ObserveNativeListingPost(revision, kind, onRefused)
            if not ok and onRefused then
                onRefused()
                ListingError(reason)
            end
        end)
    end

    local function ShowListingTab()
        return not InCombatLockdown() and pcall(LFGParentFrameTab1_OnClick)
            and LFGListingFrame and LFGListingFrame:IsVisible()
    end

    local function OfferCommentRetry(reason)
        parts.commentBlocked = true
        RefreshCommentEditor()
        if parts.commentRetry:IsShown() then SetCommentHint(reason) end
    end

    OpenListingDetails = function(focus)
        if inlineComposer then
            if focus and nativeDraft then pcall(nativeDraft.edit.SetFocus, nativeDraft.edit) end
            return
        end
        parts.commentFallback:Hide()
        parts.commentRetry:Hide()
        parts.commentBlocked = nil
        if deferredComposer or deferredNativeDraft then
            SetCommentHint("Waiting for WoW to restore its previous listing form.")
            parts.commentBlocked = true
            return
        end
        local activities, _, catalogComplete = addon.SelectedActivities()
        local allowed, reason, detail = addon.CanCreateListing(activities, catalogComplete)
        if not allowed then
            SetCommentHint(reason, detail)
            parts.commentBlocked = true
            return
        end
        local listing = LFGListingFrame
        local edit, post, view = NativeControls(listing)
        if not edit or not post then
            SetCommentHint("WoW's comment field is unavailable.")
            parts.commentBlocked = true
            return
        end
        if C_LFGList.IsPlayerAuthenticatedForLFG
            and read(C_LFGList.IsPlayerAuthenticatedForLFG(addon.dungeonCategory), "boolean") == false then
            SetCommentHint("WoW requires account authentication for listing comments.")
            return
        end
        local grouped = addon.ListingState()
        local roles = addon.EffectiveListingRoles(grouped, false)
        if grouped == false and not addon.HasAnyRole(roles) then
            SetCommentHint("Choose at least one listing role.")
            return
        end
        local data = addon.ListingData(activities)
        local friendlyButton = listing.NewPlayerFriendlyButton and listing.NewPlayerFriendlyButton.CheckButton
        local draft = { edit = edit, post = post, commentFrame = view.Comment, listing = listing,
            data = data, grouped = grouped, partyRevision = addon.partyRevision, activities = activities,
            roles = grouped == false and roles or nil, text = "" }
        local function occupied()
            if not isReadable(listing.dirty) or listing.dirty then return true end
            local selected = listing:IsAnyActivitySelected()
            return not isReadable(selected) or selected or addon.NativeListingComment() ~= ""
        end
        local function conflictingDraft()
            if not NativeDraftMatches(listing, data) or not NativeDraftRolesMatch(draft.roles) then
                SetCommentHint("A different Blizzard listing draft is already open.")
                parts.commentFallback:Show()
                return true
            end
        end
        if occupied() then
            if conflictingDraft() then return end
        else
            -- Do not start a reversible edit unless the original options can be
            -- saved safely. An unset category or style is a valid original value.
            local category, playstyle, voice = listing:GetCategorySelection(), view.generalPlaystyle, listing.voiceMode
            local friendly = friendlyButton and friendlyButton:GetChecked()
            local count = listing.selectedActivities
            if not isReadable(category) or not isReadable(playstyle) or not isReadable(voice)
                or not isReadable(friendly) or not isReadable(count) then
                SetCommentHint("WoW's comment field is unavailable.")
                parts.commentBlocked = true
                return
            end
            draft.original = {
                category = category, playstyle = playstyle, voice = voice,
                friendly = read(friendly, "boolean"), count = read(count, "number") or 0,
            }
        end
        local function controlsChanged()
            return not IsCurrentComposer(draft) or listing.ActivityView ~= view
        end
        addon.EndNativeDraft()
        if not ShowListingTab() or controlsChanged() or not ui.isSettingsVisible() then
            OfferCommentRetry("WoW's comment field is unavailable.")
            return
        end

        -- Blizzard can load another draft while opening its tab.
        if not draft.original or occupied() then
            if conflictingDraft() then return end
            draft.original = nil
        else
            -- A stock callback can replace the listing between any two writes.
            -- Only the prefix of activities already set by this attempt is ours.
            draft.roles = nil -- The original roles are still in effect until SetRoles succeeds.
            local placed, attempting = 0, nil
            local function ownedSelectionCount()
                local count = read(listing.selectedActivities, "number")
                if count and (count == placed or count == attempting) and not controlsChanged()
                    and addon.NativeListingComment() == "" and NativeDraftMatches(listing, data, false, count) then
                    return count
                end
            end
            local function canContinue()
                return ownedSelectionCount() == (attempting or placed) and ui.isSettingsVisible()
                    and addon.ListingState() == grouped and addon.CanCreateListing(activities, true)
            end
            local ok, prepared = pcall(function()
                listing:SetCategorySelection(addon.dungeonCategory)
                if not canContinue() then return false end
                if grouped == false then
                    local rolesApplied
                    rolesApplied, draft.roleChange = addon.ApplyListingRoleDraft(roles, true)
                    if not rolesApplied then return false end
                    draft.roles = roles
                    if not canContinue() then return false end
                    listing:LoadSoloRoles()
                    if not canContinue() then return false end
                end
                listing:SetAllActivities(false)
                if not canContinue() then return false end
                for i, id in ipairs(data.activityIDs) do
                    -- The native setter updates the selection before refreshing the
                    -- Post button. A late catalog failure can interrupt that refresh.
                    attempting = i
                    listing:SetActivity(id, true, true, true)
                    if not canContinue() then return false end
                    placed, attempting = i, nil
                end
                draft.wrotePlaystyle = true
                LFGListingActivityView_OnPlayStyleSelectedInternal(view, data.generalPlaystyle)
                if not canContinue() then return false end
                if view.PlayStyleDropdown then
                    view.PlayStyleDropdown:GenerateMenu()
                    if not canContinue() then return false end
                end
                listing.voiceMode = data.voiceMode
                draft.wroteVoice = true
                if friendlyButton then
                    draft.wroteFriendly = true
                    friendlyButton:SetChecked(data.newPlayerFriendly)
                    if not canContinue() then return false end
                end
                if view.VoiceChatDropdown then view.VoiceChatDropdown:GenerateMenu() end
                return canContinue() and NativeDraftMatches(listing, data) and NativeDraftRolesMatch(draft.roles)
            end)
            if not ok or not prepared then
                local readable, count = pcall(ownedSelectionCount)
                if readable and count then
                    draft.partialCount = count
                    pcall(ReleaseNativeDraft, draft)
                end
                SetCommentHint("WoW could not prepare the listing form.")
                parts.commentFallback:Show()
                return
            end
            draft.prepared = true
        end
        if view:IsShown() then
            if not pcall(LFGListingActivityView_UpdateActivities, view) or controlsChanged() or not view:IsVisible() then
                ReleaseNativeDraft(draft)
                OfferCommentRetry("WoW could not refresh the listing form.")
                return
            end
            -- A row refresh can change the selection without replacing any controls.
            if addon.ListingState() ~= draft.grouped or not addon.CanCreateListing(activities, catalogComplete) then
                ReleaseNativeDraft(draft)
                parts.commentBlocked = true
                RefreshCommentEditor()
                return
            end
            if conflictingDraft() then
                ReleaseNativeDraft(draft)
                return
            end
            TrackNativeListingPost(listing)
            if not observedViews[view] then
                observedViews[view] = true
                view:HookScript("OnShow", function()
                    local composer = inlineComposer
                    if composer and nativeDraft and nativeDraft.listing.ActivityView == view then
                        RefreshCommentEditor()
                        if inlineComposer ~= composer or pcall(PositionCommentControls, composer) then return end
                        addon.EndNativeDraft()
                        SetCommentHint("WoW refreshed the listing form.")
                        parts.commentBlocked = true
                        RefreshCommentEditor()
                    end
                end)
                view:HookScript("OnHide", function()
                    local draft = nativeDraft
                    if not draft or draft.listing.ActivityView ~= view then return end
                    -- Blizzard briefly hides and shows this view during roster updates.
                    C_Timer.After(0, function()
                        if nativeDraft ~= draft or draft.listing.ActivityView ~= view or view:IsVisible() then return end
                        local wasInline = inlineComposer ~= nil
                        addon.EndNativeDraft()
                        if wasInline and ui.isSettingsVisible() then
                            SetCommentHint("WoW refreshed the listing form.")
                            parts.commentBlocked = true
                            RefreshCommentEditor()
                        end
                    end)
                end)
            end
            if EditorEnabled(edit) then
                local embedded = ShowInlineComposer(view.Comment, post)
                if embedded then
                    draft.wasMounted = true
                    nativeDraft = draft
                    addon.CancelQuickRoleRestore()
                    -- The native refresh can invalidate the catalog without changing the controls.
                    RefreshCommentEditor()
                    if nativeDraft ~= draft then return end
                    if focus then pcall(edit.SetFocus, edit) end
                else
                    ReleaseNativeDraft(draft)
                    SetCommentHint("Open the Blizzard form to add a comment.")
                    parts.commentFallback:Show()
                end
            else
                ReleaseNativeDraft(draft)
                SetCommentHint("WoW has disabled the comment field for this listing.")
                parts.commentBlocked = true
            end
        else
            ReleaseNativeDraft(draft)
            OfferCommentRetry("WoW's comment field is unavailable.")
        end
    end

    RefreshCommentEditor = function(activities, catalogComplete)
        if not inlineComposer and not parts.commentBlocked then return end
        if not activities then
            local _
            activities, _, catalogComplete = addon.SelectedActivities()
        end
        if inlineComposer and nativeDraft then
            -- Updating the stock button can synchronously close or replace this editor.
            local draft, composer = nativeDraft, inlineComposer
            if draft.submitting then return end
            local grouped, _, waiting = addon.ListingState()
            local ownPending = InlinePendingPost(draft, waiting)
            -- Keep an otherwise valid draft visible during partial reads, with Post disabled.
            local selected = catalogComplete and activities or nativeDraft.activities
            local allowed, reason, detail = addon.CanCreateListing(selected, true, ownPending)
            -- The catalog and its edit box can recover on different frames.
            -- Keep the draft and the Post lock until both are ready.
            local current = IsCurrentComposer(nativeDraft)
            local enabled = current and EditorEnabled(nativeDraft.edit)
            local loading = not catalogComplete or (inlineComposer.dungeonsLoading and not enabled)
            if loading and not inlineComposer.dungeonsLoading then
                inlineComposer.dungeonsLoading = true
                RefreshNativePostPending()
                if draft ~= nativeDraft or composer ~= inlineComposer then return end
            end
            local changed = addon.ActivitySetKey(selected) ~= addon.ActivitySetKey(nativeDraft.activities)
            if allowed and (not nativeDraft.onRefused or ownPending) and not changed and grouped == nativeDraft.grouped
                and current and (ownPending or loading or enabled)
                and NativeDraftMatches(nativeDraft.listing, nativeDraft.data)
                and NativeDraftRolesMatch(nativeDraft.roles) then
                if not loading and inlineComposer.dungeonsLoading then
                    inlineComposer.dungeonsLoading = nil
                    RefreshNativePostPending()
                    if draft ~= nativeDraft or composer ~= inlineComposer then return end
                end
                local comment = RecoverNativeDraftComment(nativeDraft)
                if comment ~= nil then addon.SaveListingComment(comment) end
                return
            end
            addon.EndNativeDraft()
            SetCommentHint(reason or "Listing selections changed.", detail)
            parts.commentBlocked = true
        end
        if parts.commentBlocked then
            if deferredComposer or deferredNativeDraft then
                SetCommentHint("Waiting for WoW to restore its previous listing form.")
                parts.commentRetry:Hide()
                return
            end
            local allowed, reason, detail = addon.CanCreateListing(activities, catalogComplete)
            local edit, post = NativeControls(LFGListingFrame)
            if allowed and (not edit or not post) then
                allowed, reason = false, "WoW's comment field is unavailable."
            elseif allowed and not EditorEnabled(edit) then
                allowed, reason = false, "WoW has disabled the comment field for this listing."
            end
            SetCommentHint(allowed and "Open the comment field to continue." or reason, detail)
            parts.commentRetry:SetShown(allowed == true)
        end
    end

    function form.BuildControls(pane)
        local caption = text(pane, "Listing comment")
        caption:SetPoint("TOPLEFT", 12, -345)
        local hint = text(pane, "", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 5, -9)
        hint:SetPoint("RIGHT", pane, "RIGHT", -14, 0)
        parts.commentHint = hint

        local composer = CreateFrame("Frame", nil, pane)
        composer:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 5, -7)
        composer:SetSize(377, 86)
        local referenceOwner = CreateFrame("Frame", nil, composer)
        referenceOwner:SetPoint("TOPLEFT", caption, "TOPRIGHT", 12, 0)
        referenceOwner:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -17, -345)
        referenceOwner:SetHeight(15)
        referenceOwner:EnableMouse(true)
        local reference = text(referenceOwner, "", "GameFontDisableSmall")
        reference:SetPoint("TOPLEFT")
        reference:SetPoint("TOPRIGHT")
        reference:SetWordWrap(false)
        reference:SetMaxLines(1)
        referenceOwner:SetScript("OnEnter", function(self)
            local saved = read(reference:GetText(), "string")
            if not saved then return end
            Tooltip():SetOwner(self, "ANCHOR_TOP")
            Tooltip():SetText(L("Saved listing comment"))
            Tooltip():AddLine(saved, 1, 1, 1, true)
            ShowTooltip()
        end)
        referenceOwner:SetScript("OnLeave", function(self)
            if Tooltip():GetOwner() == self then HideTooltip() end
        end)
        parts.commentReference = reference
        parts.commentReferenceOwner = referenceOwner

        local useNative = button(pane, "Open Blizzard form", 180, function()
            if InCombatLockdown() then
                ListingError("Open Group Finder after combat.")
                return
            end
            -- Switching tabs can disable the editor and close it synchronously.
            -- Protect the outgoing text and selection before Blizzard refreshes Post.
            local outgoing = nativeDraft
            local original = outgoing and outgoing.original
            if outgoing then outgoing.original = nil end
            if not (LFGListingFrame and LFGListingFrame:IsVisible()) and not ShowListingTab() then
                if outgoing and outgoing == nativeDraft then outgoing.original = original end
                ListingError("WoW could not refresh the listing form.")
                return
            end
            local draft = nativeDraft
            local comment = RecoverNativeDraftComment(draft)
            CloseInlineComposer()
            ui.hideWindow()
            if draft then pcall(draft.edit.SetFocus, draft.edit) end
            if comment ~= nil then addon.SaveListingComment(comment) end
        end)
        useNative:SetPoint("TOPLEFT", composer, "TOPLEFT", 0, -55)
        useNative:Hide()
        parts.commentFallback = useNative
        local retry = button(pane, "Open comment field", 180, function() OpenListingDetails(true) end)
        retry:SetPoint("TOPLEFT", composer, "TOPLEFT", 0, -55)
        retry:Hide()
        parts.commentRetry = retry
        composer:Hide()
        parts.commentComposer = composer
    end

    function form.PaintLabels()
        PaintCommentHint()
        addon.FitCaption(parts.commentFallback:GetFontString(), parts.commentFallback:GetWidth() - 8)
        addon.FitCaption(parts.commentRetry:GetFontString(), parts.commentRetry:GetWidth() - 8)
        -- This is the snapshot from when the editor opened, not the current edit.
        local reference = parts.commentReference
        if inlineComposer and reference then addon.PaintContentFont(reference, reference:GetText(), true) end
    end
    form.Open = OpenListingDetails
    form.RefreshEditor = RefreshCommentEditor
    form.RefreshNativeButtons = RefreshNativePostPending
    form.RestorePendingForm = RestorePendingNativeForm
    form.Track = TrackNativeListingPost
    form.ShowError = ListingError

    function form.IsOpen()
        return inlineComposer ~= nil
    end

    function form.Logout()
        if not InCombatLockdown() then
            if inlineComposer then addon.EndNativeDraft() else RestorePendingNativeForm() end
        end
    end

    return form
end
