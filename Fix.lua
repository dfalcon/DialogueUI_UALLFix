-- Must load before UALL (alphabetical order does that) so SetTranslator can be wrapped.
local _, ns = ...;
local FONT = "DUIFont_Quest_MultiLanguage";
local frame = DUIQuestFrame;
local api = DialogueUIAPI;
if not (frame and frame.InsertParagraph and api and api.SetTranslator) then return end;

local QUEST_HANDLERS = {
    HandleQuestDetail = true,
    HandleQuestProgress = true,
    HandleQuestComplete = true,
};

local MODIFIERS = {
    SHIFT = IsShiftKeyDown,
    CTRL = IsControlKeyDown,
    ALT = IsAltKeyDown,
};

-- The "show original" key is the one chosen in UALL's settings (Shift by default).
local function GetOriginalKey()
    return UALLSettingsDB and UALLSettingsDB.originalKey or "SHIFT";
end

-- Switching to another window (Alt+Shift, Win+Shift+S) can leave the game thinking the key is still down.
-- Only a press made while a window is open counts, so a stuck key cannot hide the translation.
local pressed = false;
local function IsKeyPhysicallyDown()
    local isDown = MODIFIERS[GetOriginalKey()];
    return isDown ~= nil and isDown() == true;
end

local function IsOriginalKeyDown()
    return pressed and IsKeyPhysicallyDown();
end

local function ReleaseKey()
    pressed = false;
end

ns.FONT = FONT;
ns.IsOriginalKeyDown = IsOriginalKeyDown;
ns.renderedOriginal = false;

-- Translation data -------------------------------------------------------------
-- DialogueUI drops the whole translation if the title or body is missing: fill gaps with the original.
-- While the key is held only the title is returned, so the original is drawn and the button stays.
local SetTranslator = api.SetTranslator;
api.SetTranslator = function(translator)
    local getter = type(translator) == "table" and translator.questDataGetter;
    if type(getter) == "function" then
        translator.questDataGetter = function(questID)
            ns.renderedOriginal = IsOriginalKeyDown();
            local data = getter(questID);
            if not data then return end;
            for key, text in pairs(data) do
                data[key] = ns.FillPlaceholders(text);
            end
            data.title = data.title or GetTitleText();
            if ns.renderedOriginal then
                return { title = data.title };
            end
            data.description = data.description or GetQuestText();
            data.progress = data.progress or GetProgressText();
            data.completion = data.completion or GetRewardText();
            return data;
        end
    end
    return SetTranslator(translator);
end

-- Quest progress objectives ("- 1/1 Regroup with Merithra") -------------------
if type(frame.InsertText) == "function" then
    local function TranslateObjLine(line)
        local qo = WoWUkraineNS and WoWUkraineNS.questObjectives;
        if not qo then return line; end
        local pre, cnt, rest = line:match("^(%s*%-?%s*)(%d+/%d+)%s+(.+)$");
        if rest then
            local ua = qo[rest];
            if ua then return pre .. cnt .. " " .. ua; end
        end
        local base, sep, tail = line:match("^(.-[^%s])(%s*:%s*)(%d+/%d+.*)$");
        if base then
            local pfx, core = base:match("^(%s*%-?%s*)(.+)$");
            local ua = core and qo[core];
            if ua then return pfx .. ua .. sep .. tail; end
        end
        return line;
    end
    local InsertText = frame.InsertText;
    function frame:InsertText(offsetY, text, font, ...)
        if self.handler == "HandleQuestProgress" and type(text) == "string" and not IsOriginalKeyDown() then
            if not (WoWUkraineNS and WoWUkraineNS.IsEnabled and not WoWUkraineNS.IsEnabled("quests.objectives")) then
                local translated = text:gsub("[^\n]+", TranslateObjLine);
                if translated ~= text then
                    return InsertText(self, offsetY, translated, FONT, ...);
                end
            end
        end
        return InsertText(self, offsetY, text, font, ...);
    end
end

-- Title ------------------------------------------------------------------------
-- True while a page is being drawn in Ukrainian (translation on, "show original" key not held).
local pageTranslated = false;
local FormatQuestText = frame.FormatQuestText;
function frame:FormatQuestText(offsetY, method)
    pageTranslated = false;
    return FormatQuestText(self, offsetY, method);
end

-- The caption of the portrait beside the quest is not part of DialogueUI's translator data.
-- UALL_QuestTexts keeps the translations by their English text.
local function GetCaption(text)
    local uall = WoWUkraineNS;
    local captions = uall and uall.portraitTexts;
    if not captions or type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end;
    local caption = captions[strtrim((text:gsub("\r", "")))];
    if caption and uall.ApplyPlayerGender then
        caption = uall.ApplyPlayerGender(caption);
    end
    return ns.FillPlaceholders(caption);
end

