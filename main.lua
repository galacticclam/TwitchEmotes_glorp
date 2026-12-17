local glorpPath = "Interface\\AddOns\\TwitchEmotes_glorp\\emotes\\"
local glorpTag = "|T(" .. glorpPath .. "[^:|]+%.tga)([^|]*)|t"
local animations = {}
local judhead_exists_both = {}
local isSecret = issecretvalue or function() return false end

-- Texture tags start with display height, then width. Source coordinates
-- always use the original pixel dimensions, independent of the display size.
local function frameTag(path, data, frame, height, layout, suffix)
    local top = frame * data.frameHeight
    if not layout then
        local width = math.floor(height * data.frameWidth / data.frameHeight + 0.5)
        layout = ":" .. height .. ":" .. width .. ":0:0:"
    end
    return "|T" .. path .. layout .. data.imageWidth .. ":" .. data.imageHeight ..
        ":0:" .. data.frameWidth .. ":" .. top .. ":" .. (top + data.frameHeight) ..
        (suffix or "") .. "|t"
end

-- Chat insertion and small previews use different builders. Keep the base
-- implementation for every path except the sheets registered by this pack.
local buildChat = TwitchEmotes_BuildEmoteFrameString
local buildSized = TwitchEmotes_BuildEmoteFrameStringWithDimensions

function TwitchEmotes_BuildEmoteFrameString(path, data, frame)
    if animations[path] then return frameTag(path, data, frame, 28) end
    return buildChat(path, data, frame)
end

function TwitchEmotes_BuildEmoteFrameStringWithDimensions(path, data, frame, width, height)
    if animations[path] then return frameTag(path, data, frame, height or width or 28) end
    return buildSized(path, data, frame, width, height)
end

local function advance(path, args)
    local data = animations[path]
    if not data or data.nFrames == 1 then return nil end
    -- Preserve size, offsets and any tint applied by the display surface.
    local layout, suffix = args:match("^(:[^:]*:[^:]*:[^:]*:[^:]*:)%d+:%d+:%d+:%d+:%d+:%d+(.*)$")
    local frame = TwitchEmotes_GetCurrentFrameNum(data)
    local height = not layout and tonumber(args:match("^:(%d+)")) or 28
    return frameTag(path, data, frame, height, layout, suffix)
end

local function forbidden(widget)
    return widget.IsForbidden and widget:IsForbidden()
end

local function updateText(line)
    local text = line:GetText()
    if isSecret(text) or type(text) ~= "string" then return end
    if not text:find(glorpPath, 1, true) then return false end
    local updated = text:gsub(glorpTag, advance)
    if updated ~= text then line:SetText(updated) end
    return true
end

-- Remember only the identities of ordinary Blizzard messages. Mirrors may
-- replace text in place, so always check their actual displayed text.
local inactive = setmetatable({}, { __mode = "k" })
local function updateLines(frame, mirrored)
    if not frame or forbidden(frame) or not frame:IsShown() or not frame.visibleLines then return end
    for _, line in ipairs(frame.visibleLines) do
        if not forbidden(line) and (not line.IsShown or line:IsShown()) then
            local info = not mirrored and line.messageInfo
            if not info then
                updateText(line)
            elseif info ~= TwitchEmotes_HoverMessageInfo and not inactive[info] then
                if updateText(line) == false then inactive[info] = true end
            end
        end
    end
end

-- The base animator's private scan accepts only TwitchEmotes\\Emotes.
-- Its public chat update still runs for glorp-only lines, including redraws.
local function updateChat(source)
    if not Emoticons_Settings.ENABLE_ANIMATEDEMOTES or not source or forbidden(source) then return end
    local modules = EllesmereUI and EllesmereUI._ModuleNS
    local chat = type(modules) == "table" and modules.EllesmereUIChat
    local windows = type(chat) == "table" and chat._chatWins
    local window = type(windows) == "table" and windows[source]
    local mirror = type(window) == "table" and window.smf
    if type(mirror) == "table" and type(mirror.IsShown) == "function" and not forbidden(mirror)
        and mirror:IsShown() and type(mirror.visibleLines) == "table" then
        if TwitchEmotes_HoverChatFrame ~= source then updateLines(mirror, true) end
    else
        updateLines(source, false)
    end
end

local hasChatUpdate = type(TwitchEmotesAnimator_UpdateChatFrame) == "function"
if hasChatUpdate then hooksecurefunc("TwitchEmotesAnimator_UpdateChatFrame", updateChat) end

-- Autocomplete and statistics rows are updated directly by the base addon.
hooksecurefunc("TwitchEmotesAnimator_UpdateEmoteInFontString", function(line, width, height)
    if height == 16 and Emoticons_Settings.ENABLE_ANIMATEDEMOTES and not forbidden(line) then
        updateText(line)
    end
end)

