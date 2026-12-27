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

local function IsOriginalKeyDown()
    local isDown = MODIFIERS[GetOriginalKey()];
    return isDown ~= nil and isDown() == true;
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

-- Title ------------------------------------------------------------------------
-- The translated title is the only paragraph inserted with this font: move it into the header.
local InsertParagraph = frame.InsertParagraph;
function frame:InsertParagraph(offsetY, text, fontObject)
    if fontObject ~= FONT then
        return InsertParagraph(self, offsetY, text, fontObject);
    end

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
local tooltip;
local function Button_OnEnter(self)
    self.Icon:SetAlpha(1);
    tooltip = tooltip or CreateFrame("GameTooltip", "DialogueUI_UALLFixTooltip", frame, "GameTooltipTemplate");
    tooltip:SetOwner(self, "ANCHOR_RIGHT");
    tooltip:AddLine("UALL", 1, 1, 1);
    tooltip:AddLine("Left click: translation on / off");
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
    end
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
        C_Timer.After(0, Refresh);
    end
end);