-- The translated title is the only paragraph inserted with this font: move it into the header.
local InsertParagraph = frame.InsertParagraph;
function frame:InsertParagraph(offsetY, text, fontObject)
    if fontObject ~= FONT then
        local caption = pageTranslated and self.handler == "HandleQuestDetail" and GetCaption(text);
        if caption then
            return InsertParagraph(self, offsetY, caption, FONT);
        end
        return InsertParagraph(self, offsetY, text, fontObject);
    end
    pageTranslated = true;

    local font = _G[FONT];
    font:SetTextColor(DUIFont_Quest_Paragraph:GetTextColor());

    local title = self.FrontFrame.Header.Title;
    local file = font:GetFont();    -- Cyrillic font registered by the translator
    local _, size, flags = title:GetFont();
    if file and size then
        title:SetFont(file, size, flags or "");
    end
    title:SetText(text);
    if title:GetNumLines() > 1 and file then
        local _, smallSize = DUIFont_Quest_Paragraph:GetFont();
        title:SetFont(file, smallSize or size, flags or "");
    end
    return offsetY;
end

-- Translator button: left click only ---------------------------------------------
-- Right click would turn on DialogueUI's mixed bilingual view.
-- Left click stays in force for every following quest until /reload, so the icon turns red while it is off.
local tooltip;
local translationOff = false;
local function UpdateIcon(button)
    if translationOff then
        button.Icon:SetVertexColor(1, 0.1, 0.1);
    else
        button.Icon:SetVertexColor(1, 1, 1);
    end
end

local function Button_OnEnter(self)
    self.Icon:SetAlpha(1);
    tooltip = tooltip or CreateFrame("GameTooltip", "DialogueUI_UALLFixTooltip", frame, "GameTooltipTemplate");
    tooltip:SetOwner(self, "ANCHOR_RIGHT");
    tooltip:AddLine("UALL", 1, 1, 1);
    if translationOff then
        tooltip:AddLine("Translation is OFF", 1, 0.2, 0.2);
        tooltip:AddLine("Left click: turn it on");
    else
        tooltip:AddLine("Left click: turn the translation off");
    end
    local key = GetOriginalKey();
    if MODIFIERS[key] then
        tooltip:AddLine("Hold " .. key .. ": show the original");
    end
    tooltip:Show();
end

local ShowTranslatorButton = frame.ShowTranslatorButton;
local styledButton;
function frame:ShowTranslatorButton(state)
    ShowTranslatorButton(self, state);
    local button = self.TranslatorButton;
    if button and button ~= styledButton then
        styledButton = button;
        button:RegisterForClicks("LeftButtonUp");
        button:SetScript("OnEnter", Button_OnEnter);
        button:HookScript("OnLeave", function()
            if tooltip then tooltip:Hide() end;
        end);
        button:HookScript("OnClick", function(self)
            translationOff = not translationOff;
            UpdateIcon(self);
            if tooltip and tooltip:IsShown() then Button_OnEnter(self) end;
        end);
    end
    if button then UpdateIcon(button) end;
end

-- Hold to show the original -------------------------------------------------------
-- Redraws the page, keeping the scroll position and the chosen reward.
local function Refresh()
    local handler = frame.handler;
    if not frame:IsVisible() then return end;

    local isGossip = ns.GOSSIP_HANDLERS and ns.GOSSIP_HANDLERS[handler];
    if isGossip then
        if not ns.gossipTranslated or frame.requireGossipConfirm then return end;
    elseif not (QUEST_HANDLERS[handler] and frame:IsTranslationAvailable()) then
        return;
    end

    local isDown = IsOriginalKeyDown();
    if isDown == ns.renderedOriginal then return end;

    if isDown then
        -- Shift over a reward compares items: do not rebuild the buttons under the cursor.
        local foci = GetMouseFoci and GetMouseFoci();
        local focus = foci and foci[1];
        if focus and focus.GetParent and not (focus.IsForbidden and focus:IsForbidden()) and focus.objectType then return end;
    end

    local scroll = frame.ScrollFrame:GetScrollTarget();
    local choiceID = frame.rewardChoiceID;

    if isGossip then
        frame.keepGossipHistory = false;    -- otherwise the page is appended to the conversation
    end
    frame[handler](frame);

    if choiceID and not isGossip then
        frame:SelectRewardChoice(choiceID);
    end
    if scroll and frame:IsScrollable() then
        frame.ScrollFrame:SnapTo(scroll);
    end
end

local watcher = CreateFrame("Frame");
watcher:RegisterEvent("PLAYER_LOGIN");
watcher:RegisterEvent("MODIFIER_STATE_CHANGED");
watcher:SetScript("OnEvent", function(_, event, key)
    if event == "PLAYER_LOGIN" then
        if DialogueUI_DB then
            DialogueUI_DB.TranslatorShowOriginalText = false;
        end
    elseif key and key:find(GetOriginalKey(), 1, true) then
        local isWindowOpen = frame:IsVisible() or (DUIBookFrame and DUIBookFrame:IsVisible());
        pressed = isWindowOpen and IsKeyPhysicallyDown() or false;
        C_Timer.After(0, Refresh);
    end
end);

frame:HookScript("OnHide", ReleaseKey);
if DUIBookFrame then
    DUIBookFrame:HookScript("OnHide", ReleaseKey);
end