-- Chattynator also uses the private path filter, but has its own render loop.
local chattyFrames = setmetatable({}, { __mode = "k" })
if TwitchEmotesAnimator_RegisterChattynatorFrame then
    hooksecurefunc("TwitchEmotesAnimator_RegisterChattynatorFrame", function(frame, handler)
        chattyFrames[frame] = handler
    end)
end

local function updateFeatured(texture, keys, initial)
    local data = keys and animations[TwitchEmotes_defaultpack[keys[1]]]
    if not texture or not data then return end
    if initial then
        local scale = 70 / math.max(data.frameWidth, data.frameHeight)
        texture:SetSize(data.frameWidth * scale, data.frameHeight * scale)
    end
    local top = initial and 0 or TwitchEmotes_GetCurrentFrameNum(data) * data.frameHeight
    texture:SetTexCoord(0, data.frameWidth / data.imageWidth, top / data.imageHeight,
        (top + data.frameHeight) / data.imageHeight)
end

if TwitchStatsScreen_OnLoad then
    hooksecurefunc("TwitchStatsScreen_OnLoad", function()
        updateFeatured(TwitchStatsScreen.topSentEmoteTexture, TwitchEmoteSentStatKeys, true)
        updateFeatured(TwitchStatsScreen.topSeenEmoteTexture, TwitchEmoteRecievedStatKeys, true)
    end)
end

local elapsedSinceUpdate = 0
hooksecurefunc("TwitchEmotesAnimator_OnUpdate", function(_, elapsed)
    if not Emoticons_Settings.ENABLE_ANIMATEDEMOTES then return end
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    if elapsedSinceUpdate < 0.033 then return end
    elapsedSinceUpdate = 0
    if not hasChatUpdate then
        for _, frameName in pairs(CHAT_FRAMES) do updateChat(_G[frameName]) end
    end
    for frame, handler in pairs(chattyFrames) do
        if not forbidden(frame) and frame:IsVisible() and handler ~= TwitchEmotes_HoverChatFrame then
            updateLines(frame, true)
        end
    end
    if TwitchStatsScreen and TwitchStatsScreen:IsVisible() then
        updateFeatured(TwitchStatsScreen.topSentEmoteTexture, TwitchEmoteSentStatKeys)
        updateFeatured(TwitchStatsScreen.topSeenEmoteTexture, TwitchEmoteRecievedStatKeys)
    end
end)

local function renderSuggestion(text)
    local rendered = Emoticons_RenderSuggestionFN(text)
    if not rendered or not judhead_emotes[text] then return rendered end
    local label = judhead_exists_both[text] and "glorp and default pack" or "glorp"
    return rendered .. "    |cffffff00<" .. label .. ">|r"
end

function judhead_startup()
    local names = AllTwitchEmoteNames
    local listed = {}
    for _, name in ipairs(names or {}) do listed[name] = true end
    for name, entry in pairs(judhead_emotes) do
        if TwitchEmotes_defaultpack[name] then judhead_exists_both[name] = true end
        -- Previews look up the entire registered string. Only static emotes
        -- need the :height:width suffix, which isn't part of a metadata key.
        local path = entry:match("^([^:]+%.tga)")
        if path and TwitchEmotes_animation_metadata[path] then
            animations[path] = TwitchEmotes_animation_metadata[path]
            entry = path
        end
        TwitchEmotes:AddEmote(name, name, entry)
        if names and not listed[name] then names[#names + 1] = name end
    end
    -- Reuse the base edit boxes and their shared list. Registering a second
    -- set of OnChar and OnTabPressed hooks can apply a suggestion twice.
    if not names or not Emoticons_Settings.ENABLE_AUTOCOMPLETE then return end
    table.sort(names)
    for _, frameName in pairs(CHAT_FRAMES) do
        local frame = _G[frameName]
        local box = frame and frame.editBox
        if box and box.settings and box.settings.renderSuggestionFN == Emoticons_RenderSuggestionFN then
            box.settings.renderSuggestionFN = renderSuggestion
        end
    end
end

function judhead_dump()
    local entries = {}
    for name, entry in pairs(judhead_emotes) do
        local path = TwitchEmotes_defaultpack[name]
        local data = animations[path]
        local tag = data and frameTag(path, data, 0, 28) or ("|T" .. entry .. "|t")
        entries[#entries + 1] = "|Htel:" .. name .. "|h" .. tag .. "|h"
        if #entries == 8 then print(table.concat(entries, " ")); entries = {} end
    end
    if #entries > 0 then print(table.concat(entries, " ")) end
end

judhead_startup()
