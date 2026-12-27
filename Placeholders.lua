-- UALL fills {name}, {class} and {race} in its own quest window, but hands DialogueUI the raw template.
local _, ns = ...;

-- { nominative, vocative, feminine nominative, feminine vocative }
local CLASSES = {
    WARRIOR = { "воїн", "воїне", "воїтелька", "воїтелько" },
    PALADIN = { "паладин", "паладине", "паладинка", "паладинко" },
    HUNTER = { "мисливець", "мисливцю", "мисливиця", "мисливице" },
    ROGUE = { "розбійник", "розбійнику", "розбійниця", "розбійнице" },
    PRIEST = { "жрець", "жерче", "жриця", "жрице" },
    DEATHKNIGHT = { "лицар смерті", "лицарю смерті", "лицарка смерті", "лицарко смерті" },
    SHAMAN = { "шаман", "шамане", "шаманка", "шаманко" },
    MAGE = { "маг", "маже", "магиня", "магине" },
    WARLOCK = { "чорнокнижник", "чорнокнижнику", "чорнокнижниця", "чорнокнижнице" },
    MONK = { "монах", "монаше", "монахиня", "монахине" },
    DRUID = { "друїд", "друїде", "друїдка", "друїдко" },
    DEMONHUNTER = { "мисливець на демонів", "мисливцю на демонів", "мисливиця на демонів", "мисливице на демонів" },
    EVOKER = { "евокер", "евокере", "евокерка", "евокерко" },
};

local RACES = {
    Human = { "людина", "людино" },
    Dwarf = { "дворф", "дворфе", "дворфійка", "дворфійко" },
    NightElf = { "нічний ельф", "нічний ельфе", "нічна ельфійка", "нічна ельфійко" },
    Gnome = { "гном", "гноме", "гномка", "гномко" },
    Draenei = { "дреней", "дренею", "дренейка", "дренейко" },
    Worgen = { "ворґен", "ворґене", "ворґенка", "ворґенко" },
    Pandaren = { "пандарен", "пандарене", "пандаренка", "пандаренко" },
    Orc = { "орк", "орку", "оркиня", "оркине" },
    Scourge = { "нежить", "нежите" },
    Tauren = { "таурен", "таурене", "тауренка", "тауренко" },
    Troll = { "троль", "тролю", "тролиха", "тролихо" },
    BloodElf = { "кровний ельф", "кровний ельфе", "кровна ельфійка", "кровна ельфійко" },
    Goblin = { "гоблін", "гобліне", "гоблінка", "гоблінко" },
    Nightborne = { "нічнонароджений", "нічнонароджений", "нічнонароджена", "нічнонароджена" },
    HighmountainTauren = { "таурен Крутогір'я", "таурене Крутогір'я", "тауренка Крутогір'я", "тауренко Крутогір'я" },
    VoidElf = { "ельф Порожнечі", "ельфе Порожнечі", "ельфійка Порожнечі", "ельфійко Порожнечі" },
    LightforgedDraenei = { "загартований Світлом дреней", "загартований Світлом дренею", "загартована Світлом дренейка", "загартована Світлом дренейко" },
    ZandalariTroll = { "зандаларський троль", "зандаларський тролю", "зандаларська тролиха", "зандаларська тролихо" },
    KulTiran = { "кул-тирасець", "кул-тирасцю", "кул-тираска", "кул-тираско" },
    DarkIronDwarf = { "темнозалізний дворф", "темнозалізний дворфе", "темнозалізна дворфійка", "темнозалізна дворфійко" },
    Vulpera = { "вульпера", "вульперо" },
    MagharOrc = { "маґхарський орк", "маґхарський орку", "маґхарська оркиня", "маґхарська оркине" },
    Mechagnome = { "мехагном", "мехагноме", "мехагномка", "мехагномко" },
    Dracthyr = { "драктир", "драктире", "драктирка", "драктирко" },
    EarthenDwarf = { "землянин", "землянине", "землянка", "землянко" },
};
RACES.Earthen = RACES.EarthenDwarf;

local FALLBACK_CLASS = { "герой", "герою", "героїня", "героїне" };
local FALLBACK_RACE = { "мандрівник", "мандрівнику", "мандрівниця", "мандрівнице" };

-- string.upper does not handle Cyrillic
local UPPER = {
    ["в"] = "В", ["г"] = "Г", ["ґ"] = "Ґ", ["д"] = "Д", ["е"] = "Е", ["ж"] = "Ж", ["з"] = "З", ["к"] = "К",
    ["л"] = "Л", ["м"] = "М", ["н"] = "Н", ["о"] = "О", ["п"] = "П", ["р"] = "Р", ["т"] = "Т", ["ч"] = "Ч", ["ш"] = "Ш",
};

local function Capitalize(word)
    local first = word:sub(1, 2);
    return (UPPER[first] or first) .. word:sub(3);
end

local function Fill(text, token, word)
    if not text:find(token, 1, true) then return text end;
    local cap = Capitalize(word);
    text = text:gsub("^" .. token, cap);
    text = text:gsub("([\n<]%s*)" .. token, "%1" .. cap);
    text = text:gsub("([^%.][%.!%?]%s+)" .. token, "%1" .. cap);
    return (text:gsub(token, word));
end

local function Pick(forms, isVocative, isFemale)
    local index = isVocative and 2 or 1;
    return isFemale and forms[index + 2] or forms[index];
end

function ns.FillPlaceholders(text)
    if type(text) ~= "string" or not text:find("{", 1, true) then return text end;

    local name = UnitName("player") or "";
    text = text:gsub("{[Nn][Aa][Mm][Ee]}", function() return name end);

    local _, classToken = UnitClass("player");
    local _, raceToken = UnitRace("player");
    local class = CLASSES[classToken] or FALLBACK_CLASS;
    local race = RACES[raceToken] or FALLBACK_RACE;
    local isFemale = UnitSex("player") == 3;

    text = Fill(text, "{class:v}", Pick(class, true, isFemale));
    text = Fill(text, "{classv}", Pick(class, true, isFemale));
    text = Fill(text, "{class}", Pick(class, false, isFemale));
    text = Fill(text, "{race:v}", Pick(race, true, isFemale));
    text = Fill(text, "{race}", Pick(race, false, isFemale));
    return text;
end
