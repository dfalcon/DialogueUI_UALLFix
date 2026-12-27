-- NPC greetings, dialogue options and quest lists. DialogueUI's translator API covers quest pages only,
-- so the texts are looked up in UALL's database (WoWUkraineNS is the global it shares with its sub-addons).
local _, ns = ...;
local frame = DUIQuestFrame;
if not (ns.IsOriginalKeyDown and frame and frame.FormatParagraph and frame.AcquireOptionButton) then return end;

local FONT = ns.FONT;

local GOSSIP_HANDLERS = {
    HandleGossip = true,
    HandleQuestGreeting = true,
};
ns.GOSSIP_HANDLERS = GOSSIP_HANDLERS;

local function IsReadable(text)
    return type(text) == "string" and not (issecretvalue and issecretvalue(text)) and text ~= "";
end

local function IsEnabled(key)
    local uall = WoWUkraineNS;
    return uall and uall.IsEnabled and uall.IsEnabled("compat.dialogueUI") and uall.IsEnabled(key);
end

local function Finish(text)
    local uall = WoWUkraineNS;
    if uall.ApplyPlayerGender then text = uall.ApplyPlayerGender(text) end;
    if uall.ApplyNames then text = uall.ApplyNames(text) end;
    return ns.FillPlaceholders(text);
end

local function StripColor(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""));
end

local function PlainReplace(text, old, new)
    local from, to = text:find(old, 1, true);
    if from then
        return text:sub(1, from - 1) .. new .. text:sub(to + 1);
    end
end

-- Returns the translation, or nil if there is none or the original is being shown.
local function Use(translation)
    if not translation then return end;
    ns.gossipTranslated = true;
    if not ns.IsOriginalKeyDown() then
        return Finish(translation);
    end
end

local function LookupGossip(text, key)
    if not (IsReadable(text) and IsEnabled(key)) then return end;
    local db = WoWUkraineNS.gossip;
    if not db then return end;

    text = StripColor(text):gsub("\r\n", "\n"):gsub("\r", "\n");
    local found = db[text] or db[strtrim(text)];
    if not found then
        local name = UnitName("player");
        if IsReadable(name) and text:find(name, 1, true) then
            local pattern = name:gsub("%p", "%%%0");
            found = db[(text:gsub(pattern, "{name}"))];
        end
    end
    return Use(found);
end

local function LookupQuestTitle(questID)
    if not IsEnabled("quests.title") then return end;
    local quest = questID and WoWUkraineNS.quests and WoWUkraineNS.quests[questID];
    return Use(quest and quest.title);
end

-- Greeting ---------------------------------------------------------------------
local FormatParagraph = frame.FormatParagraph;
function frame:FormatParagraph(offsetY, text, ttsFlag)
    if not GOSSIP_HANDLERS[self.handler] then
        return FormatParagraph(self, offsetY, text, ttsFlag);
    end

    ns.renderedOriginal = ns.IsOriginalKeyDown();
    ns.gossipTranslated = false;

    local translation = LookupGossip(text, "gossip.text");
    if not translation and IsReadable(text) then
        -- DialogueUI's "show NPC name" option prepends "Name: "
        local npc = UnitName("npc");
        local prefix = IsReadable(npc) and npc .. ": ";
        if prefix and text:sub(1, #prefix) == prefix then
            translation = LookupGossip(text:sub(#prefix + 1), "gossip.text");
            translation = translation and prefix .. translation;
        end
    end
    if not translation then
        return FormatParagraph(self, offsetY, text, ttsFlag);
    end

    _G[FONT]:SetTextColor(DUIFont_Quest_Paragraph:GetTextColor());
    local Acquire = self.AcquireLeftFontString;
    self.AcquireLeftFontString = function(owner, fontObject)
        return Acquire(owner, fontObject or FONT);
    end
    local newOffsetY, firstObject, lastObject = FormatParagraph(self, offsetY, translation, ttsFlag);
    self.AcquireLeftFontString = Acquire;
    return newOffsetY, firstObject, lastObject;
end

-- Buttons ------------------------------------------------------------------------
-- Use the Cyrillic font registered by the translator; DialogueUI resets it whenever it restyles the button.
local function SetNameFont(button)
    local file = _G[FONT]:GetFont();
    local _, size, flags = button.Name:GetFont();
    if file and size then
        button.Name:SetFont(file, size, flags or "");
    end
end

local function HookButton(button)
    button.uallHooked = true;

    local SetQuestName = button.SetQuestName;
    function button:SetQuestName(questInfo)
        local title = LookupQuestTitle(questInfo.questID);
        if title then
            SetNameFont(self);
            questInfo = setmetatable({ title = title }, { __index = questInfo });
        end
        return SetQuestName(self, questInfo);
    end

    local SetGossip = button.SetGossip;
    function button:SetGossip(data, hotkey)
        local translation = LookupGossip(data.name, "gossip.options");
        SetGossip(self, data, hotkey);
        if not translation then return end;

        -- Keep the hotkey number and the color DialogueUI has put around the text
        local shown = self.Name:GetText();
        local label = IsReadable(shown) and PlainReplace(shown, StripColor(data.name), translation);
        if not label then
            label = hotkey and hotkey .. ". " .. translation or translation;
        end
        SetNameFont(self);
        self:SetButtonText(label, false);
    end
end

local AcquireOptionButton = frame.AcquireOptionButton;
function frame:AcquireOptionButton()
    local button = AcquireOptionButton(self);
    if not button.uallHooked then
        HookButton(button);
    end
    return button;
end
