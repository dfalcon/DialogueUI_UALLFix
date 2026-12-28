-- Books, letters and plaques. DialogueUI has its own reading window and never asks a translator about it,
-- so the finished pages are rebuilt here from UALL's book database.
local _, ns = ...;
local frame = DUIBookFrame;
if not (ns.IsOriginalKeyDown and frame and frame.RebuildContentFromCache) then return end;

local TAG_FONTS = {
    p = "DUIFont_Book_Paragraph",
    h1 = "DUIFont_Book_H1",
    h2 = "DUIFont_Book_H2",
    h3 = "DUIFont_Book_H3",
};

local pages, title = {}, nil;   -- the open book in English
local translated = false;       -- the open book has a translation
local shownOriginal = false;

local function IsReadable(text)
    return type(text) == "string" and not (issecretvalue and issecretvalue(text)) and text ~= "";
end

local function IsEnabled()
    local uall = WoWUkraineNS;
    return uall and uall.bookTexts and uall.IsEnabled and uall.IsEnabled("compat.dialogueUI") and uall.IsEnabled("books");
end

-- Lookup -----------------------------------------------------------------------
-- Line breaks and spaces differ between the game and the database, so keys are compared without them.
local function Normalize(text)
    return strtrim((text:gsub("|n", " "):gsub("[ \r\n\t]+", " ")));
end

local index;
local function FindPage(text)
    if not index then
        index = {};
        for english, translation in pairs(WoWUkraineNS.bookTexts) do
            index[Normalize(english)] = translation;
        end
    end
    local key = Normalize(text);
    local found = index[key];
    local name = UnitName("player");
    if not found and IsReadable(name) and key:find(name, 1, true) then
        found = index[(key:gsub(name:gsub("%p", "%%%0"), "{NAME}"))];
    end
    if not found then return end;
    if WoWUkraineNS.ApplyPlayerGender then
        found = WoWUkraineNS.ApplyPlayerGender(found);
    end
    return ns.FillPlaceholders(found);
end

