local judhead_exists_both = {}

function judhead_startup()
    local suggestions = {};
    local i = 1;

    for k, v in pairs(judhead_emotes) do
        if TwitchEmotes_defaultpack[k] ~= nil then
            judhead_exists_both[k] = true
        end

        TwitchEmotes:AddEmote(k, k, v);

        suggestions[i] = k;
        i = i + 1;
    end

    judhead_initsuggestions(suggestions);
end

-- Merges table entries from t2 into t1 if they don't exist in t1
function judhead_concat(t1, t2)
    local set = {}
    for i=1,#t1 do
        set[t1[i]] = true
    end

    for i=1,#t2 do
        if set[t2[i]] == nil then
            t1[#t1+1] = t2[i]
        end
    end

    return result
end


function judhead_get_id(text)
    return string.match("Interface\\AddOns\\TwitchEmotes_glorp\\emotes\\Corpa.tga:28:28", "([^\\\\]+).tga:")
end

function judhead_initsuggestions(suggestions)
    if AllTwitchEmoteNames ~= nil and Emoticons_Settings ~= nil and Emoticons_RenderSuggestionFN ~= nil and Emoticons_Settings["ENABLE_AUTOCOMPLETE"] then

        judhead_concat(suggestions, AllTwitchEmoteNames);
        table.sort(suggestions);

        for i=1, NUM_CHAT_WINDOWS do
            local frame = _G["ChatFrame"..i]

            local maxButtonCount = 20;

            SetupAutoComplete(frame.editBox, suggestions, maxButtonCount, {
                perWord = true,
                activationChar = ':',
                closingChar = ':',
                minChars = 2,
                fuzzyMatch = true,
                onSuggestionApplied = function(suggestion)
                    if UpdateEmoteStats ~= nil then
                        UpdateEmoteStats(suggestion, true, false, false);
                    end
                end,
                renderSuggestionFN = function(text)
                    if judhead_emotes[text] ~= nil then
                        if judhead_exists_both[text] ~= nil then
                            return Emoticons_RenderSuggestionFN(text) .. "    |cffffff00<glorp and default pack>|r"
                        end
                        return Emoticons_RenderSuggestionFN(text) .. "    |cffffff00<glorp>|r"
                    end
                    return Emoticons_RenderSuggestionFN(text)
                end,
                suggestionBiasFN = function(suggestion, text)
                    --Bias the sorting function towards the most autocompleted emotes
                    if TwitchEmoteStatistics ~= nil and TwitchEmoteStatistics[suggestion] ~= nil then
                        return TwitchEmoteStatistics[suggestion][1] * 5
                    end
                    return 0;
                end,
                interceptOnEnterPressed = true,
                addSpace = true,
                useTabToConfirm = Emoticons_Settings["AUTOCOMPLETE_CONFIRM_WITH_TAB"],
                useArrowButtons = true,
            });
        end
    end
end

function judhead_dump()
    local str = ""
    local i = 0

    for k, v in pairs(judhead_emotes) do
        str = str .. "|Htel:name = " .. k .. "\npath = " .. v .. "|h|T" .. v .. "|t|h "

        i = i + 1
        if i == 8 then
            print(str)
            str = ""
            i = 0
        end
    end

    if i > 0 then
        print(str)
    end
end

local function escpattern(x)
    return (x:gsub('%%', '%%%%')
             :gsub('^%^', '%%^')
             :gsub('%$$', '%%$')
             :gsub('%(', '%%(')
             :gsub('%)', '%%)')
             :gsub('%.', '%%.')
             :gsub('%[', '%%[')
             :gsub('%]', '%%]')
             :gsub('%*', '%%*')
             :gsub('%+', '%%+')
             :gsub('%-', '%%-')
             :gsub('%?', '%%?'))
end

local basePath = basePath
local emotePattern = "(|T(" .. basePath .. "[^:|]+%.tga)[^|]*|t)"
local buildEmoteFrameString = TwitchEmotes_BuildEmoteFrameString
local buildEmoteFrameStringWithDimensions = TwitchEmotes_BuildEmoteFrameStringWithDimensions

function TwitchEmotes_BuildEmoteFrameStringWithDimensions(imagepath, animdata,
														framenum, framewidth,
														frameheight)
    if imagepath:sub(1, #basePath) ~= basePath then
        if framewidth == nil and frameheight == nil then
            return buildEmoteFrameString(imagepath, animdata, framenum)
        end
        return buildEmoteFrameStringWithDimensions(imagepath, animdata, framenum, framewidth, frameheight)
    end

    local imageFrameWidth = animdata.imageWidth
    local imageFrameHeight = animdata.imageFrameHeight or animdata.imageWidth
    if not animdata.imageFrameHeight and animdata.frameWidth ~= animdata.frameHeight then
        imageFrameWidth = animdata.frameWidth
        imageFrameHeight = animdata.frameHeight
    end

    frameheight = frameheight or 28
    framewidth = math.floor(frameheight * imageFrameWidth / imageFrameHeight + 0.5)

	local top = framenum * imageFrameHeight;
	local bottom = top + imageFrameHeight;

	local emoteStr = "|T" .. imagepath .. ":" .. frameheight .. ":" ..
						framewidth .. ":0:0:" .. animdata.imageWidth .. ":" ..
						animdata.imageHeight .. ":0:" .. imageFrameWidth ..
						":" .. top .. ":" .. bottom .. "|t";
	return emoteStr
end

TwitchEmotes_BuildEmoteFrameString = TwitchEmotes_BuildEmoteFrameStringWithDimensions

local TwitchEmotesAnimator_UpdateEmoteInFontString
function TwitchEmotesAnimator_UpdateEmoteInFontString(fontstring, widthOverride, heightOverride)
    if not fontstring or not Emoticons_Settings["ENABLE_ANIMATEDEMOTES"] then return end
    if fontstring.IsForbidden and fontstring:IsForbidden() then return end
    if fontstring.IsShown and not fontstring:IsShown() then return end
    if fontstring.visibleLines then
        for _, line in ipairs(fontstring.visibleLines) do
            if not TwitchEmotes_HoverMessageInfo or line.messageInfo ~= TwitchEmotes_HoverMessageInfo then
                TwitchEmotesAnimator_UpdateEmoteInFontString(line, 28, 28)
            end
        end
        return
    end

    if not fontstring.GetText then return end
    local txt = fontstring:GetText();
    if (issecretvalue and issecretvalue(txt)) or type(txt) ~= "string" then return end
    if txt:find(basePath, 1, true) then
        local nTxt = txt
        for emoteTextureString, imagepath in txt:gmatch(emotePattern) do
            local animdata = TwitchEmotes_animation_metadata[imagepath];
            if (animdata ~= nil) then
                local framenum = TwitchEmotes_GetCurrentFrameNum(animdata);
                local str = TwitchEmotes_BuildEmoteFrameStringWithDimensions(imagepath, animdata, framenum, widthOverride, heightOverride)
                if not heightOverride then
                    local rows = str:match(":(%d+:%d+)|t$")
                    str = emoteTextureString:gsub("^(|T[^:]+:[^:]*:[^:]*:[^:]*:[^:]*:%d+:%d+:%d+:%d+:)%d+:%d+", "%1" .. rows)
                end
                if str ~= emoteTextureString then
                    nTxt = nTxt:gsub(escpattern(emoteTextureString), str)
                end
            end
        end
        if nTxt ~= txt then fontstring:SetText(nTxt) end
    end
end

hooksecurefunc("TwitchEmotesAnimator_UpdateEmoteInFontString", TwitchEmotesAnimator_UpdateEmoteInFontString)
if TwitchEmotesAnimator_UpdateChatFrame then
    hooksecurefunc("TwitchEmotesAnimator_UpdateChatFrame", TwitchEmotesAnimator_UpdateEmoteInFontString)
end

judhead_startup();