-- Text pieces ------------------------------------------------------------------
-- The same splitting as in DialogueUI: one paragraph per line, HTML tags cut off.
-- No %C or %s here: depending on the locale they match bytes of Cyrillic letters.
local function GetTexts(page)
    local texts = {};
    local isHTML = page:find("<HTML>", 1, true) ~= nil;
    for line in page:gsub("|n", "\n"):gmatch("[^\r\n\t]+") do
        if isHTML then
            if line:match("^<[Ii][Mm][Gg]") then
                line = "";
            else
                for _ = 1, 2 do line = line:gsub("^<[^<>]+>", "", 1) end;
                for _ = 1, 3 do line = line:gsub("<[^<>]+>$", "", 1) end;
                line = line:gsub("<BR/>", "\n");
            end
        end
        if strtrim(line) ~= "" then
            texts[#texts + 1] = line;
        end
    end
    return texts, isHTML;
end

local function SplitPages(content)
    local groups = {};
    for _, data in ipairs(content) do
        if data.isPageStart or #groups == 0 then
            groups[#groups + 1] = {};
        end
        table.insert(groups[#groups], data);
    end
    return groups;
end

local function Copy(data, text)
    local copy = {};
    for key, value in pairs(data) do copy[key] = value end;
    if text then
        copy.text = text;
        copy.uall = true;
    end
    return copy;
end

local measure;
local function GetHeight(data)
    local content = frame.ContentFrame;
    if not measure then
        measure = content:CreateFontString(nil, "ARTWORK", "DUIFont_Book_Paragraph");
        measure:SetPoint("TOP", content, "TOP", 0, 0);
    end
    measure:SetSize(ns.bookWidth or 0, 0);
    measure:SetSpacing(ns.bookSpacing or 0);
    measure:SetFontObject(TAG_FONTS[data.fontTag] or TAG_FONTS.p);
    local _, size, flags = measure:GetFont();
    local file = _G[ns.FONT]:GetFont();
    if file and size then
        measure:SetFont(file, size, flags or "");
    end
    measure:SetText(data.text);
    local height = measure:GetHeight();
    measure:SetText(nil);
    return height;
end

-- DialogueUI measures its paragraphs with the first font string of the content frame: same width and spacing.
local function ReadLayout()
    for _, region in ipairs({ frame.ContentFrame:GetRegions() }) do
        if region ~= measure and region:GetObjectType() == "FontString" then
            ns.bookWidth, ns.bookSpacing = region:GetWidth(), region:GetSpacing();
            return ns.bookWidth and ns.bookWidth > 0;
        end
    end
end

-- DialogueUI draws a line holding only a space after its tags as a blank paragraph; the translation has no such piece.
local function HasText(data)
    return data.text and strtrim(data.text) ~= "";
end

-- One page: the English pieces it was drawn from, and its translation.
local function TranslatePage(group, translation, result)
    local texts, isHTML = GetTexts(translation);
    local count, total, first, last = 0, 0, nil, nil;
    for _, data in ipairs(group) do
        if data.text then
            total = total + 1;
            if HasText(data) then count = count + 1 end;
            first = first or data;
            last = data;
        end
    end
    if count == 0 or #texts == 0 then return false end;

    if count == #texts or isHTML then
        local skip = #texts - count;    -- a heading equal to the book's title is not drawn
        if skip < 0 or skip > 1 then return false end;
        for _, data in ipairs(group) do
            if HasText(data) then
                skip = skip + 1;
                data = Copy(data, texts[skip]);
                data.textHeight = GetHeight(data);
            else
                data = Copy(data);
            end
            result[#result + 1] = data;
        end
        return true;
    end

    if total ~= #group then return false end;
    for i, text in ipairs(texts) do
        local data = Copy(first, text);
        data.isPageStart = i == 1 and first.isPageStart or nil;
        data.spacingAbove = i == 1 and first.spacingAbove or 0;
        data.spacingBelow = i == #texts and last.spacingBelow or 4 * (ns.bookSpacing or 0);
        data.textHeight = GetHeight(data);
        result[#result + 1] = data;
    end
    return true;
end

local function TranslateContent(content)
    local english = {};
    for i = 1, #pages do
        if #GetTexts(pages[i]) > 0 or pages[i]:lower():find("<img", 1, true) then
            english[#english + 1] = pages[i];
        end
    end
    local groups = SplitPages(content);
    if #groups ~= #english or not ReadLayout() then return end;

    local result, found = {}, false;
    for i, group in ipairs(groups) do
        local translation = FindPage(english[i]);
        local size = #result;
        if translation and TranslatePage(group, translation, result) then
            found = true;
        else
            for j = #result, size + 1, -1 do result[j] = nil end;
            for _, data in ipairs(group) do result[#result + 1] = Copy(data) end;
        end
    end
    return found and result or nil;
end

-- Title ------------------------------------------------------------------------
local titleFont;
local function SetTitle(text, isTranslation)
    local fontString = frame.Header.Title;
    local file, size, flags = fontString:GetFont();
    if not titleFont then titleFont = file end;
    local wanted = isTranslation and _G[ns.FONT]:GetFont() or titleFont;
    if wanted and size and wanted ~= file then
        fontString:SetFont(wanted, size, flags or "");
    end
    frame.Header:SetTitle(text);
end

local function GetTitle()
    local titles = WoWUkraineNS.bookTitles;
    return title and (titles and titles[title] or FindPage(title));
end

-- Drawing ----------------------------------------------------------------------
local function PrepareScroll(scroll)
    scroll.uallHooked = true;
    local SetObjectData = scroll.SetObjectData;
    function scroll:SetObjectData(object, data, contentIndex)
        object = SetObjectData(self, object, data, contentIndex);
        if data.uall then
            local file = _G[ns.FONT]:GetFont();
            local _, size, flags = object:GetFont();
            if file and size then
                object:SetFont(file, size, flags or "");
            end
        end
        return object;
    end

    local SetContent = scroll.SetContent;
    function scroll:SetContent(content)
        ns.bookContent = content;
        -- DialogueUI's own list gets its English pieces back after drawing, so the window keeps a copy.
        if ns.bookDrawing then
            local copy = {};
            for i, data in ipairs(content) do copy[i] = data end;
            content = copy;
        end
        return SetContent(self, content);
    end
end

local function Replace(content, new)
    for i = #content, 1, -1 do content[i] = nil end;
    for i, data in ipairs(new) do content[i] = data end;
end

local Rebuild = frame.RebuildContentFromCache;
function frame:RebuildContentFromCache()
    local scroll = self.ScrollFrame;
    if not scroll.uallHooked and scroll.SetObjectData and scroll.SetContent then
        PrepareScroll(scroll);
    end
    ns.bookContent = nil;
    translated = false;
    shownOriginal = ns.IsOriginalKeyDown();

    local newTitle = IsEnabled() and GetTitle();
    if title and (newTitle or titleFont) then
        local useNew = newTitle and not shownOriginal;
        SetTitle(useNew and newTitle or title, useNew);
    end
    Rebuild(self);

    local content = ns.bookContent;
    if not (content and IsEnabled()) then return end;
    local new = TranslateContent(content);
    translated = (new or newTitle) and true or false;
    if not new or shownOriginal then return end;

    local original = {};
    for i, data in ipairs(content) do original[i] = data end;
    Replace(content, new);
    ns.bookDrawing = true;
    local ok, message = pcall(Rebuild, self);
    ns.bookDrawing = false;
    Replace(content, original);
    if not ok then
        Rebuild(self);
        geterrorhandler()(message);
    end
end

-- Pages are turned by DialogueUI itself when the book is opened; collect them on the way.
local watcher = CreateFrame("Frame");
watcher:RegisterEvent("ITEM_TEXT_BEGIN");
watcher:RegisterEvent("ITEM_TEXT_READY");
watcher:RegisterEvent("MODIFIER_STATE_CHANGED");
watcher:SetScript("OnEvent", function(_, event)
    if event == "ITEM_TEXT_BEGIN" then
        pages = {};
        local name = ItemTextGetItem();
        title = IsReadable(name) and name or nil;
    elseif event == "ITEM_TEXT_READY" then
        local text = ItemTextGetText();
        pages[ItemTextGetPage() or 1] = IsReadable(text) and text or "";
    elseif translated and frame:IsShown() then
        C_Timer.After(0, function()
            if not (translated and frame:IsShown()) or frame.isReadingContent then return end;
            if ns.IsOriginalKeyDown() == shownOriginal then return end;
            local offset = frame.ScrollFrame:GetVerticalScroll();
            frame:RebuildContentFromCache();
            if frame.scrollable and offset then
                frame.ScrollFrame:SnapTo(offset);
            end
        end);
    end
end);
